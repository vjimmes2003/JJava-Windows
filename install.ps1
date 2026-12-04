$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = Join-Path $env:LOCALAPPDATA 'JJavaLab'
New-Item -ItemType Directory -Force $root | Out-Null
Start-Transcript -Path (Join-Path $root 'install.log') -Force | Out-Null
function CheckExit($message) { if ($LASTEXITCODE -ne 0) { throw $message } }
function Candidates($kind) {
 $names = if ($kind -eq 'java') { @('java.exe') } else { @('python.exe','python3.exe') }
 foreach ($n in $names) { Get-Command $n -All -ErrorAction SilentlyContinue | ForEach-Object { $_.Source } }
 if ($kind -eq 'java') {
  foreach ($h in @($env:JAVA_HOME,$env:JDK_HOME)) { if ($h) { Join-Path $h 'bin\java.exe' } }
  $patterns = @('Java\*\bin\java.exe','Eclipse Adoptium\*\bin\java.exe','Microsoft\jdk*\bin\java.exe','Amazon Corretto\*\bin\java.exe','BellSoft\*\bin\java.exe','Zulu\*\bin\java.exe','OpenJDK\*\bin\java.exe','jdk*\bin\java.exe','scoop\apps\*\current\bin\java.exe','.jdks\*\bin\java.exe','Programs\*\*\bin\java.exe','Programs\*\bin\java.exe','*\jdk*\bin\java.exe','*\java*\bin\java.exe')
  $keys = @('HKLM:\SOFTWARE\JavaSoft\JDK\*','HKLM:\SOFTWARE\JavaSoft\Java Development Kit\*','HKCU:\SOFTWARE\JavaSoft\JDK\*','HKLM:\SOFTWARE\WOW6432Node\JavaSoft\JDK\*')
  foreach ($k in $keys) { Get-ItemProperty $k -ErrorAction SilentlyContinue | ForEach-Object { if ($_.JavaHome) { Join-Path $_.JavaHome 'bin\java.exe' } } }
 } else {
  $patterns = @('Python*\python.exe','Python\*\python.exe','Programs\Python\*\python.exe','Python\*\*\python.exe','scoop\apps\python*\current\python.exe','anaconda3\python.exe','miniconda3\python.exe','Programs\Python*\python.exe','uv\python\*\python.exe','Python\pythoncore-*\python.exe','Python\pythoncore-*\*\python.exe')
  foreach ($k in @('HKCU:\SOFTWARE\Python\*\*\InstallPath','HKLM:\SOFTWARE\Python\*\*\InstallPath','HKLM:\SOFTWARE\WOW6432Node\Python\*\*\InstallPath')) { Get-Item $k -ErrorAction SilentlyContinue | ForEach-Object { $p=$_.GetValue('ExecutablePath'); if ($p) { $p }; $p=$_.GetValue(''); if ($p) { Join-Path $p 'python.exe' } } }
  # Query the real interpreter rather than relying on legacy launcher flags.
  foreach ($name in @('py.exe','python.exe','python3.exe')) {
   $cmd=Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
   if ($cmd -and $cmd.Source) {
    try {
     $actual = @(& $cmd.Source -c 'import sys; print(sys.executable)' 2>$null)
     if ($LASTEXITCODE -eq 0) { foreach ($line in $actual) { if (Test-Path -LiteralPath ([string]$line) -PathType Leaf) { [string]$line } } }
    } catch { Write-Verbose $_ }
   }
  }
 }
 foreach ($base in @($env:ProgramFiles,${env:ProgramFiles(x86)},$env:LOCALAPPDATA,$env:USERPROFILE,([string]$env:SystemDrive+'\'))) { if ($base) { foreach ($pattern in $patterns) { Get-Item (Join-Path $base $pattern) -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName } } } }
}
function Probe($path,$kind) {
 if (!$path -or $path -match '\\WindowsApps\\' -or !(Test-Path -LiteralPath $path -PathType Leaf)) { return }
 try {
  $old=$ErrorActionPreference; $ErrorActionPreference='Continue'
  if ($kind -eq 'java') {
   if (!(Test-Path (Join-Path (Split-Path $path) 'javac.exe'))) { return }
   $out=(& $path -version 2>&1 | Out-String)
   if ($LASTEXITCODE -eq 0 -and $out -match 'version\s+"(\d+)') { $major=[int]$Matches[1]; if ($major -ge 21) { [pscustomobject]@{Path=$path;Version=[version]"$major.0"} } }
  } else {
   $out=(& $path -c 'import sys, venv, ensurepip; print(chr(46).join(map(str, sys.version_info[:3])))' 2>&1 | Out-String).Trim()
   if ($LASTEXITCODE -eq 0 -and $out -match '^3\.\d+\.\d+$') { $v=[version]$out; if ($v -ge [version]'3.10') { [pscustomobject]@{Path=$path;Version=$v} } }
  }
 } catch { Write-Verbose "Probe failed for ${path}: $_" } finally { $ErrorActionPreference=$old }
}
function FindRuntime($kind) {
 Write-Host "Buscando $kind en PATH, registro y carpetas habituales..." -ForegroundColor Cyan
 $found = @(Candidates $kind | Where-Object { $_ } | Sort-Object -Unique | ForEach-Object { Probe $_ $kind } | Sort-Object Version -Descending)
 if ($found.Count) { return $found[0] }
 while ($true) {
  $p=Read-Host "No se encontro $kind compatible. Escribe la ruta al ejecutable o pulsa Enter para salir"
  if (!$p) { throw "Instala JDK 21+ desde https://adoptium.net/ y Python 3.10+ desde https://www.python.org/downloads/ y vuelve a ejecutar." }
  $p=[Environment]::ExpandEnvironmentVariables($p.Trim().Trim('"')); if (Test-Path -LiteralPath $p -PathType Container) { $p=if ($kind -eq 'java') { Join-Path $p 'bin\java.exe' } else { Join-Path $p 'python.exe' } }
  $r=Probe $p $kind; if ($r) { return $r }
  if ($kind -eq 'python' -and (Test-Path -LiteralPath $p -PathType Leaf)) { & $p -c 'import sys, venv, ensurepip; print(sys.version)' 2>&1 | ForEach-Object { Write-Host $_ } }
  Write-Host 'Ruta o version no compatible.' -ForegroundColor Yellow
 }
}
try {
 $java=FindRuntime 'java'; $py=FindRuntime 'python'
 Write-Host "Java: $($java.Path) ($($java.Version))"
 Write-Host "Python: $($py.Path) ($($py.Version))"
 $env:JAVA_HOME=Split-Path (Split-Path $java.Path); $env:Path=(Split-Path $java.Path)+';'+$env:Path
 $venv=Join-Path $root 'venv'; $python=Join-Path $venv 'Scripts\python.exe'
 & $py.Path -m venv $venv; CheckExit 'No se pudo crear el entorno virtual.'
 & $python -m pip install --disable-pip-version-check jupyterlab; CheckExit 'No se pudo instalar JupyterLab.'
 $zip=Join-Path $root 'jjava-1.0-a8.zip'
 Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/dflib/jjava/releases/download/1.0-a8/jjava-1.0-a8-kernelspec.zip' -OutFile $zip
 if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne '1c58fd09720578aec57321d812f613f1a133634cee783b01a02acfac9497ee82') { throw 'SHA-256 incorrecto.' }
 $extract=Join-Path $root 'kernel-source'; Expand-Archive $zip $extract -Force
 $spec=Get-ChildItem $extract -Filter kernel.json -Recurse | Select-Object -First 1
 if (!$spec) { throw 'No se encontro kernel.json.' }
 $json=Get-Content $spec.FullName -Raw | ConvertFrom-Json
 $json.argv[0]=$java.Path; $json.display_name='Java (JJava 1.0-a8)'
 [IO.File]::WriteAllText($spec.FullName,($json | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding($false)))
 & $python -m jupyter kernelspec install $spec.DirectoryName --user --name jjava-dam --replace; CheckExit 'Fallo al registrar kernel.'
 $workspace=Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'JJava'; New-Item -ItemType Directory -Force $workspace | Out-Null
 $launcher=Join-Path $root 'Abrir-JJava.cmd'
 @'
@echo off
cd /d "%~1"
"%~dp0venv\Scripts\python.exe" -m jupyterlab --ServerApp.ip=127.0.0.1
pause
'@ | Set-Content -LiteralPath $launcher -Encoding ASCII
 $shell=New-Object -ComObject WScript.Shell
 $shortcut=$shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'JJava - JupyterLab.lnk'))
 $shortcut.TargetPath=$launcher; $shortcut.Arguments='"'+$workspace+'"'; $shortcut.WorkingDirectory=$workspace; $shortcut.Save()
 $nb=@{cells=@(@{cell_type='markdown';metadata=@{};source=@('# Primer notebook Java')},@{cell_type='code';metadata=@{};execution_count=$null;outputs=@();source=@('System.out.println("Java funcionando: " + System.getProperty("java.version"));')});metadata=@{kernelspec=@{display_name='Java (JJava 1.0-a8)';language='java';name='jjava-dam'};language_info=@{name='java'}};nbformat=4;nbformat_minor=4}
 $nbpath=Join-Path $workspace 'Prueba-Java.ipynb'; if (!(Test-Path $nbpath)) { [IO.File]::WriteAllText($nbpath,($nb|ConvertTo-Json -Depth 20),(New-Object Text.UTF8Encoding($false))) }
 & $python -m jupyter nbconvert --to notebook --execute --output 'Prueba-verificada.ipynb' --output-dir $root --ExecutePreprocessor.timeout=60 $nbpath; CheckExit 'El kernel no supero la prueba de ejecucion.'
 Write-Host 'Instalacion y prueba completadas. Abre JJava desde el escritorio o selecciona Java (JJava 1.0-a8) en VS Code.' -ForegroundColor Green
} catch { Write-Host $_ -ForegroundColor Red; exit 1 } finally { Stop-Transcript | Out-Null }

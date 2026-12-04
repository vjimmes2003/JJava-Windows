package main

import (
	"bufio"
	_ "embed"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
)

//go:embed install.ps1
var script []byte

func main() {
	fmt.Println("JJava Lab - Instalador para Windows")
	dir, e := os.MkdirTemp("", "jjava-install-")
	if e != nil {
		fmt.Println(e)
		return
	}
	defer os.RemoveAll(dir)
	p := filepath.Join(dir, "install.ps1")
	e = os.WriteFile(p, script, 0600)
	if e == nil {
		c := exec.Command("powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", p)
		c.Stdin = os.Stdin
		c.Stdout = os.Stdout
		c.Stderr = os.Stderr
		e = c.Run()
	}
	if e != nil {
		fmt.Println("Error:", e)
	}
	fmt.Println("Pulsa Enter para cerrar.")
	bufio.NewReader(os.Stdin).ReadString('\n')
	if e != nil {
		os.Exit(1)
	}
}

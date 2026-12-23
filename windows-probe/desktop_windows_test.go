package main

import (
	"os/exec"
	"testing"
)

func TestWorkerHasNoConsoleWindow(t *testing.T) {
	cmd := exec.Command("unused")
	configureWorkerWindow(cmd)
	if cmd.SysProcAttr == nil || !cmd.SysProcAttr.HideWindow || cmd.SysProcAttr.CreationFlags&0x08000000 == 0 {
		t.Fatal("worker may open a console window")
	}
}

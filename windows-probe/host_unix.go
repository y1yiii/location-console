//go:build !windows

package main

import (
	"os/exec"
	"runtime"
	"strings"
)

func configureWorkerWindow(cmd *exec.Cmd) {}

func hostVersion() string {
	if runtime.GOOS == "darwin" {
		data, err := exec.Command("/usr/bin/sw_vers", "-productVersion").Output()
		if err == nil {
			return strings.TrimSpace(string(data))
		}
	}
	return "unknown"
}

func hostSupport() *HostSupport {
	return &HostSupport{AppleService: "not_applicable", USBMuxBridge: "not_applicable"}
}

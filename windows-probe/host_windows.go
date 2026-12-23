package main

import (
	"fmt"
	"golang.org/x/sys/windows"
	"net"
	"os/exec"
	"syscall"
	"time"
)

func configureWorkerWindow(cmd *exec.Cmd) {
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: 0x08000000}
}

func hostVersion() string {
	v := windows.RtlGetVersion()
	return fmt.Sprintf("%d.%d.%d", v.MajorVersion, v.MinorVersion, v.BuildNumber)
}

func hostSupport() *HostSupport {
	support := &HostSupport{AppleService: "unavailable", USBMuxBridge: "unreachable"}
	manager, err := windows.OpenSCManager(nil, nil, windows.SC_MANAGER_CONNECT)
	if err == nil {
		defer windows.CloseServiceHandle(manager)
		name, _ := windows.UTF16PtrFromString("Apple Mobile Device Service")
		service, err := windows.OpenService(manager, name, windows.SERVICE_QUERY_STATUS)
		if err == nil {
			defer windows.CloseServiceHandle(service)
			var status windows.SERVICE_STATUS
			if windows.QueryServiceStatus(service, &status) == nil {
				support.AppleService = "stopped"
				if status.CurrentState == windows.SERVICE_RUNNING {
					support.AppleService = "running"
				}
			}
		} else if err == windows.ERROR_SERVICE_DOES_NOT_EXIST {
			support.AppleService = "not_installed"
		}
	}
	connection, err := net.DialTimeout("tcp4", "127.0.0.1:27015", 500*time.Millisecond)
	if err == nil {
		support.USBMuxBridge = "reachable"
		connection.Close()
	}
	return support
}

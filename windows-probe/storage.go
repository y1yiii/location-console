package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"time"
)

const probeVersion = "0.2.1"
const backendVersion = "go-ios v1.3.2"

var buildCommit = "local"

type Session struct {
	Schema      int       `json:"schema"`
	DeviceID    string    `json:"device_id"`
	Kind        string    `json:"kind"`
	Backend     string    `json:"backend,omitempty"`
	RequestedAt time.Time `json:"requested_at"`
}

func sessionBackend(requested string, pending *Session) string {
	if pending == nil {
		return requested
	}
	if pending.Backend == "" {
		return "dvt"
	}
	return pending.Backend
}

func writeAtomic(path string, data []byte) error {
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return err
	}
	file, err := os.CreateTemp(filepath.Dir(path), ".bifrost-*")
	if err != nil {
		return err
	}
	defer os.Remove(file.Name())
	if err = file.Chmod(0600); err != nil {
		file.Close()
		return err
	}
	if _, err = file.Write(data); err != nil {
		file.Close()
		return err
	}
	if err = file.Sync(); err != nil {
		file.Close()
		return err
	}
	if err = file.Close(); err != nil {
		return err
	}
	return os.Rename(file.Name(), path)
}

func saveSession(root string, session Session) error {
	data, err := json.Marshal(session)
	if err != nil {
		return err
	}
	return writeAtomic(filepath.Join(root, "session.json"), data)
}

func loadSession(root string) (*Session, error) {
	data, err := os.ReadFile(filepath.Join(root, "session.json"))
	if os.IsNotExist(err) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var session Session
	if len(data) > 4096 || json.Unmarshal(data, &session) != nil || session.Schema != 1 ||
		!regexp.MustCompile(`^[A-Za-z0-9-]{1,128}$`).MatchString(session.DeviceID) ||
		(session.Kind != "point" && session.Kind != "route") || session.RequestedAt.IsZero() {
		return nil, fmt.Errorf("session_file_invalid")
	}
	if session.Backend != "" && session.Backend != "dvt" && session.Backend != "coredevice" {
		return nil, fmt.Errorf("session_file_invalid")
	}
	return &session, nil
}

type Record struct {
	At        time.Time      `json:"at"`
	Action    string         `json:"action"`
	Result    string         `json:"result"`
	Code      string         `json:"code,omitempty"`
	Stats     *PlaybackStats `json:"host_send_stats,omitempty"`
	Discovery *DiscoveryInfo `json:"discovery,omitempty"`
}

type HostSupport struct {
	AppleService string `json:"apple_mobile_device_service"`
	USBMuxBridge string `json:"usbmux_bridge"`
}

// A typed allowlist: never serialize Event, Device, Session or raw library errors.
type Report struct {
	Schema          int          `json:"schema"`
	Version         string       `json:"probe_version"`
	Commit          string       `json:"commit"`
	Backend         string       `json:"backend"`
	OS              string       `json:"os"`
	OSVersion       string       `json:"os_version"`
	Arch            string       `json:"arch"`
	RecoveryPending bool         `json:"recovery_pending"`
	DeviceCount     *int         `json:"usb_iphone_count"`
	HostSupport     *HostSupport `json:"host_support,omitempty"`
	Model           string       `json:"model,omitempty"`
	IOS             string       `json:"ios,omitempty"`
	Records         []Record     `json:"records"`
	Measurements    string       `json:"measurements"`
}

func newReport() Report {
	return Report{Schema: 2, Version: probeVersion, Commit: buildCommit, Backend: backendVersion,
		OS: runtime.GOOS, OSVersion: hostVersion(), Arch: runtime.GOARCH, Records: []Record{},
		Measurements: "Host command results only. Device coordinates, CLLocation.speed and real-position restoration require separate iPhone observation; not measured by this report."}
}

func (r *Report) add(action, result, code string, stats *PlaybackStats) {
	r.Records = append(r.Records, Record{At: time.Now().UTC(), Action: action, Result: result, Code: code, Stats: stats})
}

func (r Report) export(root string) (string, error) {
	data, err := json.MarshalIndent(r, "", "  ")
	if err != nil {
		return "", err
	}
	path := filepath.Join(root, "reports", "BifrostProbe-"+time.Now().UTC().Format("20060102-150405.000000000")+".json")
	return path, writeAtomic(path, data)
}

package main

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/danielpaulus/go-ios/ios"
	"github.com/danielpaulus/go-ios/ios/imagemounter"
	"github.com/danielpaulus/go-ios/ios/instruments"
	"github.com/danielpaulus/go-ios/ios/tunnel"
)

type Device struct {
	ID      string `json:"id"` // Worker IPC and private recovery file only.
	Model   string `json:"model"`
	Version string `json:"ios"`
}

type Event struct {
	At        time.Time      `json:"at"`
	Type      string         `json:"type"`
	Code      string         `json:"code,omitempty"`
	Devices   []Device       `json:"devices,omitempty"`
	Stats     PlaybackStats  `json:"stats,omitempty"`
	Discovery *DiscoveryInfo `json:"discovery,omitempty"`
	USBIDs    []string       `json:"usb_ids,omitempty"`
	Host      *HostSupport   `json:"host,omitempty"`
}

type Request struct {
	Action    string  `json:"action"`
	Seconds   float64 `json:"seconds,omitempty"`
	Points    []Point `json:"points,omitempty"`
	Point     *Point  `json:"point,omitempty"`
	HoldAtEnd bool    `json:"hold_at_end,omitempty"`
}

// Raw library errors may include device identifiers, addresses or pairing paths.
// IPC and public reports use a small fixed error vocabulary instead.
func errorCode(err error) string {
	if err == nil {
		return ""
	}
	s := strings.ToLower(err.Error())
	for _, entry := range []struct {
		tokens []string
		code   string
	}{
		{[]string{"password", "locked", "trust", "pairing", "pair record", "pairrecord", "invalidhostid"}, "unlock_or_trust"},
		{[]string{"developer", "instruments", "dtservicehub", "image"}, "developer_service_unavailable"},
		{[]string{"version_unsupported"}, "ios_version_unsupported"},
		{[]string{"coredevice_request_rejected"}, "native_location_rejected"},
		{[]string{"coredevice_reply"}, "native_location_reply_unrecognized"},
		{[]string{"deadline", "timeout", "timed out"}, "device_timeout"},
		{[]string{"eof", "connection reset", "broken pipe"}, "device_disconnected"},
		{[]string{"no ios devices", "not found", "no such file", "refused", "usbmux", "connectex"}, "device_connection_unavailable"},
	} {
		for _, token := range entry.tokens {
			if strings.Contains(s, token) {
				return entry.code
			}
		}
	}
	return "device_operation_failed"
}

type dvtLocation struct {
	service  *instruments.LocationSimulationService
	closed   bool
	clearErr error
}

func (l *dvtLocation) Set(p Point) error {
	if l.closed || !p.valid() {
		return fmt.Errorf("location_session_closed")
	}
	return l.service.StartSimulateLocation(p.Latitude, p.Longitude)
}
func (l *dvtLocation) Clear() error {
	if !l.closed {
		l.clearErr = l.service.StopSimulateLocation()
		l.closed = true // StopSimulateLocation closes the upstream connection even on error.
	}
	return l.clearErr
}
func (l *dvtLocation) Close() {
	if !l.closed {
		l.service.Close()
		l.closed = true
	}
}

func openLocation(ctx context.Context, id, root, backend string) (Location, func(), error) {
	device, err := ios.GetDevice(id)
	if err != nil {
		return nil, nil, err
	}
	if device.ConnectionTypeLabel() != "USB" {
		return nil, nil, fmt.Errorf("USB device not found")
	}
	version, err := ios.GetProductVersion(device)
	if err != nil {
		return nil, nil, err
	}
	// The pinned backend uses a strict >17.4.0 comparison for this transport.
	// Restrict the first probe to iOS 17.5+ instead of promising all iOS 17.
	if version.Major() < 17 || (version.Major() == 17 && version.Minor() < 5) {
		return nil, nil, fmt.Errorf("version_unsupported")
	}
	pairPath := filepath.Join(root, "pairing")
	if err := os.MkdirAll(pairPath, 0700); err != nil {
		return nil, nil, err
	}
	pm, err := tunnel.NewPairRecordManager(pairPath)
	if err != nil {
		return nil, nil, err
	}
	// No external HTTP agent, system TUN driver or elevated kernel tunnel.
	// This is the established library's userspace transport API.
	tm := tunnel.NewTunnelManagerForDevice(pm, true, id, 48187)
	cleanup := func() { _ = tm.Close() }
	if err := tm.UpdateTunnels(ctx); err != nil {
		cleanup()
		return nil, nil, err
	}
	tun, err := tm.FindTunnel(id)
	if err != nil {
		cleanup()
		return nil, nil, err
	}
	device.Address = tun.Address
	device.UserspaceTUN = tun.UserspaceTUN
	device.UserspaceTUNHost = "127.0.0.1"
	device.UserspaceTUNPort = tun.UserspaceTUNPort
	rsd, err := ios.NewWithAddrPortDevice(tun.Address, tun.RsdPort, device)
	if err != nil {
		cleanup()
		return nil, nil, err
	}
	provider, err := rsd.Handshake()
	_ = rsd.Close()
	if err != nil {
		cleanup()
		return nil, nil, err
	}
	device.Rsd = provider
	if backend == "coredevice" {
		location := &coreDeviceLocation{device: device}
		if err := location.invoke("availablelocationscenarios", map[string]interface{}{}); err != nil {
			cleanup()
			return nil, nil, err
		}
		return location, cleanup, nil
	}
	service, err := instruments.NewLocationSimulationService(device)
	if err != nil {
		cleanup()
		return nil, nil, err
	}
	return &dvtLocation{service: service}, cleanup, nil
}

func runWorker(mode, id, root, backend string) int {
	// Dependency logging can contain identifying values. Suppress it at the
	// process boundary; report classified errors rather than exporting raw logs.
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	slog.SetDefault(logger)
	ios.SetLogger(logger)
	encoder := json.NewEncoder(os.Stdout)
	var emitMu sync.Mutex
	emit := func(e Event) { emitMu.Lock(); defer emitMu.Unlock(); e.At = time.Now().UTC(); _ = encoder.Encode(e) }
	if mode == "scan" {
		devices, diagnostic, err := scanDevices()
		if err != nil {
			emit(Event{Type: "error", Code: errorCode(err), Discovery: diagnostic, Host: hostSupport()})
			return 1
		}
		emit(Event{Type: "devices", Devices: devices, Discovery: diagnostic, USBIDs: diagnostic.usbIDs, Host: hostSupport()})
		return 0
	}
	if mode == "prepare-image" {
		device, err := ios.GetDevice(id)
		if err != nil {
			emit(Event{Type: "error", Code: errorCode(err)})
			return 1
		}
		enabled, err := imagemounter.IsDevModeEnabled(device)
		if err != nil || !enabled {
			emit(Event{Type: "error", Code: "developer_mode_required"})
			return 1
		}
		mounter, err := imagemounter.NewImageMounter(device)
		if err != nil {
			emit(Event{Type: "error", Code: errorCode(err)})
			return 1
		}
		images, err := mounter.ListImages()
		_ = mounter.Close()
		if err != nil {
			emit(Event{Type: "error", Code: errorCode(err)})
			return 1
		}
		if len(images) > 0 {
			emit(Event{Type: "image_ready"})
			return 0
		}
		path, err := imagemounter.DownloadImageFor(device, filepath.Join(root, "developer-images"))
		if err == nil {
			err = imagemounter.MountImage(device, path)
		}
		if err != nil {
			emit(Event{Type: "error", Code: errorCode(err)})
			return 1
		}
		emit(Event{Type: "image_ready"})
		return 0
	}
	if mode != "connect" {
		emit(Event{Type: "error", Code: "unknown_operation"})
		return 1
	}
	requests := make(chan Request)
	disconnected := make(chan struct{})
	go func() {
		defer close(disconnected)
		s := bufio.NewScanner(os.Stdin)
		s.Buffer(make([]byte, 4096), 8*1024*1024)
		for s.Scan() {
			var req Request
			if json.Unmarshal(s.Bytes(), &req) != nil {
				return
			}
			select {
			case requests <- req:
			case <-disconnected:
				return
			}
		}
	}()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { <-disconnected; cancel() }()
	location, cleanup, err := openLocation(ctx, id, root, backend)
	if err != nil {
		emit(Event{Type: "error", Code: errorCode(err)})
		return 1
	}
	defer cleanup()
	return serveLocation(location, requests, disconnected, emit)
}

// This state machine is exercised with a fake location service in offline tests.
func serveLocation(location Location, requests <-chan Request, disconnected <-chan struct{}, emit func(Event)) int {
	defer location.Close()
	dirty := false
	defer func() {
		if dirty {
			_ = location.Clear()
		}
	}()
	emit(Event{Type: "ready"})
	for {
		select {
		case <-disconnected:
			return 0
		case req := <-requests:
			switch req.Action {
			case "point":
				point := syntheticPoint(0)
				if req.Point != nil {
					point = *req.Point
				}
				if !point.valid() {
					emit(Event{Type: "error", Code: "invalid_coordinate"})
					continue
				}
				dirty = true // A failed call can have reached the phone.
				if err := location.Set(point); err != nil {
					emit(Event{Type: "error", Code: errorCode(err)})
				} else {
					emit(Event{Type: "accepted"})
				}
			case "play":
				if (len(req.Points) == 0 && !validDuration(req.Seconds)) || (len(req.Points) > 0 && validateCustomRoute(req.Points, req.Seconds) != nil) {
					emit(Event{Type: "error", Code: "invalid_duration"})
					continue
				}
				dirty = true
				stop := make(chan struct{})
				done := make(chan struct{})
				result := make(chan error, 1)
				var stats PlaybackStats
				go func() {
					var err error
					if len(req.Points) > 0 {
						stats, err = customNativePlayback(location, req.Points, req.Seconds, stop, func() { emit(Event{Type: "accepted"}) })
					} else {
						stats, err = playback(location, req.Seconds, stop, func() { emit(Event{Type: "accepted"}) })
					}
					result <- err
					close(done)
				}()
				stopped := false
				select {
				case <-disconnected:
					close(stop)
					<-done
					return 0
				case next := <-requests:
					close(stop)
					<-done
					stopped = true
					if next.Action != "clear" {
						emit(Event{Type: "error", Code: "operation_busy"})
					}
				case <-done:
				}
				playErr := <-result
				if playErr != nil {
					emit(Event{Type: "error", Code: errorCode(playErr), Stats: stats})
				}
				if stopped {
					if err := location.Clear(); err != nil {
						emit(Event{Type: "error", Code: errorCode(err)})
					} else {
						dirty = false
						emit(Event{Type: "cleared", Stats: stats})
						return 0
					}
				} else if playErr == nil {
					emit(Event{Type: "completed", Stats: stats})
					if _, native := location.(nativeRouteRunner); native && !req.HoldAtEnd {
						// Native playback keeps publishing its last speed at the endpoint.
						// Clear in the worker, independently of the parent's menu input.
						if err := location.Clear(); err != nil {
							emit(Event{Type: "error", Code: errorCode(err), Stats: stats})
						} else {
							dirty = false
							emit(Event{Type: "cleared", Stats: stats})
							return 0
						}
					}
				}
			case "clear":
				if err := location.Clear(); err != nil {
					emit(Event{Type: "error", Code: errorCode(err)})
				} else {
					dirty = false
					emit(Event{Type: "cleared"})
					return 0
				}
			default:
				emit(Event{Type: "error", Code: "unknown_operation"})
			}
		}
	}
}

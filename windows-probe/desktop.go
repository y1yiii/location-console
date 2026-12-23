package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"
)

type DesktopRequest struct {
	Action  string  `json:"action"`
	ID      string  `json:"id,omitempty"`
	Name    string  `json:"name,omitempty"`
	Text    string  `json:"text,omitempty"`
	Seconds float64 `json:"seconds,omitempty"`
	Point   *Point  `json:"point,omitempty"`
}
type DesktopSession struct {
	Kind      string    `json:"kind"`
	Started   time.Time `json:"started"`
	Seconds   float64   `json:"seconds"`
	Completed bool      `json:"completed"`
}
type DesktopSnapshot struct {
	Version        string          `json:"version"`
	Devices        []Device        `json:"devices"`
	SelectedDevice string          `json:"selected_device"`
	Connected      bool            `json:"connected"`
	Recovery       bool            `json:"recovery"`
	Session        *DesktopSession `json:"session"`
	Routes         []DesktopRoute  `json:"routes"`
	SelectedRoute  string          `json:"selected_route"`
	Route          *DesktopRoute   `json:"route"`
	Host           *HostSupport    `json:"host"`
	Records        []Record        `json:"records"`
	Error          string          `json:"error"`
	LibraryReady   bool            `json:"library_ready"`
}
type desktopController struct {
	a            *app
	library      DesktopLibrary
	libraryReady bool
	devices      []Device
	active       *DesktopSession
	lastError    string
	scanClient   *workerClient
	scanDeadline time.Time
	nextScan     time.Time
}

func newDesktopController(root string) *desktopController {
	a := &app{root: root, ctx: context.Background(), backend: "coredevice", report: newReport()}
	a.pending, _ = loadSession(root)
	_, err := loadSession(root)
	a.invalidState = err != nil
	a.backend = sessionBackend("coredevice", a.pending)
	a.report.Backend = backendVersion + " / " + a.backend
	d := &desktopController{a: a, devices: []Device{}}
	d.library, err = loadDesktopLibrary(root)
	d.libraryReady = err == nil
	if err != nil {
		d.lastError = "library_invalid"
	}
	return d
}
func (d *desktopController) route() *DesktopRoute {
	for i := range d.library.Routes {
		if d.library.Routes[i].ID == d.library.Selected {
			return &d.library.Routes[i]
		}
	}
	return nil
}
func (d *desktopController) record(e Event) {
	d.a.record(e)
	if e.Type == "completed" && d.active != nil && d.active.Kind == "route" {
		d.active.Completed = true
		d.a.status = "计划回放已结束，等待手动清除"
	}
	if e.Type == "cleared" {
		d.active = nil
		if d.a.pending == nil && !d.a.invalidState {
			d.lastError = ""
			d.a.backend = "coredevice"
			d.a.report.Backend = backendVersion + " / coredevice"
		} else {
			d.lastError = "session_remove_failed"
		}
	}
	if e.Type == "error" {
		d.lastError = e.Code
		d.active = nil
	}
}
func (d *desktopController) drain() {
	if d.a.client == nil {
		return
	}
	for {
		select {
		case e, ok := <-d.a.client.events:
			if !ok {
				d.a.client.close()
				d.a.client = nil
				if d.a.pending != nil {
					d.lastError = "worker_exited"
					d.active = nil
				}
				return
			}
			d.record(e)
			if e.Type == "cleared" {
				d.a.client.close()
				d.a.client = nil
				return
			}
			if e.Type == "error" {
				d.a.client.close()
				d.a.client = nil
				return
			}
		default:
			return
		}
	}
}

// Keep a read-only discovery worker separate from the location worker. State
// polling collects results without closing or reconnecting an attached phone.
func (d *desktopController) stopDiscovery() {
	if d.scanClient != nil {
		d.scanClient.close()
		d.scanClient = nil
	}
}

func (d *desktopController) pollDiscovery() {
	now := time.Now()
	if d.scanClient != nil {
		select {
		case event, ok := <-d.scanClient.events:
			if ok {
				if event.Host != nil {
					d.a.report.HostSupport = event.Host
				}
				if event.Type == "devices" {
					d.applyDiscovery(event)
				}
				if event.Type == "error" && d.a.client == nil {
					d.devices = []Device{}
					d.a.selected = nil
				}
			}
			d.stopDiscovery()
			d.nextScan = now.Add(3 * time.Second)
		default:
			if now.After(d.scanDeadline) {
				d.stopDiscovery()
				d.nextScan = now.Add(3 * time.Second)
			}
		}
		return
	}
	if now.Before(d.nextScan) {
		return
	}
	client, err := startWorker("scan", "", d.a.root)
	if err != nil {
		d.nextScan = now.Add(3 * time.Second)
		return
	}
	d.scanClient = client
	d.scanDeadline = now.Add(15 * time.Second)
}

func (d *desktopController) applyDiscovery(event Event) {
	if event.Host != nil {
		d.a.report.HostSupport = event.Host
	}
	present := make(map[string]bool)
	for _, id := range event.USBIDs {
		present[id] = true
	}
	fresh := append([]Device{}, event.Devices...)
	// A locked phone may fail metadata reads while remaining physically attached.
	for _, previous := range d.devices {
		if !present[previous.ID] {
			continue
		}
		found := false
		for _, device := range fresh {
			if device.ID == previous.ID {
				found = true
				break
			}
		}
		if !found {
			fresh = append(fresh, previous)
		}
	}
	selected := ""
	if d.a.selected != nil {
		selected = d.a.selected.ID
	}
	if d.a.pending != nil {
		selected = d.a.pending.DeviceID
	}
	d.devices = fresh
	d.a.selected = nil
	for i := range d.devices {
		if d.devices[i].ID == selected {
			d.a.selected = &d.devices[i]
			break
		}
	}
	if d.a.client != nil && d.a.selected == nil {
		d.a.client.close()
		d.a.client = nil
		d.active = nil
		if d.a.pending != nil {
			d.lastError = "device_disconnected"
		}
	}
	if d.a.selected == nil && d.a.pending == nil && len(d.devices) > 0 {
		d.a.selected = &d.devices[0]
	}
	count := len(d.devices)
	d.a.report.DeviceCount = &count
	// Retire only stale discovery errors when a usable phone becomes available.
	if d.a.selected != nil {
		switch d.lastError {
		case "no_usb_device", "device_connection_unavailable", "device_info_unavailable", "original_device_required":
			d.lastError = ""
		}
	}
}

func (d *desktopController) snapshot() DesktopSnapshot {
	summaries := make([]DesktopRoute, 0, len(d.library.Routes))
	for _, r := range d.library.Routes {
		r.Points = nil
		summaries = append(summaries, r)
	}
	selected := ""
	if d.a.selected != nil {
		selected = d.a.selected.ID
	}
	records := d.a.report.Records
	if len(records) > 100 {
		records = records[len(records)-100:]
	}
	return DesktopSnapshot{"0.1.4", d.devices, selected, d.a.client != nil, d.a.pending != nil || d.a.invalidState, d.active, summaries, d.library.Selected, d.route(), d.a.report.HostSupport, records, d.lastError, d.libraryReady}
}
func (d *desktopController) persist(lib DesktopLibrary) error {
	if !d.libraryReady {
		return errors.New("library_invalid")
	}
	if err := saveDesktopLibrary(d.a.root, lib); err != nil {
		return errors.New("library_save_failed")
	}
	d.library = lib
	return nil
}
func (d *desktopController) connect() error {
	if d.a.client != nil {
		return nil
	}
	if d.a.pending != nil {
		d.a.selected = nil
		for i := range d.devices {
			if d.devices[i].ID == d.a.pending.DeviceID {
				d.a.selected = &d.devices[i]
				break
			}
		}
		if d.a.selected == nil {
			return errors.New("original_device_required")
		}
	}
	if d.a.selected == nil {
		return errors.New("select_device")
	}
	c, err := startWorker("connect", d.a.selected.ID, d.a.root, d.a.backend)
	if err != nil {
		return errors.New("worker_exited")
	}
	if _, err = c.wait(d.a.ctx, "ready", 60*time.Second, d.record); err != nil {
		c.close()
		return err
	}
	d.a.client = c
	d.a.report.Model = safeLabel(d.a.selected.Model, `^iPhone[0-9,]{1,20}$`)
	d.a.report.IOS = safeLabel(d.a.selected.Version, `^[0-9.]{1,25}$`)
	return nil
}
func (d *desktopController) clear() error {
	if d.a.pending == nil && !d.a.invalidState {
		d.a.client.close()
		d.a.client = nil
		return nil
	}
	if err := d.connect(); err != nil {
		return err
	}
	if err := d.a.client.send(Request{Action: "clear"}); err != nil {
		return errors.New("worker_exited")
	}
	_, err := d.a.client.wait(d.a.ctx, "cleared", 15*time.Second, d.record)
	d.a.client.close()
	d.a.client = nil
	if err != nil {
		return err
	}
	if d.a.pending != nil || d.a.invalidState {
		return errors.New("session_remove_failed")
	}
	return nil
}
func (d *desktopController) dispatch(req DesktopRequest) (string, error) {
	d.drain()
	if req.Action == "state" {
		d.pollDiscovery()
		return "", nil
	}
	if req.Action == "dismiss_error" {
		d.lastError = ""
		return "", nil
	}
	if req.Action == "clear" || req.Action == "shutdown" {
		return "", d.clear()
	}
	if req.Action == "report" {
		d.a.report.RecoveryPending = d.a.pending != nil || d.a.invalidState
		return d.a.report.export(d.a.root)
	}
	if req.Action == "scan" {
		d.a.report.HostSupport = hostSupport()
		d.stopDiscovery()
		c, err := startWorker("scan", "", d.a.root)
		if err != nil {
			return "", errors.New("worker_exited")
		}
		defer c.close()
		e, err := c.wait(d.a.ctx, "devices", 15*time.Second, d.record)
		d.nextScan = time.Now().Add(3 * time.Second)
		if err != nil {
			return "", err
		}
		d.applyDiscovery(e)
		if len(d.devices) == 0 {
			return "", errors.New(discoveryProblem(e.Discovery))
		}
		if d.a.pending != nil && d.a.selected == nil {
			return "", errors.New("original_device_required")
		}
		return "", nil
	}

	if d.a.pending != nil || d.a.invalidState {
		return "", errors.New("recovery_required")
	}
	switch req.Action {
	case "select_device":
		for i := range d.devices {
			if d.devices[i].ID == req.ID {
				if d.a.client != nil {
					d.a.client.close()
					d.a.client = nil
				}
				d.a.selected = &d.devices[i]
				return "", nil
			}
		}
		return "", errors.New("select_device")
	case "connect":
		return "", d.connect()
	case "prepare":
		if d.a.selected == nil {
			return "", errors.New("select_device")
		}
		if d.a.client != nil {
			d.a.client.close()
			d.a.client = nil
		}
		c, err := startWorker("prepare-image", d.a.selected.ID, d.a.root)
		if err != nil {
			return "", errors.New("worker_exited")
		}
		defer c.close()
		_, err = c.wait(d.a.ctx, "image_ready", 8*time.Minute, d.record)
		return "", err
	case "import":
		if !d.libraryReady {
			return "", errors.New("library_invalid")
		}
		r, err := importDesktopGPX(req.Text, req.Name)
		if err != nil {
			return "", err
		}
		lib := d.library
		lib.Routes = append([]DesktopRoute{r}, lib.Routes...)
		lib.Selected = r.ID
		return "", d.persist(lib)
	case "select_route", "rename", "delete", "duration":
		lib := d.library
		lib.Routes = append([]DesktopRoute{}, lib.Routes...)
		found := -1
		for i := range lib.Routes {
			if lib.Routes[i].ID == req.ID {
				found = i
				break
			}
		}
		if found < 0 {
			return "", errors.New("route_missing")
		}
		switch req.Action {
		case "select_route":
			lib.Selected = req.ID
		case "rename":
			name, err := routeName(req.Name)
			if err != nil {
				return "", err
			}
			lib.Routes[found].Name = name
		case "duration":
			if err := validateCustomRoute(lib.Routes[found].Points, req.Seconds); err != nil {
				return "", err
			}
			lib.Routes[found].Duration = req.Seconds
		case "delete":
			backup, _ := json.Marshal(lib.Routes[found])
			if err := writeAtomic(filepath.Join(d.a.root, "deleted-routes", req.ID+".json"), backup); err != nil {
				return "", errors.New("library_save_failed")
			}
			lib.Routes = append(lib.Routes[:found], lib.Routes[found+1:]...)
			if lib.Selected == req.ID {
				lib.Selected = ""
				if len(lib.Routes) > 0 {
					lib.Selected = lib.Routes[0].ID
				}
			}
		}
		return "", d.persist(lib)
	case "start", "point":
		if d.a.backend != "coredevice" {
			return "", errors.New("native_route_required")
		}
		request := Request{Action: "point", Point: req.Point}
		kind := "point"
		seconds := 0.0
		if req.Action == "point" && (req.Point == nil || !req.Point.valid()) {
			return "", errors.New("invalid_coordinate")
		}
		if req.Action == "start" {
			r := d.route()
			if r == nil {
				return "", errors.New("route_missing")
			}
			if err := validateCustomRoute(r.Points, r.Duration); err != nil {
				return "", err
			}
			kind = "route"
			seconds = r.Duration
			request = Request{Action: "play", Seconds: seconds, Points: r.Points, HoldAtEnd: true}
		}
		if err := d.connect(); err != nil {
			return "", err
		}
		session := Session{Schema: 1, DeviceID: d.a.selected.ID, Kind: kind, Backend: "coredevice", RequestedAt: time.Now().UTC()}
		if err := saveSession(d.a.root, session); err != nil {
			return "", errors.New("session_save_failed")
		}
		d.a.pending = &session
		d.a.report.RecoveryPending = true
		if err := d.a.client.send(request); err != nil {
			return "", errors.New("worker_exited")
		}
		e, err := d.a.client.wait(d.a.ctx, "accepted", 15*time.Second, d.record)
		if err != nil {
			return "", err
		}
		started := e.At
		if started.IsZero() {
			started = time.Now().UTC()
		}
		d.active = &DesktopSession{Kind: kind, Started: started, Seconds: seconds}
		return "", nil
	}
	return "", errors.New("unknown_operation")
}
func runDesktop(root string) {
	d := newDesktopController(root)
	defer func() { d.stopDiscovery(); _ = d.clear(); d.a.client.close() }()
	scanner := bufio.NewScanner(os.Stdin)
	scanner.Buffer(make([]byte, 4096), 24000000)
	encoder := json.NewEncoder(os.Stdout)
	for scanner.Scan() {
		var req DesktopRequest
		var err error
		value := ""
		if json.Unmarshal(scanner.Bytes(), &req) != nil {
			err = fmt.Errorf("invalid_request")
		} else {
			value, err = d.dispatch(req)
		}
		code := ""
		if err != nil {
			code = err.Error()
			d.lastError = code
			if req.Action == "start" || req.Action == "point" {
				d.active = nil
			}
		} else if req.Action != "state" && req.Action != "report" {
			d.lastError = ""
		}
		// Error values here are our fixed local codes or classified worker events.
		response := map[string]interface{}{"ok": err == nil, "code": code, "value": value, "state": d.snapshot()}
		if encoder.Encode(response) != nil {
			return
		}
		if req.Action == "shutdown" && err == nil {
			return
		}
	}
}

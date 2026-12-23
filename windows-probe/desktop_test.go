package main

import (
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

const desktopGPX = `<gpx version="1.1"><trk><name>湖畔 &amp; 路线</name><trkseg><trkpt lat="31.2304" lon="121.4737"/><trkpt lat="31.2331" lon="121.4737"/></trkseg></trk></gpx>`

func TestDesktopGPXValidationAndDurableRouteEdits(t *testing.T) {
	root := t.TempDir()
	d := newDesktopController(root)
	if _, err := d.dispatch(DesktopRequest{Action: "import", Name: "test.gpx", Text: desktopGPX}); err != nil {
		t.Fatal(err)
	}
	route := d.route()
	id := route.ID
	if route.Name != "湖畔 & 路线" || len(route.Points) != 2 || route.Distance < 299 || route.Distance > 301 {
		t.Fatal("incorrect imported route")
	}
	for _, r := range []DesktopRequest{{Action: "rename", ID: id, Name: " 晨跑 · 路线 "}, {Action: "duration", ID: id, Seconds: 600}} {
		if _, err := d.dispatch(r); err != nil {
			t.Fatal(err)
		}
	}
	reopened := newDesktopController(root)
	if reopened.route().Name != "晨跑 · 路线" || reopened.route().Duration != 600 {
		t.Fatal("lost edits on reopen")
	}
	if _, err := d.dispatch(DesktopRequest{Action: "delete", ID: id}); err != nil {
		t.Fatal(err)
	}
	if d.route() != nil || len(d.library.Routes) != 0 {
		t.Fatal("route remains selected")
	}
	if _, err := os.Stat(filepath.Join(root, "deleted-routes", id+".json")); err != nil {
		t.Fatal("deleted copy not retained")
	}
	for _, bad := range []string{`<!DOCTYPE x><gpx/>`, `<gpx><trkpt lat="NaN" lon="1"/></gpx>`, `<gpx><trkpt lat="91" lon="1"/></gpx>`, `<gpx><trkpt lat="1" lon="1"/></gpx>`} {
		if _, err := importDesktopGPX(bad, "bad.gpx"); err == nil {
			t.Fatal("bad route accepted")
		}
	}
	for _, name := range []string{" ", "a\nb", strings.Repeat("路", 81)} {
		if _, err := routeName(name); err == nil {
			t.Fatal("bad route name accepted")
		}
	}
}
func TestDesktopStartPersistsRecoveryBeforeCustomRouteDispatch(t *testing.T) {
	d := newDesktopController(t.TempDir())
	_, err := d.dispatch(DesktopRequest{Action: "import", Name: "test.gpx", Text: desktopGPX})
	if err != nil {
		t.Fatal(err)
	}
	c, _ := fakeClient(Event{})
	c.events = make(chan Event, 2)
	reader, writer := io.Pipe()
	c.input = writer
	defer reader.Close()
	defer writer.Close()
	requests := make(chan Request, 1)
	go func() {
		var r Request
		_ = json.NewDecoder(reader).Decode(&r)
		requests <- r
		c.events <- Event{Type: "accepted", At: time.Now().UTC()}
	}()
	d.a.client = c
	d.a.selected = &Device{ID: "test-phone"}
	if _, err := d.dispatch(DesktopRequest{Action: "start"}); err != nil {
		t.Fatal(err)
	}
	saved, err := loadSession(d.a.root)
	if err != nil || saved == nil || saved.Backend != "coredevice" || d.active == nil {
		t.Fatal("lost recovery")
	}
	request := <-requests
	if len(request.Points) != 2 || request.Seconds != d.route().Duration || !request.HoldAtEnd {
		t.Fatal("custom route not dispatched")
	}
	if _, err := d.dispatch(DesktopRequest{Action: "rename", ID: d.route().ID, Name: "blocked"}); err == nil {
		t.Fatal("edited active route")
	}
	d.record(Event{Type: "cleared"})
	if d.a.pending != nil || d.active != nil || d.snapshot().Recovery {
		t.Fatal("automatic clear did not retire UI session")
	}
}
func TestDesktopCorruptLibraryIsNotOverwritten(t *testing.T) {
	root := t.TempDir()
	p := filepath.Join(root, "desktop-library.json")
	original := []byte("broken")
	if err := os.WriteFile(p, original, 0600); err != nil {
		t.Fatal(err)
	}
	d := newDesktopController(root)
	if d.libraryReady {
		t.Fatal("corrupt library accepted")
	}
	if _, err := d.dispatch(DesktopRequest{Action: "import", Name: "route", Text: desktopGPX}); err == nil {
		t.Fatal("corrupt catalog overwritten")
	}
	data, _ := os.ReadFile(p)
	if string(data) != "broken" {
		t.Fatal("original lost")
	}
}

func TestDesktopAutoClearRetiresExitingWorkerImmediately(t *testing.T) {
	d := newDesktopController(t.TempDir())
	session := Session{Schema: 1, DeviceID: "test-phone", Kind: "route", Backend: "coredevice", RequestedAt: time.Now()}
	if err := saveSession(d.a.root, session); err != nil {
		t.Fatal(err)
	}
	d.a.pending = &session
	d.active = &DesktopSession{Kind: "route", Started: time.Now(), Seconds: 120}
	c, _ := fakeClient(Event{Type: "cleared"})
	d.a.client = c
	d.drain()
	if d.a.client != nil || d.active != nil || d.snapshot().Recovery || d.snapshot().Connected {
		t.Fatal("completed worker reused by next playback")
	}
}

func TestDesktopIdleConnectionShutdownDoesNotSendLocationCommands(t *testing.T) {
	d := newDesktopController(t.TempDir())
	c, input := fakeClient(Event{})
	d.a.client = c
	if _, err := d.dispatch(DesktopRequest{Action: "shutdown"}); err != nil {
		t.Fatal(err)
	}
	if input.Len() != 0 || d.a.client != nil {
		t.Fatal("closing a read-only connection sent a location command")
	}
}
func TestDesktopReportOmitsCustomCoordinatesAndNames(t *testing.T) {
	d := newDesktopController(t.TempDir())
	_, _ = d.dispatch(DesktopRequest{Action: "import", Name: "private-name", Text: desktopGPX})
	path, err := d.dispatch(DesktopRequest{Action: "report"})
	if err != nil {
		t.Fatal(err)
	}
	data, _ := os.ReadFile(path)
	for _, secret := range []string{"31.2304", "121.4737", "湖畔", d.route().ID} {
		if strings.Contains(string(data), secret) {
			t.Fatal("private route leaked into report")
		}
	}
}

type customRouteFake struct {
	fakeNativeLocation
	custom []Point
}

func (f *customRouteFake) StartCustomRoute(points []Point, seconds float64) error {
	f.custom = append([]Point{}, points...)
	f.routes++
	f.seconds = seconds
	return nil
}
func TestCustomGPXRouteNaturallyCompletesAndAutoClears(t *testing.T) {
	t.Parallel()
	f := &customRouteFake{}
	requests := make(chan Request)
	disconnected := make(chan struct{})
	events := make(chan Event, 8)
	done := make(chan struct{})
	go func() { serveLocation(f, requests, disconnected, func(e Event) { events <- e }); close(done) }()
	<-events
	points := []Point{syntheticPoint(0), syntheticPoint(.4), syntheticPoint(1)}
	requests <- Request{Action: "play", Seconds: 5, Points: points}
	for _, want := range []string{"accepted", "completed", "cleared"} {
		select {
		case e := <-events:
			if e.Type != want {
				t.Fatalf("got %s want %s", e.Type, want)
			}
		case <-time.After(10 * time.Second):
			t.Fatal("custom playback never completed")
		}
	}
	<-done
	if len(f.custom) != 3 || f.routes != 1 || f.seconds != 5 || f.clears != 1 || len(f.points) != 0 {
		t.Fatal("custom route bypassed native playback or cleanup")
	}
}

func TestDesktopNaturalCompletionWaitsForManualClear(t *testing.T) {
	f := &customRouteFake{}
	requests := make(chan Request)
	disconnected := make(chan struct{})
	events := make(chan Event, 8)
	done := make(chan struct{})
	go func() { serveLocation(f, requests, disconnected, func(e Event) { events <- e }); close(done) }()
	defer close(disconnected)
	<-events
	points := []Point{syntheticPoint(0), syntheticPoint(1)}
	requests <- Request{Action: "play", Seconds: 5, Points: points, HoldAtEnd: true}
	for _, want := range []string{"accepted", "completed"} {
		select {
		case e := <-events:
			if e.Type != want {
				t.Fatalf("got %s want %s", e.Type, want)
			}
		case <-time.After(10 * time.Second):
			t.Fatal("no completion")
		}
	}
	select {
	case e := <-events:
		t.Fatalf("unexpected event after completion: %s", e.Type)
	case <-done:
		t.Fatal("worker exited after completion")
	case <-time.After(100 * time.Millisecond):
	}
	requests <- Request{Action: "clear"}
	if e := <-events; e.Type != "cleared" {
		t.Fatalf("manual clear: %s", e.Type)
	}
	<-done
	if f.clears != 1 {
		t.Fatalf("expected one manual clear, got %d", f.clears)
	}
}

func TestDesktopDiscoveryPreservesSelectionAndRecovery(t *testing.T) {
	d := newDesktopController(t.TempDir())
	a, b := Device{ID: "a", Model: "iPhoneA"}, Device{ID: "b", Model: "iPhoneB"}
	d.applyDiscovery(Event{Devices: []Device{a, b}, USBIDs: []string{"a", "b"}})
	d.a.selected = &d.devices[1]
	c, input := fakeClient(Event{})
	d.a.client = c
	d.applyDiscovery(Event{Devices: []Device{a}, USBIDs: []string{"a", "b"}})
	if d.a.selected == nil || d.a.selected.ID != "b" || d.a.client != c || input.Len() != 0 {
		t.Fatal("metadata refresh disrupted a connected selected phone")
	}
	d.a.pending = &Session{DeviceID: "b", Kind: "route"}
	d.active = &DesktopSession{Kind: "route", Seconds: 5}
	d.record(Event{Type: "completed"})
	if !d.active.Completed || !d.snapshot().Recovery {
		t.Fatal("completion lost recovery")
	}
	d.applyDiscovery(Event{Devices: []Device{a}, USBIDs: []string{"a"}})
	if d.a.selected != nil || d.a.client != nil || d.active != nil || !d.snapshot().Recovery {
		t.Fatal("disconnect incorrectly retargeted recovery")
	}
	if err := d.connect(); err == nil || err.Error() != "original_device_required" {
		t.Fatalf("unsafe reconnect: %v", err)
	}
	d.applyDiscovery(Event{Devices: []Device{a, b}, USBIDs: []string{"a", "b"}})
	if d.a.selected == nil || d.a.selected.ID != "b" {
		t.Fatal("original phone not rediscovered")
	}
}

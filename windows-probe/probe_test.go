package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"math"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

type fakeLocation struct {
	mu         sync.Mutex
	points     []Point
	clears     int
	closed     bool
	setError   error
	clearError error
}

func (f *fakeLocation) Set(p Point) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.points = append(f.points, p)
	return f.setError
}
func (f *fakeLocation) Clear() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.clears++
	return f.clearError
}
func (f *fakeLocation) Close() { f.mu.Lock(); defer f.mu.Unlock(); f.closed = true }

func TestSyntheticRouteDistanceAndBounds(t *testing.T) {
	a, b := syntheticPoint(0), syntheticPoint(1)
	distance := (b.Latitude - a.Latitude) * math.Pi / 180 * earthRadius
	if math.Abs(distance-300) > 0.001 {
		t.Fatalf("distance=%v", distance)
	}
	if syntheticPoint(-1) != a || syntheticPoint(2) != b || !a.valid() || !b.valid() {
		t.Fatal("route bounds")
	}
	for _, bad := range []float64{math.NaN(), math.Inf(1), 9, 1201} {
		if validDuration(bad) {
			t.Fatal("invalid duration accepted")
		}
	}
}

func TestPlaybackEndsAtEndpoint(t *testing.T) {
	f := &fakeLocation{}
	accepted := 0
	stats, err := playback(f, 10, make(chan struct{}), func() { accepted++ })
	if err != nil || accepted != 1 {
		t.Fatalf("accepted=%d err=%v", accepted, err)
	}
	if stats.Samples < 2 || f.points[len(f.points)-1] != syntheticPoint(1) {
		t.Fatal("missing endpoint")
	}
	if stats.ElapsedSeconds < 10 || stats.ElapsedSeconds > 15 {
		t.Fatalf("elapsed=%v", stats.ElapsedSeconds)
	}
	for i := 1; i < len(f.points); i++ {
		if f.points[i].Latitude < f.points[i-1].Latitude {
			t.Fatal("backwards playback")
		}
	}
}

func TestWorkerClearStopsPlaybackBeforeFurtherWrites(t *testing.T) {
	f := &fakeLocation{}
	requests := make(chan Request)
	disconnected := make(chan struct{})
	events := make(chan Event, 16)
	done := make(chan struct{})
	go func() { serveLocation(f, requests, disconnected, func(e Event) { events <- e }); close(done) }()
	if (<-events).Type != "ready" {
		t.Fatal("no ready")
	}
	requests <- Request{Action: "play", Seconds: 120}
	if (<-events).Type != "accepted" {
		t.Fatal("no accepted")
	}
	requests <- Request{Action: "clear"}
	if (<-events).Type != "cleared" {
		t.Fatal("no clear ack")
	}
	select {
	case <-done:
	case <-time.After(time.Second):
		t.Fatal("clear did not stop worker")
	}
	if f.clears != 1 || !f.closed || len(f.points) != 1 {
		t.Fatalf("clears=%d points=%d closed=%v", f.clears, len(f.points), f.closed)
	}
}

func TestWorkerParentEOFAndFailedSetAttemptCleanup(t *testing.T) {
	f := &fakeLocation{setError: errors.New("lost device after sending")}
	requests := make(chan Request)
	disconnected := make(chan struct{})
	events := make(chan Event, 8)
	done := make(chan struct{})
	go func() { serveLocation(f, requests, disconnected, func(e Event) { events <- e }); close(done) }()
	<-events
	requests <- Request{Action: "point"}
	e := <-events
	if e.Type != "error" || e.Code == "" {
		t.Fatal("failure not surfaced")
	}
	close(disconnected)
	<-done
	if f.clears != 1 || !f.closed {
		t.Fatal("uncertain send not cleaned up")
	}
}

type bufferCloser struct{ bytes.Buffer }

func (b *bufferCloser) Close() error { return nil }
func fakeClient(event Event) (*workerClient, *bufferCloser) {
	input := &bufferCloser{}
	events := make(chan Event, 2)
	events <- event
	done := make(chan struct{})
	close(done)
	return &workerClient{input: input, events: events, done: done}, input
}

func TestStartDoesNotDispatchWhenRecoveryWriteFails(t *testing.T) {
	root := filepath.Join(t.TempDir(), "not-a-directory")
	if err := os.WriteFile(root, []byte("block"), 0600); err != nil {
		t.Fatal(err)
	}
	c, input := fakeClient(Event{})
	lines := make(chan string, 1)
	lines <- "START"
	a := &app{root: root, ctx: context.Background(), input: lines, client: c, selected: &Device{ID: "test-phone"}, report: newReport()}
	if a.start("route") == nil || input.Len() != 0 || a.pending != nil {
		t.Fatal("sent without recovery record")
	}
}

func TestChangingPhoneRetiresBoundWorkerAndRecoveryLocksTarget(t *testing.T) {
	c, _ := fakeClient(Event{})
	a := &app{client: c, selected: &Device{ID: "phone-a"}}
	if err := a.selectDevice(Device{ID: "phone-b"}); err != nil || a.client != nil || a.selected.ID != "phone-b" {
		t.Fatal("worker reused across devices")
	}
	a.pending = &Session{DeviceID: "phone-b"}
	if a.selectDevice(Device{ID: "phone-c"}) == nil || a.selected.ID != "phone-b" {
		t.Fatal("recovery retargeted another phone")
	}
}

func TestClearOnlyRetiresRecoveryAfterAcknowledgement(t *testing.T) {
	for _, ok := range []bool{false, true} {
		t.Run(map[bool]string{true: "success", false: "failure"}[ok], func(t *testing.T) {
			root := t.TempDir()
			session := Session{Schema: 1, DeviceID: "test-phone", Kind: "route", RequestedAt: time.Now()}
			if err := saveSession(root, session); err != nil {
				t.Fatal(err)
			}
			event := Event{Type: "error", Code: "device_timeout"}
			if ok {
				event = Event{Type: "cleared"}
			}
			c, _ := fakeClient(event)
			a := &app{root: root, ctx: context.Background(), client: c, pending: &session, report: newReport()}
			err := a.clear(context.Background())
			saved, loadErr := loadSession(root)
			if loadErr != nil {
				t.Fatal(loadErr)
			}
			if ok && (err != nil || saved != nil || a.pending != nil) {
				t.Fatal("success did not retire record")
			}
			if !ok && (err == nil || saved == nil || a.pending == nil) {
				t.Fatal("failure lost recovery record")
			}
		})
	}
}

func TestRecoverySurvivesReopenAndCorruptStateBlocksStart(t *testing.T) {
	root := t.TempDir()
	session := Session{Schema: 1, DeviceID: "00000000-TESTPRIVATE", Kind: "route", RequestedAt: time.Now().UTC()}
	if err := saveSession(root, session); err != nil {
		t.Fatal(err)
	}
	saved, err := loadSession(root)
	if err != nil || saved.DeviceID != session.DeviceID {
		t.Fatal("reopen failed")
	}
	if err := os.WriteFile(filepath.Join(root, "session.json"), []byte(`{"schema":999}`), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := loadSession(root); err == nil {
		t.Fatal("corruption ignored")
	}
	c, input := fakeClient(Event{})
	a := &app{invalidState: true, client: c}
	if a.start("route") == nil || input.Len() != 0 {
		t.Fatal("corrupt recovery allowed start")
	}
}

func TestReportDoesNotSerializePrivateStateOrLibraryErrors(t *testing.T) {
	root := t.TempDir()
	privateID := "00000000-TESTPRIVATE"
	if err := saveSession(root, Session{Schema: 1, DeviceID: privateID, Kind: "point", RequestedAt: time.Now()}); err != nil {
		t.Fatal(err)
	}
	r := newReport()
	r.RecoveryPending = true
	r.add("connect", "error", errorCode(errors.New("instruments unavailable on "+privateID+" /Users/private-name/secret/pairing 31.2304")), nil)
	path, err := r.export(root)
	if err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	for _, secret := range []string{privateID, "private-name", "31.2304", "pairing", "device_id", "latitude", "longitude"} {
		if bytes.Contains(data, []byte(secret)) {
			t.Fatalf("report includes %q", secret)
		}
	}
	var decoded map[string]any
	if json.Unmarshal(data, &decoded) != nil {
		t.Fatal("invalid report JSON")
	}
}

func TestWorkerWaitTimeoutAndEnvironmentIsolation(t *testing.T) {
	c := &workerClient{events: make(chan Event)}
	if _, err := c.wait(context.Background(), "ready", time.Millisecond, func(Event) {}); err == nil || err.Error() != "device_timeout" {
		t.Fatal("missing timeout")
	}
	env := workerEnvironment([]string{"PATH=/bin", "GO_IOS_AGENT_HOST=remote", "ENABLE_GO_IOS_AGENT=user", "udid=secret", "USBMUXD_SOCKET_ADDRESS=tcp://remote", "Go_Ios_udid=secret"})
	if strings.Join(env, "\n") != "PATH=/bin" {
		t.Fatalf("unsafe environment: %v", env)
	}
}

func TestAtomicReplacementAndGPX(t *testing.T) {
	path := filepath.Join(t.TempDir(), "中文目录", "state.json")
	for _, s := range []string{"old", "new"} {
		if err := writeAtomic(path, []byte(s)); err != nil {
			t.Fatal(err)
		}
	}
	data, _ := os.ReadFile(path)
	if string(data) != "new" {
		t.Fatal("replace failed")
	}
	gpx := syntheticGPX()
	if bytes.Count(gpx, []byte("<trkpt ")) != 241 || !bytes.Contains(gpx, []byte("2026-01-01T00:02:00Z")) {
		t.Fatal("wrong GPX fixture")
	}
}

var _ io.WriteCloser = (*bufferCloser)(nil)

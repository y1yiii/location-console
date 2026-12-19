package main

import (
	"encoding/json"
	"math"
	"strings"
	"testing"
	"time"
)

func TestNativeRouteRequestCarriesSpeedAndNativeDistancePacing(t *testing.T) {
	input, err := nativeRouteInput(120)
	if err != nil {
		t.Fatal(err)
	}
	request := nativeLocationRequest("startlocationsimulation", input)
	if input["speed"] != 2.5 || request["CoreDevice.CoreDeviceDDIProtocolVersion"] != int64(2) ||
		request["CoreDevice.actionIdentifier"] != "com.apple.coredevice.action.startlocationsimulation" {
		t.Fatal("wrong native route request")
	}
	points := input["waypoints"].([]interface{})
	if len(points) != 2 || points[0].(map[string]interface{})["latitude"] != syntheticPoint(0).Latitude || points[1].(map[string]interface{})["latitude"] != syntheticPoint(1).Latitude {
		t.Fatal("route endpoints changed")
	}
	if input["pacing"].(map[string]interface{})["distance"].(map[string]interface{})["_0"] != 1.25 {
		t.Fatal("incorrect pacing units")
	}
	for _, duration := range []float64{math.NaN(), 0, 1201} {
		if _, err := nativeRouteInput(duration); err == nil {
			t.Fatal("invalid duration accepted")
		}
	}
}

func TestNativeReplyRequiresAcknowledgedOutput(t *testing.T) {
	for _, reply := range []map[string]interface{}{
		{}, {"CoreDevice.error": map[string]interface{}{"code": 1001}},
		{"CoreDevice.output": map[string]interface{}{}, "CoreDevice.invocationIdentifier": "other"},
	} {
		if nativeReplyOK(reply, "expected") == nil {
			t.Fatal("unconfirmed response accepted")
		}
	}
	if nativeReplyOK(map[string]interface{}{"CoreDevice.output": map[string]interface{}{}}, "expected") != nil {
		t.Fatal("empty success output rejected")
	}
}

type fakeNativeLocation struct {
	fakeLocation
	routes  int
	seconds float64
}

func (f *fakeNativeLocation) StartRoute(seconds float64) error {
	f.routes++
	f.seconds = seconds
	return nil
}

func TestNativePlaybackSubmitsOneRouteThenClearsWithoutPointStreaming(t *testing.T) {
	f := &fakeNativeLocation{}
	requests := make(chan Request)
	disconnected := make(chan struct{})
	events := make(chan Event, 8)
	done := make(chan struct{})
	go func() { serveLocation(f, requests, disconnected, func(e Event) { events <- e }); close(done) }()
	<-events
	requests <- Request{Action: "play", Seconds: 120}
	if (<-events).Type != "accepted" {
		t.Fatal("no route acknowledgement")
	}
	requests <- Request{Action: "clear"}
	if (<-events).Type != "cleared" {
		t.Fatal("no clear acknowledgement")
	}
	<-done
	if f.routes != 1 || f.seconds != 120 || len(f.points) != 0 || f.clears != 1 {
		t.Fatal("native route streamed points or failed cleanup")
	}
}

func TestNativeRecoveryRemembersBackendAndLegacyRecoveryUsesDVT(t *testing.T) {
	root := t.TempDir()
	session := Session{Schema: 1, DeviceID: "test-phone", Kind: "route", Backend: "coredevice", RequestedAt: time.Now()}
	if err := saveSession(root, session); err != nil {
		t.Fatal(err)
	}
	saved, err := loadSession(root)
	if err != nil {
		t.Fatal(err)
	}
	if sessionBackend("dvt", saved) != "coredevice" {
		t.Fatal("native session cleared with wrong backend")
	}
	if sessionBackend("coredevice", &Session{}) != "dvt" {
		t.Fatal("legacy session misrouted")
	}
	if sessionBackend("coredevice", nil) != "coredevice" {
		t.Fatal("requested backend lost")
	}
}

func TestWorkerOccurrenceTimeSurvivesDelayedMenuRecording(t *testing.T) {
	at := time.Now().Add(-time.Minute).UTC()
	a := &app{report: newReport()}
	a.record(Event{At: at, Type: "completed", Stats: PlaybackStats{Samples: 1, ElapsedSeconds: 120}})
	if !a.report.Records[0].At.Equal(at) {
		t.Fatal("occurrence time replaced by dequeue time")
	}
	data, _ := json.Marshal(a.report)
	if strings.Contains(string(data), "device_id") {
		t.Fatal("report exposed private recovery state")
	}
}

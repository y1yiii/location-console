package main

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"

	"github.com/danielpaulus/go-ios/ios"
)

func testEntry(id, transport string) ios.DeviceEntry {
	return ios.DeviceEntry{Properties: ios.DeviceProperties{SerialNumber: id, ConnectionType: transport}}
}

func TestDiscoveryDistinguishesEmptyEnumerationFromFailure(t *testing.T) {
	read := func(ios.DeviceEntry) (deviceInfo, error) {
		t.Fatal("unexpected metadata read")
		return deviceInfo{}, nil
	}
	_, d, err := discoverDevices(func() (ios.DeviceList, error) { return ios.DeviceList{}, nil }, read)
	if err != nil || !d.Enumerated || discoveryProblem(d) != "no_usb_device" {
		t.Fatal("empty USB list misclassified")
	}
	_, d, err = discoverDevices(func() (ios.DeviceList, error) { return ios.DeviceList{}, errors.New("connection refused") }, read)
	if err == nil || d.Enumerated || len(d.Issues) != 1 || d.Issues[0].Stage != "usbmux_list" {
		t.Fatal("enumeration failure lost")
	}
	r := newReport()
	data, _ := json.Marshal(r)
	if !strings.Contains(string(data), `"usb_iphone_count":null`) {
		t.Fatal("unchecked count presented as zero")
	}
}

func TestUnreadableUSBDeviceDoesNotHideOtherPhone(t *testing.T) {
	list := func() (ios.DeviceList, error) {
		return ios.DeviceList{DeviceList: []ios.DeviceEntry{testEntry("PRIVATE-A", "USB"), testEntry("PRIVATE-B", "USB")}}, nil
	}
	read := func(d ios.DeviceEntry) (deviceInfo, error) {
		if d.Properties.SerialNumber == "PRIVATE-A" {
			return deviceInfo{}, errors.New("could not retrieve PairRecord for PRIVATE-A /secret/home")
		}
		return deviceInfo{class: "iPhone", model: "iPhone17,2", version: "27.0"}, nil
	}
	devices, d, err := discoverDevices(list, read)
	if err != nil || len(devices) != 1 || devices[0].ID != "PRIVATE-B" || d.USBEntries != 2 || d.InfoFailures != 1 || d.ReadyIPhones != 1 {
		t.Fatalf("lost partial discovery: %#v", d)
	}
	if d.Issues[0].Stage != "lockdown_values" || d.Issues[0].Code != "unlock_or_trust" {
		t.Fatal("pairing error not classified")
	}
	a := &app{report: newReport()}
	a.record(Event{Type: "devices", Discovery: d})
	data, _ := json.Marshal(a.report)
	for _, secret := range []string{"PRIVATE-A", "PRIVATE-B", "/secret/home", "SerialNumber"} {
		if strings.Contains(string(data), secret) {
			t.Fatalf("report leaked %s", secret)
		}
	}
}

func TestMetadataFailurePreservesUSBPresence(t *testing.T) {
	list := func() (ios.DeviceList, error) {
		return ios.DeviceList{DeviceList: []ios.DeviceEntry{testEntry("PRIVATE-A", "USB")}}, nil
	}
	_, d, err := discoverDevices(list, func(ios.DeviceEntry) (deviceInfo, error) { return deviceInfo{}, errors.New("InvalidHostID") })
	if err != nil || d.USBEntries != 1 || d.InfoFailures != 1 || d.ReadyIPhones != 0 || discoveryProblem(d) != "unlock_or_trust" {
		t.Fatal("metadata failure became no USB device")
	}
}

func TestDiscoveryNeverSilentlySelectsWirelessOrUnknownTransport(t *testing.T) {
	list := func() (ios.DeviceList, error) {
		return ios.DeviceList{DeviceList: []ios.DeviceEntry{testEntry("A", "Network"), testEntry("B", "")}}, nil
	}
	devices, d, err := discoverDevices(list, func(ios.DeviceEntry) (deviceInfo, error) { t.Fatal("read non-USB device"); return deviceInfo{}, nil })
	if err != nil || len(devices) != 0 || d.NetworkEntries != 1 || d.UnknownTransport != 1 || discoveryProblem(d) != "unknown_device_transport" {
		t.Fatal("transport misclassified")
	}
}

func TestPairingAndDisconnectErrorVocabulary(t *testing.T) {
	for text, want := range map[string]string{"MissingPairRecord": "unlock_or_trust", "InvalidHostID": "unlock_or_trust", "PairingDialogResponsePending": "unlock_or_trust", "DeviceIsLocked": "unlock_or_trust", "read response: EOF": "device_disconnected"} {
		if got := errorCode(errors.New(text)); got != want {
			t.Fatalf("%s became %s", text, got)
		}
	}
}

package main

import (
	"github.com/danielpaulus/go-ios/ios"
	"strings"
)

type ScanIssue struct {
	Stage string `json:"stage"`
	Code  string `json:"code"`
}

// Counts and fixed codes only: no serial numbers, device names or raw errors.
type DiscoveryInfo struct {
	usbIDs           []string    // private enumeration evidence; never included in reports
	Enumerated       bool        `json:"enumerated"`
	RawEntries       int         `json:"raw_entries"`
	USBEntries       int         `json:"usb_entries"`
	NetworkEntries   int         `json:"network_entries"`
	UnknownTransport int         `json:"unknown_transport"`
	InfoFailures     int         `json:"info_failures"`
	NonIPhones       int         `json:"non_iphones"`
	Unclassified     int         `json:"unclassified"`
	ReadyIPhones     int         `json:"ready_iphones"`
	Issues           []ScanIssue `json:"issues"`
}

type deviceInfo struct{ class, model, version string }

func discoverDevices(list func() (ios.DeviceList, error), read func(ios.DeviceEntry) (deviceInfo, error)) ([]Device, *DiscoveryInfo, error) {
	diagnostic := &DiscoveryInfo{Issues: []ScanIssue{}}
	entries, err := list()
	if err != nil {
		diagnostic.Issues = append(diagnostic.Issues, ScanIssue{"usbmux_list", errorCode(err)})
		return nil, diagnostic, err
	}
	diagnostic.Enumerated = true
	diagnostic.RawEntries = len(entries.DeviceList)
	devices := []Device{}
	seen := map[string]bool{}
	for _, d := range entries.DeviceList {
		switch strings.ToLower(d.ConnectionTypeLabel()) {
		case "usb":
			diagnostic.USBEntries++
		case "network":
			diagnostic.NetworkEntries++
			continue
		default:
			diagnostic.UnknownTransport++
			continue
		}
		id := d.Properties.SerialNumber
		diagnostic.usbIDs = append(diagnostic.usbIDs, id)
		if seen[id] {
			continue
		}
		seen[id] = true
		info, err := read(d)
		if err != nil {
			diagnostic.InfoFailures++
			diagnostic.Issues = append(diagnostic.Issues, ScanIssue{"lockdown_values", errorCode(err)})
			continue // One unreadable device must not hide other usable iPhones.
		}
		if info.class != "iPhone" && !strings.HasPrefix(info.model, "iPhone") {
			if info.class == "" && info.model == "" {
				diagnostic.Unclassified++
			} else {
				diagnostic.NonIPhones++
			}
			continue
		}
		devices = append(devices, Device{ID: id, Model: info.model, Version: info.version})
	}
	diagnostic.ReadyIPhones = len(devices)
	return devices, diagnostic, nil
}

func scanDevices() ([]Device, *DiscoveryInfo, error) {
	return discoverDevices(ios.ListDevices, func(d ios.DeviceEntry) (deviceInfo, error) {
		values, err := ios.GetValues(d)
		return deviceInfo{values.Value.DeviceClass, values.Value.ProductType, values.Value.ProductVersion}, err
	})
}

func discoveryProblem(d *DiscoveryInfo) string {
	if d == nil {
		return "device_connection_unavailable"
	}
	if d.InfoFailures > 0 {
		for _, issue := range d.Issues {
			if issue.Code == "unlock_or_trust" {
				return issue.Code
			}
		}
		return "device_info_unavailable"
	}
	if d.UnknownTransport > 0 {
		return "unknown_device_transport"
	}
	if d.USBEntries == 0 {
		return "no_usb_device"
	}
	return "no_compatible_iphone"
}

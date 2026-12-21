package main

import (
	"fmt"
	"time"

	"github.com/danielpaulus/go-ios/ios"
	"github.com/danielpaulus/go-ios/ios/coredevice"
	"github.com/danielpaulus/go-ios/ios/xpc"
	"github.com/google/uuid"
)

const locationFeature = "com.apple.coredevice.feature.simulatelocation"
const locationService = "com.apple.coredevice.locationservice"
const locationActionPrefix = "com.apple.coredevice.action."

// Action names and route input schema are based on public MIT-licensed
// implementations, pinned and credited in COREDEVICE-NOTICES.md. All transport
// and authenticated device communication remain in the established go-ios API.
func nativeLocationRequest(action string, input map[string]interface{}) map[string]interface{} {
	request := coredevice.BuildRequest(uuid.New().String(), locationFeature, input)
	request["CoreDevice.CoreDeviceDDIProtocolVersion"] = int64(2)
	request["CoreDevice.actionIdentifier"] = locationActionPrefix + action
	return request
}

func nativeRouteInput(seconds float64) (map[string]interface{}, error) {
	if !validDuration(seconds) {
		return nil, fmt.Errorf("invalid_duration")
	}
	start, end := syntheticPoint(0), syntheticPoint(1)
	return map[string]interface{}{
		"speed": 300.0 / seconds,
		"waypoints": []interface{}{
			map[string]interface{}{"latitude": start.Latitude, "longitude": start.Longitude},
			map[string]interface{}{"latitude": end.Latitude, "longitude": end.Longitude},
		},
		// Native distance pacing: at 2.5 m/s, 1.25 m corresponds to ~0.5 s.
		"pacing": map[string]interface{}{"distance": map[string]interface{}{"_0": 300.0 / seconds * 0.5}},
	}, nil
}

func nativeReplyOK(reply map[string]interface{}, invocation string) error {
	if value, ok := reply["CoreDevice.error"]; ok && value != nil {
		return fmt.Errorf("coredevice_request_rejected")
	}
	if value, ok := reply["CoreDevice.invocationIdentifier"]; ok && value != invocation {
		return fmt.Errorf("coredevice_reply_mismatch")
	}
	if _, ok := reply["CoreDevice.output"]; !ok {
		return fmt.Errorf("coredevice_reply_unrecognized")
	}
	return nil
}

type coreDeviceLocation struct{ device ios.DeviceEntry }

func (l *coreDeviceLocation) invoke(action string, input map[string]interface{}) error {
	connection, err := ios.ConnectToXpcServiceTunnelIface(l.device, locationService)
	if err != nil {
		return err
	}
	defer connection.Close()
	request := nativeLocationRequest(action, input)
	if err = connection.Send(request, xpc.HeartbeatRequestFlag); err != nil {
		return err
	}
	reply, err := connection.ReceiveOnServerClientStream()
	if err != nil {
		return err
	}
	return nativeReplyOK(reply, request["CoreDevice.invocationIdentifier"].(string))
}

func (l *coreDeviceLocation) Set(point Point) error {
	if !point.valid() {
		return fmt.Errorf("invalid_coordinate")
	}
	return l.invoke("setsimulatedlocation", map[string]interface{}{"latitude": point.Latitude, "longitude": point.Longitude})
}
func (l *coreDeviceLocation) Clear() error {
	return l.invoke("clearsimulatedlocation", map[string]interface{}{})
}
func (l *coreDeviceLocation) Close() {} // Each action owns its XPC connection; the worker owns the tunnel.
func (l *coreDeviceLocation) StartRoute(seconds float64) error {
	input, err := nativeRouteInput(seconds)
	if err != nil {
		return err
	}
	return l.invoke("startlocationsimulation", input)
}

type nativeRouteRunner interface{ StartRoute(float64) error }

func nativePlayback(location nativeRouteRunner, seconds float64, stop <-chan struct{}, accepted func()) (PlaybackStats, error) {
	var stats PlaybackStats
	if !validDuration(seconds) {
		return stats, fmt.Errorf("invalid_duration")
	}
	select {
	case <-stop:
		return stats, nil
	default:
	}
	start := time.Now()
	if err := location.StartRoute(seconds); err != nil {
		return stats, err
	}
	stats.Samples = 1 // One native route request, not one host send per coordinate.
	stats.MaxSendSeconds = time.Since(start).Seconds()
	accepted()
	// Start the host timer after acknowledgement, then allow two nominal
	// sample intervals for the phone to publish the endpoint before clearing.
	timer := time.NewTimer(time.Duration(seconds*float64(time.Second)) + time.Second)
	defer timer.Stop()
	select {
	case <-stop:
	case <-timer.C:
	}
	stats.ElapsedSeconds = time.Since(start).Seconds()
	return stats, nil
}

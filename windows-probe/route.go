package main

import (
	"encoding/xml"
	"fmt"
	"math"
	"time"
)

const earthRadius = 6371000.0

type Point struct {
	Latitude  float64 `json:"latitude"`
	Longitude float64 `json:"longitude"`
}

func (p Point) valid() bool {
	return !math.IsNaN(p.Latitude) && !math.IsNaN(p.Longitude) &&
		!math.IsInf(p.Latitude, 0) && !math.IsInf(p.Longitude, 0) &&
		math.Abs(p.Latitude) <= 90 && math.Abs(p.Longitude) <= 180
}

// A public synthetic test segment, never derived from the user's route library.
func syntheticPoint(fraction float64) Point {
	fraction = math.Max(0, math.Min(1, fraction))
	return Point{31.2304 + 300.0/earthRadius*180/math.Pi*fraction, 121.4737}
}

func validDuration(seconds float64) bool {
	return !math.IsNaN(seconds) && !math.IsInf(seconds, 0) && seconds >= 10 && seconds <= 1200
}

type Location interface {
	Set(Point) error
	Clear() error
	Close()
}

type PlaybackStats struct {
	Samples        int     `json:"samples"`
	ElapsedSeconds float64 `json:"elapsed_seconds"`
	MaxSendSeconds float64 `json:"max_send_seconds"`
}

// Use elapsed monotonic time rather than accumulating sleeps. A late send skips
// stale positions instead of bursting them; this remains coordinate streaming,
// and makes no claim about the device's CLLocation.speed.
func playback(location Location, seconds float64, stop <-chan struct{}, accepted func()) (PlaybackStats, error) {
	if native, ok := location.(nativeRouteRunner); ok {
		return nativePlayback(native, seconds, stop, accepted)
	}
	var stats PlaybackStats
	if !validDuration(seconds) {
		return stats, fmt.Errorf("invalid_duration")
	}
	start := time.Now()
	for {
		select {
		case <-stop:
			return stats, nil
		default:
		}
		elapsed := time.Since(start).Seconds()
		fraction := math.Min(1, elapsed/seconds)
		sent := time.Now()
		if err := location.Set(syntheticPoint(fraction)); err != nil {
			return stats, err
		}
		stats.Samples++
		stats.ElapsedSeconds = time.Since(start).Seconds()
		stats.MaxSendSeconds = math.Max(stats.MaxSendSeconds, time.Since(sent).Seconds())
		if stats.Samples == 1 {
			accepted()
		}
		if fraction >= 1 {
			return stats, nil
		}
		next := (math.Floor(time.Since(start).Seconds()/0.5) + 1) * 0.5
		next = math.Min(next, seconds)
		timer := time.NewTimer(time.Until(start.Add(time.Duration(next * float64(time.Second)))))
		select {
		case <-stop:
			timer.Stop()
			return stats, nil
		case <-timer.C:
		}
	}
}

func syntheticGPX() []byte {
	start := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	text := xml.Header + `<gpx version="1.1" creator="Bifrost Probe" xmlns="http://www.topografix.com/GPX/1/1"><trk><name>Bifrost synthetic 300m 120s</name><trkseg>`
	for i := 0; i <= 240; i++ {
		p := syntheticPoint(float64(i) / 240)
		text += fmt.Sprintf(`<trkpt lat="%.9f" lon="%.9f"><time>%s</time></trkpt>`, p.Latitude, p.Longitude, start.Add(time.Duration(i)*500*time.Millisecond).Format(time.RFC3339Nano))
	}
	return []byte(text + `</trkseg></trk></gpx>`)
}

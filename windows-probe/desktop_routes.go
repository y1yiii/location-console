package main

import (
	"encoding/json"
	"encoding/xml"
	"fmt"
	"github.com/google/uuid"
	"io"
	"math"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

type DesktopRoute struct {
	ID       string  `json:"id"`
	Name     string  `json:"name"`
	Points   []Point `json:"points"`
	Distance float64 `json:"distance"`
	Duration float64 `json:"duration"`
}
type DesktopLibrary struct {
	Version  int            `json:"version"`
	Routes   []DesktopRoute `json:"routes"`
	Selected string         `json:"selected"`
}

func routeDistance(points []Point) float64 {
	total := 0.0
	for i := 1; i < len(points); i++ {
		a, b := points[i-1], points[i]
		r := math.Pi / 180
		x := math.Pow(math.Sin((b.Latitude-a.Latitude)*r/2), 2) + math.Cos(a.Latitude*r)*math.Cos(b.Latitude*r)*math.Pow(math.Sin((b.Longitude-a.Longitude)*r/2), 2)
		total += 6371008.8 * 2 * math.Asin(math.Sqrt(math.Min(1, math.Max(0, x))))
	}
	return total
}
func validateCustomRoute(points []Point, seconds float64) error {
	if len(points) < 2 || len(points) > 20000 || math.IsNaN(seconds) || math.IsInf(seconds, 0) || seconds < 5 || seconds > 86400 {
		return fmt.Errorf("invalid_route")
	}
	for _, p := range points {
		if !p.valid() {
			return fmt.Errorf("invalid_coordinate")
		}
	}
	distance := routeDistance(points)
	speed := distance / seconds
	if distance < 1 || !isFinite(speed) || speed < 0.05 || speed > 100 {
		return fmt.Errorf("invalid_route_speed")
	}
	return nil
}
func isFinite(v float64) bool { return !math.IsNaN(v) && !math.IsInf(v, 0) }
func routeName(s string) (string, error) {
	s = strings.TrimSpace(s)
	if s == "" || utf8.RuneCountInString(s) > 80 {
		return "", fmt.Errorf("invalid_route_name")
	}
	for _, r := range s {
		if unicode.IsControl(r) {
			return "", fmt.Errorf("invalid_route_name")
		}
	}
	return s, nil
}
func importDesktopGPX(text, name string) (DesktopRoute, error) {
	fail := func() (DesktopRoute, error) { return DesktopRoute{}, fmt.Errorf("invalid_gpx") }
	if len(text) > 20000000 || strings.Contains(strings.ToUpper(text), "<!DOCTYPE") {
		return fail()
	}
	decoder := xml.NewDecoder(strings.NewReader(text))
	var track, route, way []Point
	var title string
	stack := []string{}
	for {
		token, err := decoder.Token()
		if err == io.EOF {
			break
		}
		if err != nil {
			return fail()
		}
		switch x := token.(type) {
		case xml.StartElement:
			parent := ""
			if len(stack) > 0 {
				parent = stack[len(stack)-1]
			}
			if x.Name.Local == "name" && (parent == "trk" || parent == "rte") && title == "" {
				var value string
				if decoder.DecodeElement(&value, &x) != nil {
					return fail()
				}
				title = value
				continue
			}
			switch x.Name.Local {
			case "trkpt", "rtept", "wpt":
				var lat, lon string
				for _, a := range x.Attr {
					if a.Name.Local == "lat" {
						lat = a.Value
					}
					if a.Name.Local == "lon" {
						lon = a.Value
					}
				}
				a, e1 := strconv.ParseFloat(lat, 64)
				b, e2 := strconv.ParseFloat(lon, 64)
				p := Point{a, b}
				if e1 != nil || e2 != nil || !p.valid() {
					return fail()
				}
				switch x.Name.Local {
				case "trkpt":
					track = append(track, p)
				case "rtept":
					route = append(route, p)
				case "wpt":
					way = append(way, p)
				}
				if len(track)+len(route)+len(way) > 20000 {
					return DesktopRoute{}, fmt.Errorf("route_too_large")
				}
			}
			stack = append(stack, x.Name.Local)
		case xml.EndElement:
			if len(stack) > 0 {
				stack = stack[:len(stack)-1]
			}
		}
	}
	points := track
	if len(points) == 0 {
		points = route
	}
	if len(points) == 0 {
		points = way
	}
	if len(points) < 2 {
		return fail()
	}
	if title == "" {
		title = strings.TrimSuffix(filepath.Base(name), filepath.Ext(name))
	}
	title, err := routeName(title)
	if err != nil {
		title = "导入路线"
	}
	distance := routeDistance(points)
	duration := math.Max(5, math.Round(distance/1000*300))
	if err := validateCustomRoute(points, duration); err != nil {
		return DesktopRoute{}, err
	}
	return DesktopRoute{uuid.New().String(), title, points, distance, duration}, nil
}
func loadDesktopLibrary(root string) (DesktopLibrary, error) {
	empty := DesktopLibrary{Version: 1, Routes: []DesktopRoute{}}
	data, err := os.ReadFile(filepath.Join(root, "desktop-library.json"))
	if os.IsNotExist(err) {
		return empty, nil
	}
	if err != nil {
		return empty, err
	}
	var lib DesktopLibrary
	if len(data) > 40000000 || json.Unmarshal(data, &lib) != nil || lib.Version != 1 {
		return empty, fmt.Errorf("library_invalid")
	}
	seen := map[string]bool{}
	for i, r := range lib.Routes {
		if _, err := uuid.Parse(r.ID); err != nil || seen[r.ID] {
			return empty, fmt.Errorf("library_invalid")
		}
		seen[r.ID] = true
		if _, err := routeName(r.Name); err != nil {
			return empty, fmt.Errorf("library_invalid")
		}
		if validateCustomRoute(r.Points, r.Duration) != nil {
			return empty, fmt.Errorf("library_invalid")
		}
		lib.Routes[i].Distance = routeDistance(r.Points)
	}
	if lib.Selected != "" && !seen[lib.Selected] {
		return empty, fmt.Errorf("library_invalid")
	}
	if lib.Routes == nil {
		lib.Routes = []DesktopRoute{}
	}
	return lib, nil
}
func saveDesktopLibrary(root string, lib DesktopLibrary) error {
	data, err := json.Marshal(lib)
	if err != nil {
		return err
	}
	if len(data) > 40000000 {
		return fmt.Errorf("library_full")
	}
	return writeAtomic(filepath.Join(root, "desktop-library.json"), data)
}

#!/usr/bin/env python3
"""Exercise the shipped monitor on macOS without requesting location access."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'iPhone-定位诊断/LocationProbe.swift').read_text()
model = 'import SwiftUI\nimport CoreLocation\nimport Combine\n' + source[source.index('struct Sample:'):source.index('struct ProbeView:')]
checks = r'''
@main struct Regression {
    @MainActor static func main() {
        func point(_ timestamp: Date, _ latitude: Double = 31.2304) -> CLLocation {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: 121.4737),
                       altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5,
                       course: 0, speed: 2.5, timestamp: timestamp)
        }
        let manager = CLLocationManager()
        let monitor = LocationMonitor()
        monitor.running = true
        let old = point(Date().addingTimeInterval(-355))
        monitor.locationManager(manager, didUpdateLocations: [old])
        precondition(monitor.count == 1 && monitor.historicalCount == 1 && monitor.latestSample == nil)
        let first = point(Date().addingTimeInterval(-0.1))
        monitor.locationManager(manager, didUpdateLocations: [first])
        precondition(monitor.latestSample?.location.timestamp == first.timestamp)
        monitor.locationManager(manager, didFailWithError: NSError(domain: kCLErrorDomain, code: 0))
        precondition(monitor.running && monitor.waitingForLocation && monitor.status.contains("暂时无法"))
        // Old callbacks cannot clear the waiting status or roll the display back.
        monitor.locationManager(manager, didUpdateLocations: [old, first])
        precondition(monitor.waitingForLocation && monitor.latestSample?.location.timestamp == first.timestamp)
        let newer = point(Date(), 31.23041)
        monitor.locationManager(manager, didUpdateLocations: [newer])
        precondition(!monitor.waitingForLocation && monitor.status.contains("记录中"))
        let acceptedID = monitor.latestSample!.id
        monitor.locationManager(manager, didUpdateLocations: [old])
        precondition(monitor.latestSample!.id == acceptedID && monitor.count == 6)
        let stamp = Date()
        precondition(Sample.state(for: point(stamp.addingTimeInterval(20)), receivedAt: stamp, latestTimestamp: nil) == "invalid_timestamp")
        precondition(Sample.state(for: point(stamp.addingTimeInterval(-0.5)), receivedAt: stamp, latestTimestamp: stamp) == "out_of_order")
        precondition(!monitor.latestSample!.isCurrent(at: newer.timestamp.addingTimeInterval(11)))
        monitor.running = false
        let status = monitor.status
        monitor.locationManager(manager, didFailWithError: NSError(domain: kCLErrorDomain, code: 0))
        precondition(monitor.status == status)
        print("PASS: cached, duplicate and out-of-order callbacks; temporary error recovery; timed expiry; stopped callbacks; raw sample counts")
    }
}
'''
with tempfile.TemporaryDirectory(prefix='bifrost-probe-regression-') as folder:
    folder = Path(folder)
    swift = folder / 'Regression.swift'
    swift.write_text(model + checks)
    exe = folder / 'regression'
    subprocess.run(['xcrun', 'swiftc', '-parse-as-library', '-module-cache-path', str(folder/'cache'), str(swift), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)

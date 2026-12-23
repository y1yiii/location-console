import SwiftUI
import MapKit

struct CoordinateMap: NSViewRepresentable {
    var selectedPoint: Point?
    var seed: Point?
    var isEnabled: Bool
    var onSelect: (Point) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> MKMapView {
        let map=MKMapView()
        map.delegate=context.coordinator
        map.mapType = .mutedStandard
        map.showsZoomControls=true
        map.showsCompass=true
        map.appearance=NSAppearance(named:.darkAqua)
        let point=selectedPoint ?? seed ?? Point(latitude:31.2304,longitude:121.4737)
        map.setRegion(MKCoordinateRegion(center:CLLocationCoordinate2D(latitude:point.latitude,longitude:point.longitude),span:MKCoordinateSpan(latitudeDelta:0.04,longitudeDelta:0.04)),animated:false)
        let click=NSClickGestureRecognizer(target:context.coordinator,action:#selector(Coordinator.pick(_:)))
        map.addGestureRecognizer(click)
        context.coordinator.click=click
        map.setAccessibilityLabel("固定定位选点地图，点击地图选点，也可在下方输入经纬度")
        return map
    }
    func updateNSView(_ map:MKMapView,context:Context) {
        context.coordinator.parent=self
        context.coordinator.click?.isEnabled=isEnabled
        map.isScrollEnabled=isEnabled; map.isZoomEnabled=isEnabled
        guard context.coordinator.lastSelection != selectedPoint else {return}
        context.coordinator.lastSelection=selectedPoint
        map.removeAnnotations(map.annotations)
        if let point=selectedPoint {
            let pin=MKPointAnnotation()
            pin.coordinate=CLLocationCoordinate2D(latitude:point.latitude,longitude:point.longitude)
            pin.title="待应用位置"
            map.addAnnotation(pin)
            if !map.visibleMapRect.contains(MKMapPoint(pin.coordinate)) {map.setCenter(pin.coordinate,animated:false)}
        }
    }
    final class Coordinator:NSObject,MKMapViewDelegate {
        var parent:CoordinateMap
        var lastSelection:Point?
        weak var click:NSClickGestureRecognizer?
        init(_ parent:CoordinateMap) {self.parent=parent}
        @objc func pick(_ gesture:NSClickGestureRecognizer) {
            guard parent.isEnabled, let map=gesture.view as? MKMapView else {return}
            let coordinate=map.convert(gesture.location(in:map),toCoordinateFrom:map)
            select(coordinate)
        }
        func select(_ coordinate:CLLocationCoordinate2D) {
            let point=Point(latitude:coordinate.latitude,longitude:coordinate.longitude)
            if parent.isEnabled && point.valid {parent.onSelect(point)}
        }
        func mapView(_ mapView:MKMapView,viewFor annotation:MKAnnotation)->MKAnnotationView? {
            let marker=MKMarkerAnnotationView(annotation:annotation,reuseIdentifier:"selected-coordinate")
            marker.markerTintColor=NSColor(red:0.94,green:0.82,blue:0.20,alpha:1)
            marker.glyphTintColor = .black
            return marker
        }
    }
}

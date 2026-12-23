import SwiftUI
import CoreLocation
#if canImport(YandexMapsMobile)
import YandexMapsMobile

struct YandexNativeMapView: UIViewRepresentable {
    var userCoordinate: CLLocationCoordinate2D?
    var centerOnUserTrigger: Int

    func makeUIView(context: Context) -> YMKMapView {
        let mapView = YMKMapView(frame: .zero, vulkanPreferred: false)!
        mapView.mapWindow.map.isRotateGesturesEnabled = true
        mapView.mapWindow.map.isTiltGesturesEnabled = true

        let initial = userCoordinate ?? CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183)
        let point = YMKPoint(latitude: initial.latitude, longitude: initial.longitude)
        mapView.mapWindow.map.move(
            with: YMKCameraPosition(target: point, zoom: 14, azimuth: 0, tilt: 0)
        )

        // Слой пробок
        let trafficLayer = YMKMapKit.sharedInstance().createTrafficLayer(with: mapView.mapWindow)
        trafficLayer.setTrafficVisibleWithOn(true)

        // Слой местоположения пользователя
        let userLocationLayer = YMKMapKit.sharedInstance().createUserLocationLayer(with: mapView.mapWindow)
        userLocationLayer.setVisibleWithOn(true)
        userLocationLayer.isHeadingEnabled = true

        context.coordinator.lastTrigger = centerOnUserTrigger
        return mapView
    }

    func updateUIView(_ uiView: YMKMapView, context: Context) {
        if context.coordinator.lastTrigger != centerOnUserTrigger, let coord = userCoordinate {
            context.coordinator.lastTrigger = centerOnUserTrigger
            let point = YMKPoint(latitude: coord.latitude, longitude: coord.longitude)
            uiView.mapWindow.map.move(
                with: YMKCameraPosition(target: point, zoom: 15, azimuth: 0, tilt: 0),
                animation: YMKAnimation(type: .smooth, duration: 0.45),
                cameraCallback: nil
            )
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator {
        var lastTrigger: Int = 0
    }
}
#else
import MapKit

struct YandexNativeMapView: UIViewRepresentable {
    var userCoordinate: CLLocationCoordinate2D?
    var centerOnUserTrigger: Int

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.showsUserLocation = true
        let initial = userCoordinate ?? CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183)
        map.setRegion(
            MKCoordinateRegion(center: initial, span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)),
            animated: false
        )
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        if let coord = userCoordinate, centerOnUserTrigger > 0 {
            uiView.setRegion(
                MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)),
                animated: true
            )
        }
    }
}
#endif

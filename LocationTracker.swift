import Foundation
import CoreLocation
import Combine

@MainActor
final class LocationTracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isTracking = false
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var points: [JourneyPoint] = []
    @Published private(set) var totalDistanceKm: Double = 0
    @Published private(set) var lastRecordedAt: Date?
    @Published var errorMessage: String?

    private let manager = CLLocationManager()

    override init() {
        let savedPoints = JourneyStore.readPoints()
        let savedDistance = JourneyStore.totalDistanceMeters(savedPoints) / 1_000
        let savedLastDate = savedPoints.last?.timestamp

        super.init()

        authorizationStatus = manager.authorizationStatus
        points = savedPoints
        totalDistanceKm = savedDistance
        lastRecordedAt = savedLastDate

        manager.delegate = self
        manager.activityType = .otherNavigation
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 10
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
    }



    func requestLocationPermission() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        case .authorizedAlways:
            break
        case .denied, .restricted:
            errorMessage = "Location access is unavailable. Change Miles Away permissions in iPhone Settings."
        @unknown default:
            errorMessage = "The location permission status is unknown."
        }
    }

    func startTracking() {
        errorMessage = nil
        let status = manager.authorizationStatus
        guard status == .authorizedAlways else {
            requestLocationPermission()
            if status == .authorizedWhenInUse {
                errorMessage = "For background tracking, change Location Access to Always in iPhone Settings."
            } else if status == .notDetermined {
                errorMessage = "Allow location access, then tap Start tracking again. Choose Always for background recording."
            }
            return
        }

        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
        isTracking = true
    }

    func stopTracking() {
        manager.stopUpdatingLocation()
        isTracking = false
    }

    func refreshFromDisk() {
        points = JourneyStore.readPoints()
        totalDistanceKm = JourneyStore.totalDistanceMeters(points) / 1_000
        lastRecordedAt = points.last?.timestamp
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if manager.authorizationStatus == .authorizedAlways && isTracking {
            manager.allowsBackgroundLocationUpdates = true
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations {
            guard location.horizontalAccuracy >= 0,
                  location.horizontalAccuracy <= 50,
                  abs(location.timestamp.timeIntervalSinceNow) < 120 else {
                continue
            }

            let point = JourneyPoint(location: location)
            do {
                try JourneyStore.append(point)
                points.append(point)
                lastRecordedAt = point.timestamp
            } catch {
                errorMessage = "Couldn't save a GPS point: \(error.localizedDescription)"
            }
        }
        totalDistanceKm = JourneyStore.totalDistanceMeters(points) / 1_000
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        errorMessage = "Location error: \(error.localizedDescription)"
    }

    var permissionDescription: String {
        switch authorizationStatus {
        case .authorizedAlways: return "Always allowed"
        case .authorizedWhenInUse: return "While Using — background tracking unavailable"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not yet requested"
        @unknown default: return "Unknown"
        }
    }
}

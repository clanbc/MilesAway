import Foundation
import CoreLocation
import Combine

@MainActor
final class LocationTracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isRequestingLocation = false
    @Published private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var errorMessage: String?

    private let manager = CLLocationManager()
    private var locationCompletion: ((Result<CLLocation, Error>) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = kCLDistanceFilterNone
        authorizationStatus = manager.authorizationStatus
    }

    func requestOneTimeLocation(completion: @escaping (Result<CLLocation, Error>) -> Void) {
        errorMessage = nil
        guard !isRequestingLocation else { return }

        locationCompletion = completion
        isRequestingLocation = true

        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            finish(.failure(LocationRequestError.permissionDenied))
        @unknown default:
            finish(.failure(LocationRequestError.unknownAuthorization))
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        guard isRequestingLocation else { return }

        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            finish(.failure(LocationRequestError.permissionDenied))
        case .notDetermined:
            break
        @unknown default:
            finish(.failure(LocationRequestError.unknownAuthorization))
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let bestLocation = locations
            .filter({ $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 150 })
            .filter({ abs($0.timestamp.timeIntervalSinceNow) < 300 })
            .max(by: { $0.timestamp < $1.timestamp }) else {
            finish(.failure(LocationRequestError.unusableLocation))
            return
        }
        finish(.success(bestLocation))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(.failure(error))
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        isRequestingLocation = false
        let completion = locationCompletion
        locationCompletion = nil
        if case .failure(let error) = result {
            errorMessage = error.localizedDescription
        }
        completion?(result)
    }
}

enum LocationRequestError: LocalizedError {
    case permissionDenied
    case unknownAuthorization
    case unusableLocation

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Location permission is off. Allow While Using the App for Miles Away in iPhone Settings."
        case .unknownAuthorization:
            return "Miles Away couldn't determine your location permission."
        case .unusableLocation:
            return "A sufficiently accurate location wasn't available. Please try again outdoors."
        }
    }
}

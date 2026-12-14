import Foundation
import CoreLocation

struct TripCheckIn: Codable, Identifiable {
    var id: UUID = UUID()
    let latitude: Double
    let longitude: Double
    let timestamp: Date
    let accuracy: Double
    var placeName: String?
    // Optional so that trips saved before these existed still load.
    var country: String?
    var county: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    init(location: CLLocation, placeName: String? = nil,
         country: String? = nil, county: String? = nil) {
        latitude = location.coordinate.latitude
        longitude = location.coordinate.longitude
        timestamp = location.timestamp
        accuracy = location.horizontalAccuracy
        self.placeName = placeName
        self.country = country
        self.county = county
    }
}

struct DailyTripNote: Codable, Identifiable {
    var id: UUID = UUID()
    let date: Date
    var text: String
}

struct Trip: Codable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var startDate: Date
    var endDate: Date?
    var checkIns: [TripCheckIn] = []
    var dailyNotes: [DailyTripNote] = []

    var isActive: Bool { endDate == nil }

    var distanceKilometres: Double {
        guard checkIns.count > 1 else { return 0 }
        var metres: CLLocationDistance = 0
        for index in 1..<checkIns.count {
            let previous = CLLocation(latitude: checkIns[index - 1].latitude,
                                       longitude: checkIns[index - 1].longitude)
            let current = CLLocation(latitude: checkIns[index].latitude,
                                     longitude: checkIns[index].longitude)
            metres += current.distance(from: previous)
        }
        return metres / 1_000
    }

    var dayCount: Int {
        let finish = endDate ?? Date()
        let startDay = Calendar.current.startOfDay(for: startDate)
        let finishDay = Calendar.current.startOfDay(for: finish)
        return max(1, (Calendar.current.dateComponents([.day], from: startDay, to: finishDay).day ?? 0) + 1)
    }

    /// Older check-ins have no country field; it is the end of their place name.
    var countries: [String] {
        unique(orderedCheckIns.compactMap {
            $0.country ?? $0.placeName?.components(separatedBy: ", ").last
        })
    }

    var counties: [String] { unique(orderedCheckIns.compactMap(\.county)) }

    var places: [String] { unique(orderedCheckIns.compactMap(\.placeName)) }

    /// Removes repeats, keeping the order visited.
    private func unique(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }

    var orderedCheckIns: [TripCheckIn] {
        checkIns.sorted { $0.timestamp < $1.timestamp }
    }
}

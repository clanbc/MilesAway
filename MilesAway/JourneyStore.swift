import Foundation
import CoreLocation

struct JourneyPoint: Codable {
    let latitude: Double
    let longitude: Double
    let altitude: Double
    let horizontalAccuracy: Double
    let speed: Double
    let timestamp: Date

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(
            coordinate: coordinate,
            altitude: altitude,
            horizontalAccuracy: horizontalAccuracy,
            verticalAccuracy: -1,
            timestamp: timestamp
        )
    }

    init(location: CLLocation) {
        latitude = location.coordinate.latitude
        longitude = location.coordinate.longitude
        altitude = location.altitude
        horizontalAccuracy = location.horizontalAccuracy
        speed = location.speed
        timestamp = location.timestamp
    }
}

enum JourneyStore {
    static let fileName = "journey-points.jsonl"
    static let maximumSegmentGap: TimeInterval = 30 * 60

    static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }

    static func append(_ point: JourneyPoint) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var data = try encoder.encode(point)
        data.append(0x0A)

        let url = fileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            try data.write(to: url, options: .atomic)
            return
        }

        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    static func readPoints() -> [JourneyPoint] {
        guard let data = try? Data(contentsOf: fileURL),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return text.split(separator: "\n").compactMap { line in
            guard let lineData = String(line).data(using: .utf8) else { return nil }
            return try? decoder.decode(JourneyPoint.self, from: lineData)
        }.sorted { $0.timestamp < $1.timestamp }
    }

    static func totalDistanceMeters(_ points: [JourneyPoint]) -> CLLocationDistance {
        guard points.count > 1 else { return 0 }
        var total: CLLocationDistance = 0
        for index in 1..<points.count {
            let previous = points[index - 1]
            let current = points[index]
            let gap = current.timestamp.timeIntervalSince(previous.timestamp)
            guard gap >= 0, gap <= maximumSegmentGap else { continue }
            total += current.location.distance(from: previous.location)
        }
        return total
    }
}

import Foundation
import Combine

@MainActor
final class TripStore: ObservableObject {
    @Published private(set) var trips: [Trip] = []
    @Published var errorMessage: String?

    private let fileName = "miles-away-trips.json"

    init() {
        load()
    }

    var activeTrip: Trip? {
        trips.first(where: { $0.isActive })
    }

    var completedTrips: [Trip] {
        trips.filter { !$0.isActive }.sorted { ($0.endDate ?? $0.startDate) > ($1.endDate ?? $1.startDate) }
    }

    func startTrip(named rawName: String) {
        guard activeTrip == nil else { return }
        let cleanedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trip = Trip(name: cleanedName.isEmpty ? "My Trip" : cleanedName,
                        startDate: Date())
        trips.append(trip)
        save()
    }

    func finishActiveTrip() {
        guard let index = trips.firstIndex(where: \.isActive) else { return }
        trips[index].endDate = Date()
        save()
    }
    
    func deleteTrip(id: UUID) {
        guard let index = trips.firstIndex(where: {
            $0.id == id && !$0.isActive
        }) else { return }

        trips.remove(at: index)
        save()
    }

    func addCheckIn(_ checkIn: TripCheckIn) {
        guard let index = trips.firstIndex(where: \.isActive) else {
            errorMessage = "Start a trip before recording a location."
            return
        }

        let calendar = Calendar.current
        if trips[index].checkIns.contains(where: {
            calendar.isDate($0.timestamp, inSameDayAs: checkIn.timestamp)
        }) {
            errorMessage = "You've already recorded a location for today. You can still view your existing check-in."
            return
        }

        trips[index].checkIns.append(checkIn)
        trips[index].checkIns.sort { $0.timestamp < $1.timestamp }
        save()
    }

<<<<<<< Updated upstream
=======
    func updateDailyNotes(for tripID: UUID, notes: [DailyTripNote]) {
        guard let index = trips.firstIndex(where: { $0.id == tripID }) else {
            return
        }
        trips[index].dailyNotes = notes
        save()
    }

    /// Adds, replaces or (if empty) removes the note for one day of a trip.
    func setNote(_ text: String, for tripID: UUID, on date: Date) {
        guard let index = trips.firstIndex(where: { $0.id == tripID }) else {
            return
        }
        let calendar = Calendar.current
        var notes = trips[index].dailyNotes
        notes.removeAll { calendar.isDate($0.date, inSameDayAs: date) }

        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            notes.append(DailyTripNote(date: calendar.startOfDay(for: date), text: text))
        }

        updateDailyNotes(for: tripID, notes: notes.sorted { $0.date < $1.date })
    }

>>>>>>> Stashed changes
    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }

    private func load() {
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            trips = try decoder.decode([Trip].self, from: data)
        } catch {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                errorMessage = "Couldn't read saved trips: \(error.localizedDescription)"
            }
            trips = []
        }
    }

    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(trips)
            try data.write(to: fileURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't save your trips: \(error.localizedDescription)"
        }
    }
}

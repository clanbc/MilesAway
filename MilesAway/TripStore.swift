import Foundation
import Combine

@MainActor
final class TripStore: ObservableObject {
    @Published private(set) var trips: [Trip] = []
    @Published var errorMessage: String?

    private let fileName = "miles-away-trips.json"

    private var savingBlocked = false
    private let blockedMessage = "Couldn't open your saved trips, so changes won't be saved. Close Miles Away and open it again."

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

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }

    /// The most recent copy of a saved file that couldn't be understood, if any.
    var recoveredFileURL: URL? {
        let folder = fileURL.deletingLastPathComponent()
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("damaged-trips-") }
            .max { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }

        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            // The file may be fine, so leave it alone and don't save over it.
            savingBlocked = true
            errorMessage = blockedMessage
            return
        }

        do {
            trips = try Self.decode(data)
        } catch {
            // Keep a copy before anything can overwrite the original.
            let copy = fileURL.deletingLastPathComponent()
                .appendingPathComponent("damaged-trips-\(Int(Date().timeIntervalSince1970)).json")
            do {
                try FileManager.default.copyItem(at: fileURL, to: copy)
                errorMessage = "Couldn't read your saved trips. A copy of the file has been kept. Restore a backup to get your trips back."
            } catch {
                savingBlocked = true
                errorMessage = blockedMessage
            }
        }
    }

    private static func decode(_ data: Data) throws -> [Trip] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Trip].self, from: data)
    }

    private func encodedTrips() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(trips)
    }

    func backupData() throws -> Data {
        guard !savingBlocked else { throw BackupError.savedTripsUnreadable }
        return try encodedTrips()
    }

    /// Adds whatever is in the backup but missing here. Nothing current is replaced.
    func restore(from data: Data) throws {
        guard !savingBlocked else { throw BackupError.savedTripsUnreadable }
        let calendar = Calendar.current

        for var saved in try Self.decode(data) {
            if let index = trips.firstIndex(where: { $0.id == saved.id }) {
                for checkIn in saved.checkIns where !trips[index].checkIns.contains(where: {
                    calendar.isDate($0.timestamp, inSameDayAs: checkIn.timestamp)
                }) {
                    trips[index].checkIns.append(checkIn)
                }
                for note in saved.dailyNotes where !trips[index].dailyNotes.contains(where: {
                    calendar.isDate($0.date, inSameDayAs: note.date)
                }) {
                    trips[index].dailyNotes.append(note)
                }
                trips[index].checkIns.sort { $0.timestamp < $1.timestamp }
                trips[index].dailyNotes.sort { $0.date < $1.date }
            } else {
                // Only one trip can be active at a time.
                if saved.isActive && activeTrip != nil {
                    saved.endDate = saved.orderedCheckIns.last?.timestamp ?? saved.startDate
                }
                trips.append(saved)
            }
        }

        save()
        if errorMessage != nil { throw BackupError.couldNotSave }
    }

    private func save() {
        guard !savingBlocked else {
            errorMessage = blockedMessage
            return
        }
        do {
            let data = try encodedTrips()
            try data.write(to: fileURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't save your trips: \(error.localizedDescription)"
        }
    }
}

enum BackupError: LocalizedError {
    case savedTripsUnreadable
    case couldNotSave

    var errorDescription: String? {
        switch self {
        case .savedTripsUnreadable:
            return "Your saved trips can't be opened right now. Close Miles Away and try again."
        case .couldNotSave:
            return "The restored trips couldn't be saved to this iPhone."
        }
    }
}

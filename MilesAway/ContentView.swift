import SwiftUI
import MapKit
import CoreLocation
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var trips = TripStore()
    @StateObject private var locationTracker = LocationTracker()

    @State private var tripName = ""
    @State private var showingStartTrip = false
    @State private var showingFinishConfirmation = false
    @State private var selectedTrip: Trip?
    @State private var noticeMessage: String?
    @State private var tripToDelete: Trip?
    @State private var showingDeleteConfirmation = false
    @State private var noteDraft: NoteDraft?
    @State private var showingMenu = false

    var body: some View {
        NavigationStack {
            List {
                header
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                if let activeTrip = trips.activeTrip {
                    activeTripCard(activeTrip)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                } else {
                    startTripCard
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }

                if !trips.completedTrips.isEmpty {
                    Section {
                        ForEach(trips.completedTrips) { trip in
                            Button {
                                selectedTrip = trip
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "map.fill")
                                        .font(.title2)
                                        .foregroundStyle(.cyan)
                                        .frame(width: 42, height: 42)
                                        .background(
                                            .white.opacity(0.06),
                                            in: RoundedRectangle(cornerRadius: 12)
                                        )

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(trip.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)

                                        Text("\(trip.dayCount) days • \(trip.checkIns.count) check-ins")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Text(String(format: "%.0f km", trip.distanceKilometres))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)

                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    Color(red: 0.10, green: 0.12, blue: 0.15),
                                    in: RoundedRectangle(cornerRadius: 14)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    tripToDelete = trip
                                    showingDeleteConfirmation = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        }
                    } header: {
                        Text("TRIP HISTORY")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                    }
                    .listSectionSeparator(.hidden)
                }

                privacyNote
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                if let message = noticeMessage ?? trips.errorMessage ?? locationTracker.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.055, green: 0.075, blue: 0.10))
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selectedTrip) { trip in
                TripDetailView(trip: trip) { notes in
                    trips.updateDailyNotes(for: trip.id, notes: notes)
                }
                .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $showingMenu) {
                MenuView(trips: trips)
                    .preferredColorScheme(.dark)
            }
            .sheet(item: $noteDraft) { draft in
                CheckInNoteView(draft: draft) { text in
                    trips.setNote(text, for: draft.tripID, on: draft.date)
                }
                .preferredColorScheme(.dark)
            }
            .alert("Start a new trip", isPresented: $showingStartTrip) {
                TextField("Trip name", text: $tripName)
                Button("Cancel", role: .cancel) { }
                Button("Start trip") { startTrip() }
            } message: {
                Text("You'll receive a daily reminder at 17:00 local time.")
            }
            .confirmationDialog("Finish this trip?", isPresented: $showingFinishConfirmation) {
                Button("Finish trip", role: .destructive) {
                    trips.finishActiveTrip()
                    NotificationManager.cancelDailyReminder()
                    noticeMessage = "Trip finished. Your summary is saved in Trip History."
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This saves the trip and stops its daily reminder.")
            }
            .confirmationDialog(
                "Delete this trip?",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Trip", role: .destructive) {
                    if let trip = tripToDelete {
                        trips.deleteTrip(id: trip.id)
                        tripToDelete = nil
                    }
                }

                Button("Cancel", role: .cancel) {
                    tripToDelete = nil
                }
            } message: {
                Text("This will permanently delete the trip and all its check-in locations.")
            }
        }
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("milesAwayCheckInRequested"))) { _ in
            UserDefaults.standard.set(false, forKey: "milesAwayPendingCheckIn")
            recordCheckIn()
        }
        .onAppear {
            if UserDefaults.standard.bool(forKey: "milesAwayPendingCheckIn") {
                UserDefaults.standard.set(false, forKey: "milesAwayPendingCheckIn")
                DispatchQueue.main.async {
                    recordCheckIn()
                }
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    showingMenu = true
                } label: {
                    HStack(spacing: 6) {
                        Label("MILES AWAY", systemImage: "location.north.circle.fill")
                            .font(.headline.weight(.bold))
                            .tracking(1.2)
                        // Shows that the title can be tapped.
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Miles Away menu")
                Text("YOUR TRAVEL JOURNAL")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .tracking(1)
            }
            Spacer()
            Image(systemName: "lock.fill")
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    private func activeTripCard(_ trip: Trip) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("CURRENT TRIP").font(.caption.weight(.semibold))
                Spacer()
                Label("ACTIVE", systemImage: "circle.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.green)
            }

            Text(trip.name)
                .font(.title2.weight(.bold))

            HStack(spacing: 18) {
                metric(value: "\(trip.dayCount)", label: "DAYS")
                metric(value: "\(trip.checkIns.count)", label: "CHECK-INS")
                metric(value: String(format: "%.0f km", trip.distanceKilometres), label: "DISTANCE")
            }

            TripMapView(checkIns: trip.orderedCheckIns)
                .frame(height: 230)
                .clipShape(RoundedRectangle(cornerRadius: 16))

            if let last = trip.orderedCheckIns.last {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Last check-in: \(last.timestamp.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if let placeName = last.placeName {
                        Text(placeName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                }
            } else {
                Text("No locations recorded yet. Your first check-in will appear here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                recordCheckIn()
            } label: {
                Label(locationTracker.isRequestingLocation ? "Getting location…" : "Check in now",
                      systemImage: "location.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .buttonStyle(.borderedProminent)
            .disabled(locationTracker.isRequestingLocation)

            // Lets you add a note after skipping, or edit one you've saved.
            if let todaysCheckIn = trip.orderedCheckIns.last(where: {
                Calendar.current.isDateInToday($0.timestamp)
            }) {
                Button {
                    noteDraft = makeNoteDraft(for: trip, on: todaysCheckIn.timestamp,
                                              placeName: todaysCheckIn.placeName)
                } label: {
                    Label(trip.note(on: todaysCheckIn.timestamp).isEmpty ? "Add today's note" : "Edit today's note",
                          systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            ExportPDFButton(trip: trip)

            Button {
                showingFinishConfirmation = true
            } label: {
                Label("Finish trip", systemImage: "flag.checkered")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }

    private var startTripCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "map")
                .font(.largeTitle)
                .foregroundStyle(.cyan)
            Text("Ready for your next journey?")
                .font(.title2.weight(.bold))
            Text("Start a trip to begin collecting one location check-in each day. Miles Away will remind you at 17:00 local time.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                tripName = ""
                showingStartTrip = true
            } label: {
                Label("Start a trip", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }

    private func metric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.title3.weight(.bold)).contentTransition(.numericText())
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
    }

    private var privacyNote: some View {
        Label("Trip data is stored on this iPhone. Place-name lookup uses Apple's geocoding service.", systemImage: "lock.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
    }

    private static func fullPlaceName(from placemark: CLPlacemark) -> String? {
        let possibleParts = [
            placemark.subLocality,
            placemark.locality,
            placemark.subAdministrativeArea,
            placemark.administrativeArea,
            placemark.country
        ]

        var parts: [String] = []

        for part in possibleParts {
            guard let part else { continue }
            let cleanedPart = part.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !cleanedPart.isEmpty else { continue }
            let isDuplicate = parts.contains {
                $0.caseInsensitiveCompare(cleanedPart) == .orderedSame
            }

            if !isDuplicate {
                parts.append(cleanedPart)
            }
        }

        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private func startTrip() {
        trips.startTrip(named: tripName)
        noticeMessage = nil
        Task {
            do {
                try await NotificationManager.scheduleDailyReminder()
                noticeMessage = "Your daily 17:00 reminder is set."
            } catch {
                noticeMessage = error.localizedDescription
            }
        }
    }

    private func makeNoteDraft(for trip: Trip, on date: Date, placeName: String?) -> NoteDraft {
        NoteDraft(tripID: trip.id, date: date, placeName: placeName, text: trip.note(on: date))
    }

    private func recordCheckIn() {
        guard trips.activeTrip != nil else {
            noticeMessage = "Start a trip before recording a location."
            return
        }
        noticeMessage = nil
        // Close an open trip summary so the note sheet can appear.
        selectedTrip = nil
        showingMenu = false
        locationTracker.requestOneTimeLocation { result in
            switch result {
            case .success(let location):
                let geocoder = CLGeocoder()
                geocoder.reverseGeocodeLocation(location) { placemarks, error in
                    let placemark = placemarks?.first
                    let placeName = placemark.flatMap {
                        Self.fullPlaceName(from: $0)
                    }

                    DispatchQueue.main.async {
                        trips.addCheckIn(
                            TripCheckIn(location: location, placeName: placeName,
                                        country: placemark?.country,
                                        county: placemark?.subAdministrativeArea)
                        )

                        if trips.errorMessage == nil {
                            if let placeName {
                                noticeMessage = "Location saved: \(placeName)"
                            } else {
                                noticeMessage = "Location saved. A place name couldn't be found."
                            }

                            if let trip = trips.activeTrip {
                                noteDraft = makeNoteDraft(for: trip, on: location.timestamp,
                                                          placeName: placeName)
                            }
                        }
                    }
                }
            case .failure(let error):
                noticeMessage = error.localizedDescription
            }
        }
    }
}

private extension Trip {
    func note(on date: Date) -> String {
        dailyNotes.first { Calendar.current.isDate($0.date, inSameDayAs: date) }?.text ?? ""
    }
}

private struct MenuView: View {
    @ObservedObject var trips: TripStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                BackupCard(trips: trips)
                    .padding()
            }
            .background(Color(red: 0.055, green: 0.075, blue: 0.10))
            .navigationTitle("Menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct BackupCard: View {
    @ObservedObject var trips: TripStore
    @AppStorage("milesAwayLastBackup") private var lastBackup = 0.0
    @State private var document: BackupDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Backup").font(.headline)

            Text(lastBackup == 0
                 ? "Not backed up yet. Save a copy to iCloud Drive so you can get your trips back if you lose your iPhone."
                 : "Last backup: \(Date(timeIntervalSince1970: lastBackup).formatted(date: .abbreviated, time: .shortened))")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("Back up trips") {
                    do {
                        document = BackupDocument(data: try trips.backupData())
                        isExporting = true
                    } catch {
                        message = error.localizedDescription
                    }
                }
                .fileExporter(isPresented: $isExporting, document: document,
                              contentType: .json, defaultFilename: defaultName) { result in
                    switch result {
                    case .success:
                        lastBackup = Date().timeIntervalSince1970
                        message = "Backup saved."
                    case .failure(let error):
                        message = "Backup failed: \(error.localizedDescription)"
                    }
                }

                Button("Restore") { isImporting = true }
                    .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                        restore(result)
                    }
            }
            .buttonStyle(.bordered)

            if let url = trips.recoveredFileURL {
                ShareLink("Share unreadable trip file", item: url)
                    .buttonStyle(.borderless)
                    .font(.caption)
            }

            if let message {
                Text(message).font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }

    private var defaultName: String {
        "Miles Away backup \(Date().formatted(.iso8601.year().month().day()))"
    }

    @MainActor
    private func restore(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            // Needed to read files chosen from outside the app.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            try trips.restore(from: Data(contentsOf: url))
            message = "Backup restored."

            if trips.activeTrip != nil {
                Task {
                    do {
                        try await NotificationManager.scheduleDailyReminder()
                    } catch {
                        message = "Backup restored. \(error.localizedDescription)"
                    }
                }
            }
        } catch is DecodingError {
            message = "That file isn't a Miles Away backup."
        } catch {
            message = "Restore failed: \(error.localizedDescription)"
        }
    }
}

private struct NoteDraft: Identifiable {
    let id = UUID()
    let tripID: UUID
    let date: Date
    let placeName: String?
    let text: String
}

private struct CheckInNoteView: View {
    let draft: NoteDraft
    let onSave: (String) -> Void
    @State private var text: String
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(draft: NoteDraft, onSave: @escaping (String) -> Void) {
        self.draft = draft
        self.onSave = onSave
        _text = State(initialValue: draft.text)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(draft.date.formatted(date: .complete, time: .omitted))
                    .font(.headline)

                if let placeName = draft.placeName {
                    Label(placeName, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("What did you get up to today?")
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                    }

                    TextEditor(text: $text)
                        .scrollContentBackground(.hidden)
                        .focused($isFocused)
                }
                .padding(8)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding()
            .background(Color(red: 0.055, green: 0.075, blue: 0.10))
            .navigationTitle("Today's note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(draft.text.isEmpty ? "Skip" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(text)
                        dismiss()
                    }
                }
            }
            .onAppear { isFocused = true }
        }
        .presentationDetents([.medium, .large])
        // Stops an accidental swipe from throwing away what you've typed.
        .interactiveDismissDisabled(text != draft.text)
    }
}

private struct TripDetailView: View {
    let trip: Trip
    let onNotesChanged: ([DailyTripNote]) -> Void
    @State private var dailyNotes: [DailyTripNote] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TripMapView(checkIns: trip.orderedCheckIns)
                        .frame(height: 340)
                        .clipShape(RoundedRectangle(cornerRadius: 18))

                    HStack {
                        detailMetric("\(trip.dayCount)", "DAYS")
                        Spacer()
                        detailMetric("\(trip.checkIns.count)", "LOCATIONS")
                        Spacer()
                        detailMetric(String(format: "%.1f km", trip.distanceKilometres), "DISTANCE")
                    }
                    .padding(16)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

                    ExportPDFButton(trip: tripWithLatestNotes)

                    Text("DAILY NOTES")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ForEach(tripDays, id: \.self) { date in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(date.formatted(date: .complete, time: .omitted))
                                .font(.subheadline.weight(.semibold))

                            ZStack(alignment: .topLeading) {
                                if noteBinding(for: date).wrappedValue.isEmpty {
                                    Text("What did you get up to today?")
                                        .font(.subheadline)
                                        .foregroundStyle(.tertiary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 8)
                                }

                                TextEditor(text: noteBinding(for: date))
                                    .font(.subheadline)
                                    .scrollContentBackground(.hidden)
                                    .frame(minHeight: 90)
                            }
                            .padding(8)
                            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .padding(.bottom, 6)
                    }

                    Text("LOCATIONS")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ForEach(trip.orderedCheckIns) { checkIn in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(checkIn.timestamp.formatted(date: .complete, time: .shortened))
                                .font(.subheadline.weight(.semibold))
                            if let placeName = checkIn.placeName {
                                Text(placeName)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(String(format: "%.5f, %.5f", checkIn.latitude, checkIn.longitude))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
                .padding()
            }
            .background(Color(red: 0.055, green: 0.075, blue: 0.10))
            .onAppear {
                dailyNotes = trip.dailyNotes ?? []
            }
            .navigationTitle(trip.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // `trip` was copied when this screen opened, so add any notes typed since.
    private var tripWithLatestNotes: Trip {
        var copy = trip
        copy.dailyNotes = dailyNotes
        return copy
    }

    private var tripDays: [Date] {
        let calendar = Calendar.current
        let firstDay = calendar.startOfDay(for: trip.startDate)
        let lastDay = calendar.startOfDay(for: trip.endDate ?? Date())
        let dayDifference = calendar.dateComponents([.day], from: firstDay, to: lastDay).day ?? 0

        return (0...max(0, dayDifference)).compactMap {
            calendar.date(byAdding: .day, value: $0, to: firstDay)
        }
    }

    private func noteBinding(for date: Date) -> Binding<String> {
        Binding(
            get: {
                dailyNotes.first {
                    Calendar.current.isDate($0.date, inSameDayAs: date)
                }?.text ?? ""
            },
            set: { newText in
                if let index = dailyNotes.firstIndex(where: {
                    Calendar.current.isDate($0.date, inSameDayAs: date)
                }) {
                    if newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        dailyNotes.remove(at: index)
                    } else {
                        dailyNotes[index].text = newText
                    }
                } else if !newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    dailyNotes.append(
                        DailyTripNote(
                            date: Calendar.current.startOfDay(for: date),
                            text: newText
                        )
                    )
                }

                dailyNotes.sort { $0.date < $1.date }
                onNotesChanged(dailyNotes)
            }
        )
    }

    private func detailMetric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.title3.weight(.bold))
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
    }
}

private struct TripMapView: View {
    let checkIns: [TripCheckIn]

    var body: some View {
        if checkIns.isEmpty {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.04))
                VStack(spacing: 8) {
                    Image(systemName: "map").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Your trip map will appear here")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        } else {
            Map {
                if checkIns.count > 1 {
                    MapPolyline(coordinates: checkIns.map(\.coordinate))
                        .stroke(.cyan, lineWidth: 4)
                }
                ForEach(Array(checkIns.enumerated()), id: \.offset) { item in
                    Marker("Day \(item.offset + 1)", coordinate: item.element.coordinate)
                        .tint(item.offset == 0 ? .green : .cyan)
                }
            }
            .mapStyle(.standard(elevation: .flat))
        }
    }
}

#Preview {
    ContentView()
}

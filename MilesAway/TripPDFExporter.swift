import SwiftUI
import UIKit
import MapKit
import QuickLook

/// Button that builds the PDF and opens a preview with the system share button.
struct ExportPDFButton: View {
    let trip: Trip
    @State private var isExporting = false
    @State private var pdfURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 6) {
            Button {
                isExporting = true
                errorMessage = nil
                Task {
                    do {
                        pdfURL = try await TripPDFExporter.export(trip)
                    } catch {
                        errorMessage = "Couldn't create the PDF: \(error.localizedDescription)"
                    }
                    isExporting = false
                }
            } label: {
                Label(isExporting ? "Creating PDF…" : "Export PDF", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isExporting)

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .quickLookPreview($pdfURL)
    }
}

@MainActor
enum TripPDFExporter {
    static func export(_ trip: Trip) async throws -> URL {
        let map = await routeMap(for: trip.orderedCheckIns, size: CGSize(width: 499, height: 300))

        let safeName = trip.name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>"))
            .joined(separator: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Miles Away - \(safeName.prefix(60)).pdf")

        let renderer = UIGraphicsPDFRenderer(bounds: Page.bounds)
        try renderer.writePDF(to: url) { context in
            var page = Page(context: context)
            drawCover(trip, map: map, on: &page)
            drawPlaces(trip, on: &page)
            drawJournal(trip, on: &page)
        }
        return url
    }

    // MARK: - Sections

    private static func drawCover(_ trip: Trip, map: UIImage?, on page: inout Page) {
        page.begin()

        Palette.navy.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: Page.bounds.width, height: 190))

        page.y = 40
        page.text("MILES AWAY", size: 12, weight: .bold, color: Palette.cyan)
        page.text(trip.name, size: 30, weight: .bold, color: .white)

        let start = trip.startDate.formatted(date: .long, time: .omitted)
        let end = trip.endDate?.formatted(date: .long, time: .omitted)
        let dates = end.map { "\(start) to \($0)" }
            ?? "\(start) onwards. Trip in progress, as of \(Date().formatted(date: .long, time: .omitted))"
        page.text(dates, size: 12, color: .white)

        // A very long trip name pushes the content below the usual banner.
        page.y = max(page.y + 20, 215)

        let stats: [(String, String)] = [
            ("\(trip.dayCount)", "Days"),
            ("\(trip.checkIns.count)", "Check-ins"),
            (String(format: "%.0f km", trip.distanceKilometres), "Distance"),
            ("\(trip.countries.count)", "Countries")
        ]
        let columnWidth = Page.contentWidth / CGFloat(stats.count)
        for (index, stat) in stats.enumerated() {
            let x = Page.margin + CGFloat(index) * columnWidth
            stat.0.draw(at: CGPoint(x: x, y: page.y),
                        withAttributes: Page.attributes(22, .bold, Palette.ink))
            stat.1.draw(at: CGPoint(x: x, y: page.y + 30),
                        withAttributes: Page.attributes(10, .regular, Palette.grey))
        }
        page.y += 62

        if let map {
            map.draw(in: CGRect(x: Page.margin, y: page.y, width: map.size.width, height: map.size.height))
            page.y += map.size.height + 8
        } else {
            let reason = trip.checkIns.isEmpty
                ? "No locations recorded yet."
                : "The map couldn't be loaded. Connect to the internet and export again."
            page.text(reason, size: 11, color: Palette.grey)
        }

        page.text("Distance is measured in straight lines between check-ins.", size: 9, color: Palette.grey)
    }

    private static func drawPlaces(_ trip: Trip, on page: inout Page) {
        guard !trip.checkIns.isEmpty else { return }
        page.begin()

        let sections: [(String, [String])] = [
            ("Countries", trip.countries),
            ("Counties", trip.counties),
            ("Places", trip.places)
        ]
        for (title, names) in sections where !names.isEmpty {
            page.heading("\(title) (\(names.count))")
            for name in names {
                page.text(name, size: 11)
            }
            page.y += 14
        }
    }

    private static func drawJournal(_ trip: Trip, on page: inout Page) {
        let calendar = Calendar.current
        let checkIns = trip.orderedCheckIns
        let allDates = checkIns.map(\.timestamp) + trip.dailyNotes.map(\.date)
        let days = Set(allDates.map { calendar.startOfDay(for: $0) }).sorted()
        guard !days.isEmpty else { return }

        page.begin()
        page.heading("Journal")
        let firstDay = calendar.startOfDay(for: trip.startDate)

        for day in days {
            // Keeps a day's title on the same page as the start of its entry.
            page.reserve(80)
            let number = (calendar.dateComponents([.day], from: firstDay, to: day).day ?? 0) + 1
            page.text("Day \(number): \(day.formatted(date: .complete, time: .omitted))",
                      size: 13, weight: .semibold)

            for checkIn in checkIns where calendar.isDate(checkIn.timestamp, inSameDayAs: day) {
                let place = checkIn.placeName
                    ?? String(format: "%.5f, %.5f", checkIn.latitude, checkIn.longitude)
                page.text("\(checkIn.timestamp.formatted(date: .omitted, time: .shortened))  \(place)",
                          size: 10, color: Palette.grey)
            }

            for note in trip.dailyNotes where calendar.isDate(note.date, inSameDayAs: day) {
                page.y += 4
                page.text(note.text, size: 11)
            }
            page.y += 18
        }
    }

    // MARK: - Map

    private static func routeMap(for checkIns: [TripCheckIn], size: CGSize) async -> UIImage? {
        guard !checkIns.isEmpty else { return nil }

        let latitudes = checkIns.map(\.latitude)
        var longitudes = checkIns.map(\.longitude)
        // If the shorter way round crosses the date line, measure from 0 to 360.
        if longitudes.max()! - longitudes.min()! > 180 {
            longitudes = longitudes.map { $0 < 0 ? $0 + 360 : $0 }
        }

        let minLat = latitudes.min()!, maxLat = latitudes.max()!
        let minLon = longitudes.min()!, maxLon = longitudes.max()!
        var centreLon = (minLon + maxLon) / 2
        if centreLon > 180 { centreLon -= 360 }

        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: centreLon),
            span: MKCoordinateSpan(latitudeDelta: min(max((maxLat - minLat) * 1.4, 0.05), 150),
                                   longitudeDelta: min(max((maxLon - minLon) * 1.4, 0.05), 350))
        )
        options.size = size
        options.traitCollection = UITraitCollection(userInterfaceStyle: .light)

        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }

        return UIGraphicsImageRenderer(size: size).image { _ in
            snapshot.image.draw(at: .zero)

            let points = checkIns.map { snapshot.point(for: $0.coordinate) }
            let route = UIBezierPath()
            for (index, point) in points.enumerated() {
                // Don't draw a line across the whole map at the date line.
                if index == 0 || abs(checkIns[index].longitude - checkIns[index - 1].longitude) > 180 {
                    route.move(to: point)
                } else {
                    route.addLine(to: point)
                }
            }
            Palette.blue.setStroke()
            route.lineWidth = 3
            route.lineJoinStyle = .round
            route.stroke()

            for (index, point) in points.enumerated() {
                (index == 0 ? UIColor.systemGreen : Palette.blue).setFill()
                UIBezierPath(ovalIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)).fill()
            }
        }
    }
}

private enum Palette {
    static let navy = UIColor(red: 0.055, green: 0.075, blue: 0.10, alpha: 1)
    static let cyan = UIColor(red: 0.20, green: 0.80, blue: 1.0, alpha: 1)
    static let blue = UIColor(red: 0.0, green: 0.45, blue: 0.95, alpha: 1)
    static let ink = UIColor(white: 0.10, alpha: 1)
    static let grey = UIColor(white: 0.42, alpha: 1)
}

/// Keeps track of the position on an A4 page and starts new pages as needed.
private struct Page {
    static let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
    static let margin: CGFloat = 48
    static let contentWidth = bounds.width - margin * 2
    static let bottom = bounds.height - margin

    let context: UIGraphicsPDFRendererContext
    var y: CGFloat = Page.margin
    private var number = 0

    init(context: UIGraphicsPDFRendererContext) {
        self.context = context
    }

    static func attributes(_ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor) -> [NSAttributedString.Key: Any] {
        [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color]
    }

    mutating func begin() {
        context.beginPage()
        number += 1
        y = Page.margin
        "\(number)".draw(at: CGPoint(x: Page.bounds.midX, y: Page.bounds.height - 30),
                         withAttributes: Page.attributes(9, .regular, Palette.grey))
    }

    mutating func reserve(_ height: CGFloat) {
        if y + height > Page.bottom { begin() }
    }

    mutating func heading(_ title: String) {
        reserve(70)
        text(title, size: 20, weight: .bold, color: Palette.blue)
        y += 8
    }

    /// Draws wrapped text, carrying long passages over to further pages.
    mutating func text(_ string: String, size: CGFloat, weight: UIFont.Weight = .regular,
                       color: UIColor = Palette.ink) {
        let storage = NSTextStorage(string: string, attributes: Page.attributes(size, weight, color))
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)

        var drawn = 0
        while drawn < layout.numberOfGlyphs {
            reserve(size * 1.5)
            let container = NSTextContainer(size: CGSize(width: Page.contentWidth, height: Page.bottom - y))
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)

            let range = layout.glyphRange(for: container)
            guard range.length > 0 else { break }
            layout.drawGlyphs(forGlyphRange: range, at: CGPoint(x: Page.margin, y: y))
            y += ceil(layout.usedRect(for: container).height) + 3
            drawn = NSMaxRange(range)
            if drawn < layout.numberOfGlyphs { begin() }
        }
    }
}

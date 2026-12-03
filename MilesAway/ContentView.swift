import SwiftUI
import MapKit

struct ContentView: View {
    @StateObject private var tracker = LocationTracker()

    private var routeCoordinates: [CLLocationCoordinate2D] {
        tracker.points.map(\.coordinate)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header

                    VStack(alignment: .leading, spacing: 6) {
                        Text("TOTAL DISTANCE")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(tracker.totalDistanceKm.formatted(.number.precision(.fractionLength(1))))
                                .font(.system(size: 48, weight: .bold, design: .rounded))
                                .contentTransition(.numericText())
                            Text("km").font(.title2).foregroundStyle(.secondary)
                        }
                        Text("\(tracker.points.count.formatted()) GPS points recorded")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))

                    mapCard
                    trackingCard
                    privacyNote

                    if let error = tracker.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding()
            }
            .background(Color(red: 0.055, green: 0.075, blue: 0.10))
            .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("MILES AWAY", systemImage: "location.north.circle.fill")
                    .font(.headline.weight(.bold))
                    .tracking(1.2)
                Text("YOUR SIX-MONTH JOURNEY")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .tracking(1)
            }
            Spacer()
            Circle()
                .fill(tracker.isTracking ? .green : .gray)
                .frame(width: 9, height: 9)
            Text(tracker.isTracking ? "TRACKING" : "STOPPED")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    private var mapCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("YOUR ROUTE").font(.caption.weight(.semibold))
                Spacer()
                Text("PRIVATE MAP").font(.caption2).foregroundStyle(.secondary)
            }
            if routeCoordinates.isEmpty {
                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.04))
                    VStack(spacing: 8) {
                        Image(systemName: "map").font(.largeTitle).foregroundStyle(.secondary)
                        Text("Your journey map will appear here")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 210)
            } else {
                Map {
                    if routeCoordinates.count > 1 {
                        MapPolyline(coordinates: routeCoordinates)
                            .stroke(.cyan, lineWidth: 4)
                    }
                    if let first = routeCoordinates.first {
                        Marker("Start", coordinate: first).tint(.green)
                    }
                    if let last = routeCoordinates.last {
                        Marker("Latest", coordinate: last).tint(.cyan)
                    }
                }
                .mapStyle(.standard(elevation: .flat))
                .frame(height: 230)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private var trackingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TRACKING CONTROL").font(.caption.weight(.semibold))
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tracker.isTracking ? "Location recording is on" : "Ready when you are")
                        .font(.subheadline.weight(.semibold))
                    Text(tracker.permissionDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: tracker.isTracking ? "location.fill" : "location")
                    .font(.title2)
                    .foregroundStyle(tracker.isTracking ? .green : .secondary)
            }

            Button {
                if tracker.isTracking {
                    tracker.stopTracking()
                } else {
                    tracker.startTracking()
                }
            } label: {
                Label(
                    tracker.isTracking ? "Stop tracking" : "Start tracking",
                    systemImage: tracker.isTracking ? "stop.fill" : "record.circle"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(tracker.isTracking ? .red : .blue)

            Button("Enable / review location permission") {
                tracker.requestLocationPermission()
            }
            .font(.footnote)
            .foregroundStyle(.secondary)

            if let last = tracker.lastRecordedAt {
                Text("Last GPS point: \(last.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("No GPS points recorded yet")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }

    private var privacyNote: some View {
        Label("Stored on this iPhone. No account, sharing or cloud upload in this starter.", systemImage: "lock.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
    }
}

#Preview {
    ContentView()
}

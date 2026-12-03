# Miles Away — iOS starter

This is a native SwiftUI starter for the private six-month travel tracker. It records location points locally as JSON Lines (`.jsonl`) and calculates distance from accepted GPS segments.

## Requirements
- A Mac with a recent version of Xcode
- iOS 17 or later
- An iPhone for real background-location testing

## Create the Xcode project
1. Open Xcode → **File → New → Project**.
2. Choose **iOS → App**.
3. Product Name: `MilesAway`; Interface: `SwiftUI`; Language: `Swift`.
4. Set the minimum deployment target to iOS 17.
5. Replace the generated `ContentView.swift` with the file in this folder.
6. Add `LocationTracker.swift` and `JourneyStore.swift` to the project (File → Add Files to "MilesAway").
7. Replace the generated app entry point with `MilesAwayApp.swift` (or edit the generated app file to match it).
8. In the target's **Signing & Capabilities**, select your Apple development team.
9. Add **Background Modes** and tick **Location updates**.
10. In the target's Info settings, add:
   - `Privacy - Location When In Use Usage Description` (`NSLocationWhenInUseUsageDescription`): "Miles Away uses your location to record your travel distance."
   - `Privacy - Location Always and When In Use Usage Description` (`NSLocationAlwaysAndWhenInUseUsageDescription`): "Miles Away records your journey while the app is in the background, when you enable tracking."
11. Build and run on your iPhone. The simulator is useful for UI testing but not for validating real GPS/background behaviour.

## First test
- Open the app and tap **Enable location**.
- Allow location access. For background tracking, set location permission to **Always** in iOS Settings → Privacy & Security → Location Services → Miles Away.
- Tap **Start tracking** and walk outdoors for 10–15 minutes with the phone locked.
- Reopen the app and check that the recorded distance and point count have increased.

## Important limitations of this starter
- Tracking is opt-in and only runs after you tap Start.
- The app requests high-accuracy standard location updates. This can use substantial battery; test your real-world settings before the six-month trip.
- iOS controls background execution. Background location mode and Always permission improve reliability but cannot guarantee uninterrupted recording in every circumstance (force-quit, device shutdown, permissions changes, low-power conditions, etc.).
- The starter stores raw accepted points locally only. It does not yet upload to Supabase or provide a web dashboard.
- Transport is not automatically classified. Add/edit transport labels in a later milestone. GPS alone cannot reliably distinguish train, bus, car, or motorbike.
- Flight distance may need a manual flight entry or airport-to-airport calculation if GPS is unavailable in flight.
- Distance is estimated from GPS segments. Gaps longer than 30 minutes are not bridged, to avoid inventing distance across missing data.

## Data location and privacy
The app writes `journey-points.jsonl` in its app Documents directory. Each line is one JSON location record. No network requests or analytics are included. Deleting the app may delete local data; export/backup functionality should be added before relying on this for the whole trip.

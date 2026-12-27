# Mileage Tracker

One on/off button. Saves a GPS fix about every 3 minutes while moving, then
fills in the roads between fixes with Apple Maps. Exports a day as CSV, or as a
PDF with a map. Apple frameworks only; needs iOS 17 and Xcode 16 or later.

## Install
1. Open `MileageTracker.xcodeproj` in Xcode.
2. Target > Signing & Capabilities: choose your team and change the bundle
   identifier from `com.example.MileageTracker` to something unique.
3. Select your iPhone and press Run.
4. Turn tracking on and allow location. In Settings, set Location to **Always**
   with **Precise Location** on.

## Good to know
- Don't swipe the app away in the app switcher while tracking; that can stop it.
- Road routes are fetched while the app is open, and need a connection.
- `method` in the CSV: `start` (tracking switched on), `road` (Apple Maps route),
  `straight` (no believable route), `pending` (route not fetched yet).
- The fix interval and movement threshold are at the top of `Tracker.swift`.

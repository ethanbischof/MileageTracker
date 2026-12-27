# Mileage Tracker

One on/off button. Saves a GPS fix about every 3 minutes while moving, then
fills in the roads between fixes with Apple Maps. Exports a day or month as
CSV, or as a PDF with a map. Apple frameworks only; needs iOS 27 and
Xcode 27 or later.

## Install
1. Open `MileageTracker.xcodeproj` in Xcode.
2. Target > Signing & Capabilities: choose your team.
3. Select your iPhone and press Run.
4. Turn tracking on and allow location. In Settings, set Location to **Always**
   with **Precise Location** on.

## Good to know
- Don't swipe the app away in the app switcher while tracking; that can stop it.
- Road routes need a connection. Without one, distances are estimates until the
  app is back online. Addresses are looked up while the app is open.
- While the app is open, the distance updates about every 15 seconds.
- `method` in the CSV: `start` (tracking switched on, or the route
  was trimmed to start here), `road` (Apple Maps route),
  `straight` (no believable route), `pending` (route not fetched yet).
- Costs use the current IRS business rate, or your own rate, which can
  also be set for a single trip. The IRS rate is
  set in `MileageRate.swift`.
- The fix interval and movement threshold are at the top of `Tracker.swift`.

## Help
If something goes wrong, tap **Share Diagnostic Log** at the bottom of Today. The log
has no locations or addresses.

Email [ethan@ethan-it.com](mailto:ethan@ethan-it.com?subject=Mileage%20Help).
See the [privacy policy](https://ethanbischof.github.io/MileageTracker/privacy.html).

## TestFlight
The **TestFlight** workflow uploads the app on the 3rd of every month, because
builds expire after 90 days, and sends it to external testers. To upload at any
other time, run it from the repository's Actions tab. It needs an
app record in App Store Connect for `com.ethanbischof.MileageTracker`, and these
Actions secrets:

| Secret | Value |
| --- | --- |
| `APPLE_TEAM_ID` | Team ID from the Apple Developer membership page |
| `ASC_KEY_ID` | Key ID of an App Store Connect team API key with the Admin role |
| `ASC_ISSUER_ID` | Issuer ID shown above the list of keys |
| `ASC_KEY_P8` | Full contents of the downloaded `.p8` file |

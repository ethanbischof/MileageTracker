# App Review notes

Paste this into App Store Connect under App Review Information > Notes, and
use the same text for TestFlight's Beta App Review.

> Mileage records business drives for a mileage log. It needs Always location
> access because people start tracking, put the phone away and drive all day,
> and because tracking can be started from the Home Screen widget.
>
> Location is requested only when the user first turns on Track Mileage. It is
> recorded only while tracking is on, and stops when it is paused or turned off.
> The large location indicator is shown when tracking was started from the widget;
> otherwise iOS shows its standard status bar arrow. The
> app still opens, shows history and exports without location access.
>
> Drives are stored on the device. Coordinates are sent only to Apple Maps, for
> routes, addresses and map images. There is no account or sign-in.
>
> To test: turn on Track Mileage, allow location, and simulate or take a drive
> of at least 5 minutes. A point is saved about every 3 minutes while moving.
> Then see Today, History and Export. A stop is listed after 3 minutes in
> one place.

Privacy policy URL: https://ethanbischof.github.io/MileageTracker/privacy.html

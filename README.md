# LeaveBy

Tell it where you need to be and when. It tells you when to leave, including every stop on the way.

- Add as many stops as you want, each with how long you will be there
- Works backwards from your arrival time using Apple Maps predicted traffic
- Runs entirely on your iPhone. No server, no account, no API key
- Built with SwiftUI and MapKit for iOS 26 and later

LeaveBy started as a self-hosted web app that used Google Maps. This is the native rewrite.

## Building

There is no Mac in this project's workflow. A GitHub Actions macOS runner builds the app and ships it to TestFlight. See `.github/workflows/ios-testflight.yml`.

Locally, with a Mac: `brew install xcodegen`, copy `ios/Config/Local.xcconfig.example` to `ios/Config/Local.xcconfig` and fill it in, then run `xcodegen generate` in `ios/`.

## License

AGPL-3.0. See `LICENSE`.

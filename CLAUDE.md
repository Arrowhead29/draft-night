# Draft Night

Snake draft anything with friends. The TV covers it like the real draft, and everyone picks from their own phone.

Native Swift (SwiftUI, with UIKit where it's needed), iOS 17 and later, no third-party packages. Made from Kyle's app-starter repo.

## Layout

- `DraftNight/App/`: the app's entry point, `AppInfo` and `AppSettings` (preference keys).
- `DraftNight/Kit/`: shared pieces that come with every app.
  - `Style.swift`: glass panels, button styles, settings icons.
  - `Keyboard.swift`: `.keyboardDismissButton()`. Put it in every NavigationStack with a text field, sheets included.
  - `Haptics.swift`: `Haptics.shared.play(.click)`.
  - `Duo.swift`: `DuoPanes` for two panes either side of the fold, and `.onDuoHinge`.
  - `TVDisplay.swift`: `TVDisplay.shared.show { … }` puts any view on a connected TV.
- `DraftNight/Views/`: screens. `HomeView` starts as a placeholder to replace.
- `Config/Info.plist`: only what the build settings can't hold.

The Xcode project picks up new files in `DraftNight/` by itself, so never edit the project file to add one.

An app that talks to other devices on the Wi-Fi needs `NSLocalNetworkUsageDescription` in `Config/Info.plist`, plus `NSBonjourServices` for anything it finds by Bonjour. An app that uses the camera, microphone or similar needs that permission's text too, or iOS closes it.

## Building and shipping

There's no Mac. Everything compiles on GitHub's `xcode-27` runners.

- **Every push to main** compiles the app unsigned (`.github/workflows/ios.yml`). Follow it with `gh run watch <id> --exit-status`, and read a failure with `gh run view <id> --log-failed`.
- **TestFlight** builds run from the **app-starter** repo, which holds the signing secrets. Attach it with push access too, then:

  ```
  gh workflow run ship.yml -R Arrowhead29/app-starter --ref main -f repo=draft-night
  ```

- The first Ship for a new app registers `app.draft-night.ios` and stops, because only Kyle can make the app's record in App Store Connect. The run's summary has the steps. After that, every run ships.
- The repo has to stay public: the `xcode-27` runners are free for public repos, and Ship can't read a private one.

## Working with Kyle

- Keep answers terse and direct.
- **Commit and ship without asking.** Kyle has given standing permission: push to main, wait for the compile to pass, then run Ship. Don't stop to ask first, and don't report build numbers.
- He tests on a real **iPhone Duo** and an iPad Pro. Say plainly what hasn't been tried on a device.
- Look up unfamiliar hardware and new iOS APIs rather than guessing.
- Secrets live only in app-starter's GitHub secrets, and Kyle sets them himself. Never ask for their values in chat.
- Never accept Apple's or anyone else's agreements or terms on his behalf.
- No running costs: no servers or paid services unless he says so.

## Design

- Clean and Apple-like. Premium, but not overdone.
- It has to work well on both Duo screens. The cover screen is about 466×678pt; the open inner screen is about 951×669pt with the fold down the middle. Nothing important sits on the fold.
- Held sideways, the Duo keeps the time and battery in a column down the right edge, so respect the right-hand safe area.

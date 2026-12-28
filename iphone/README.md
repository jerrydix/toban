# toban for iPhone and iPad

A SwiftUI app for iOS 18 and later. It talks to the same server as the Flutter
app and uses the same data.

- `toban/`: the pages
- `Kit/`: everything without a page: signing in, live changes, the rota
- `toban.xcodeproj`: open it in Xcode to run the app

## Install

Connect the iPhone by cable, then:

```bash
iphone/install.sh
```

With a free Apple account the app runs for 7 days, then install it again.

## Test

The tests start a PocketBase of their own, so download that once first:

```bash
pocketbase/fetch.sh
```

```bash
swift test --package-path iphone/Kit
```

To try the app with a server on this Mac, add the launch argument
`-server http://127.0.0.1:8090` to the scheme. Only debug builds look at it.

## Keep in step with the Flutter app

- **The rota** (`Rota.swift` and `lib/utils/chore_assigner.dart`) must give the
  same result in both, or flatmates see different plans. `RotaTests.swift`
  compares it with results of the Dart code, in `Fixtures/dart.json`.
- **Icons** are saved as code points of Flutter's Material icons. `Icon.swift`
  has the SF Symbol for each of them.
- **The template** for new apartments is in `Template.swift` and in
  `lib/views/wg_selection.dart`.

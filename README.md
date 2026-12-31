# modaal-e2e

End-to-end tests of iOS apps, written as JSON files. The command `e2e` installs your app on a simulator, touches it as a
person does, checks what it shows, and keeps the pictures and the log of each test.

```json
{
  "schema": "e2e/1.0",
  "title": "The free week, bought in the App Store's own sheet",
  "store": { "config": "../Shop.storekit", "dialogs": "on" },
  "steps": [
    { "do": "type", "on": { "id": "signin.name" }, "text": "Ann" },
    { "do": "tap", "on": { "id": "signin.continue" } },
    { "do": "tap", "on": { "id": "paywall.monthly" } },
    { "do": "store.confirm" },
    { "do": "expect", "on": { "id": "home.access" }, "value": "subscribed" },
    { "do": "screenshot", "name": "bought" }
  ]
}
```

- **Your project stays as it is**: no test target, no package, no code in the app. `e2e` builds a runner of its own with your
  Xcode, and the runner finds your app by its bundle id.
- **SwiftUI, UIKit and SpriteKit.** A test finds what VoiceOver finds, by its accessibility identifier or its label. A drawing
  without an element is touched at its place in the window.
- **Every way to hold the device.** A test turns it, opens and closes an iPhone Duo, and runs on both of its screens.
- **Purchases.** A test can have an App Store of its own, made from your `.storekit` file: free weeks, renewals, refunds, Ask to
  Buy, and an App Store that does not answer.
- **VoiceOver.** A test can compare what VoiceOver reads on a screen, element by element.
- **Crashes and hangs.** The run says that the app ended within a second. It says that the app hangs after about 35 s, and keeps
  where each of its threads was. The next test goes on.

## What you need

A Mac with Xcode 27 and a simulator with iOS 27. With Xcode 26.6 and iOS 26.5 the touches and the checks work; the steps
`store.…` and `voiceOver.…` do not. A test that folds an iPhone Duo needs Xcode 27.3 and iOS 27.3. With iOS 27.1 and 27.2 another
program folds it: [`hinge`](docs/duo.md#with-hinge) or [AXe](docs/duo.md#with-axe).

## Install

On a Mac with Apple silicon:

```sh
curl -fsSLO https://github.com/modaal-agent/modaal-e2e/releases/latest/download/e2e-macos-arm64.zip
unzip e2e-macos-arm64.zip e2e
```

Move `e2e` to a folder of your `PATH`. Take it with `curl`: the file is not notarized, and macOS refuses to start such a file after a
download in a browser.

Or build it from its source, with the command then in `.build/release/e2e`:

```sh
git clone https://github.com/modaal-agent/modaal-e2e.git
cd modaal-e2e
swift build -c release
```

The runner's source is inside the command. Your Xcode builds it at the first run, which takes about 10 s.

## Try it on the sample

```sh
xcrun simctl list devices available   # choose an iPhone with iOS 27
xcrun simctl boot <udid>
scripts/sample.sh <udid>
```

The script builds the app in `Sample/`, runs its tests, and then six that show what a failure looks like. It takes about seven
minutes.

## Test your app

1. **Give each element that a test touches or reads an accessibility identifier.** In SwiftUI that is
   `.accessibilityIdentifier("home.play")`. An identifier is not spoken and does not follow the language.
2. **Write a test**, `e2e/first-start.json`:

   ```json
   {
     "schema": "e2e/1.0",
     "title": "The first start shows the welcome screen",
     "steps": [
       { "do": "expect", "on": { "id": "welcome.title" } },
       { "do": "screenshot", "name": "welcome" },
       { "do": "tap", "on": { "id": "welcome.continue" } },
       { "do": "expect", "on": { "id": "home.play" } }
     ]
   }
   ```

3. **Check it.** `e2e check` lists the tests and says what is wrong in the files. `e2e check first-start` prints the steps as
   sentences.
4. **Build the app for the simulator, and run the tests:**

   ```sh
   xcodebuild build -project App.xcodeproj -scheme App -destination "id=<udid>" -derivedDataPath build
   e2e run --app build/Build/Products/Debug-iphonesimulator/App.app --udid <udid>
   ```

**`e2e run --app` removes the app and its data from the simulator before each test, and empties the simulator's keychain.** Use a
simulator that holds no data you need. `xcrun simctl create Tests "iPhone 17"` makes one.

The results are in `.build/e2e/<time>`: `result.json`, and a folder for each test with its pictures and the app's log. For a test
that failed there are also the screen at that moment and a list of its elements. The exit status is 0 when all tests passed.

[Writing tests](docs/format.md) goes on from here.

## On CI

GitHub's `xcode-27` runner has Xcode 27 and simulators with iOS 27. These steps go after the checkout. They take the newest version
of `e2e`; `download/0.1.2` in place of `latest/download` stays with one version.

```yaml
- name: e2e
  run: |
    curl -fsSL -o "$RUNNER_TEMP/e2e.zip" https://github.com/modaal-agent/modaal-e2e/releases/latest/download/e2e-macos-arm64.zip
    unzip -q "$RUNNER_TEMP/e2e.zip" e2e -d "$RUNNER_TEMP/bin"
    echo "$RUNNER_TEMP/bin" >> "$GITHUB_PATH"
- name: Simulator
  run: |
    udid=$(xcrun simctl create Tests "iPhone 17")
    xcrun simctl bootstatus "$udid" -b
    echo "udid=$udid" >> "$GITHUB_ENV"
- name: App
  run: xcodebuild build -project App.xcodeproj -scheme App -destination "id=$udid" -derivedDataPath build
- name: End-to-end tests
  run: e2e run --app build/Build/Products/Debug-iphonesimulator/App.app --udid "$udid" --out results
- uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
  if: failure()
  with: { name: results, path: results }
```

## The documents

| | |
| --- | --- |
| [docs/format.md](docs/format.md) | how to write tests |
| [docs/duo.md](docs/duo.md) | a run on an iPhone Duo: closed and open, with Xcode alone, with `hinge` and with AXe |
| [docs/reference.md](docs/reference.md) | every key and every step; `e2e reference` prints it |
| [Schema/e2e-1.1.schema.json](Schema/e2e-1.1.schema.json) | the JSON schema of the files, for an editor; `e2e schema` prints it |
| [docs/results.md](docs/results.md) | what a run and a check give to another program |
| [docs/line.md](docs/line.md) | what the command and its runner say to each other |
| [CHANGELOG.md](CHANGELOG.md) | what each version changes |
| [CONTRIBUTING.md](CONTRIBUTING.md) | how to build, test and change `e2e` |

## License

`e2e` and its runner are free software under the GNU General Public License, version 3 only: [LICENSE](LICENSE). The sample, the
JSON schema and the examples in the documents are under the MIT License, so you can copy them into your project.
[docs/license.md](docs/license.md) says which file has which license, and holds an additional permission for Apple's frameworks.

- Running `e2e` places no condition on your app, in a company or on CI. The runner is an app of its own beside yours.
- Your tests are yours.
- The license gives no right to the names Modaal and Modaal.dev.

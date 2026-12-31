# Tests on an iPhone Duo

[Writing tests](format.md#iphone-duo) shows the words of a test: `pose`, `fold` and `rotate`. This page is about the run: how far the
device is open, and what folds and turns it.

- [A run with the device open](#a-run-with-the-device-open)
- [What folds and turns the simulator](#what-folds-and-turns-the-simulator)
- [With `hinge`](#with-hinge)
- [With AXe](#with-axe)
- [With a program of your own](#with-a-program-of-your-own)
- [On CI](#on-ci)

## A run with the device open

`--pose` says how far the device is open when a test starts:

```sh
e2e run --app App.app --udid <udid>                  # closed: the app is on the cover screen
e2e run --app App.app --udid <udid> --pose open      # open: the app is on the inner screen
e2e run --app App.app --udid <udid> --pose halfOpen  # half open: the hinge is at 90°
```

It is for the tests that name no `pose` themselves. Each test starts in its pose, wherever the test before it left the device. The
first line of a run says the pose, and `result.json` has it. With `--attach` the device stays as it is, unless you name a pose.

A test with VoiceOver runs on the cover screen only. A run with `--pose open` skips it and says so, because on the inner screen
VoiceOver often does not come into the app (iOS 27.3).

`xcrun simctl create Duo "iPhone Duo"` makes a simulator.

## What folds and turns the simulator

Apple's XCTest does it, with a new Xcode and a new iOS. For an older one, `--control` names another program:

| Simulator | folds | turns |
| --- | --- | --- |
| iOS 27.3 and later, with Xcode 27.3 and later | XCTest | XCTest |
| iOS 27.3 and later, with an older Xcode | `--control` | XCTest |
| iOS 27.1 and 27.2 | `--control` | `--control` |

Without `--control` the other tests run there too. A test that folds or starts half open fails with "This simulator folds with Xcode
27.3 and iOS 27.3 or later, or with --control". When you have opened the device by hand, in Device Hub, run with `--pose open`: the run
compares the screen, and takes it as it is.

`e2e` calls the program only for what XCTest cannot do, and only when the device is not so yet. After each call the runner waits until
the app is on the other screen, or has turned. When that does not come, `e2e` calls the program once more. After that the step fails when
the app is still on the wrong screen, and has a warning when it has still not turned.

The two programs below use interfaces of the simulator that Apple does not document. A new Xcode or iOS can stop them until their next
version. `e2e` itself uses Apple's public interfaces only.

## With `hinge`

[`hinge`](https://github.com/artemnovichkov/hinge) folds and turns an iPhone Duo's simulator from the command line (MIT License).
[`Sample/control/hinge.sh`](../Sample/control/hinge.sh) hands the calls on to it; copy the script into your project.

```sh
brew install artemnovichkov/tap/hinge
e2e run --app App.app --udid <udid> --control hinge.sh
```

It cannot lay the device flat: `faceUp` and `faceDown`.

## With AXe

[AXe](https://github.com/cameroncooke/AXe) drives simulators from the command line: touches, keys, pictures, and an iPhone Duo's hinge
(GPL-3.0). [`Sample/control/axe.sh`](../Sample/control/axe.sh) hands the calls on to it.

```sh
brew install cameroncooke/axe/axe
e2e run --app App.app --udid <udid> --control axe.sh
```

AXe turns the device by a quarter to the left or to the right, seen from what the screen shows. So the script reads the screen, and turns
until it is as asked for. It cannot lay the device flat, and it cannot hold the closed one upside down.

## With a program of your own

`--control` takes any program: a script, or a tool that your team has. It is called so:

```
<program> <udid> fold <degrees>        0 is closed, 90 half open, 180 open
<program> <udid> rotate <orientation>  portrait, landscapeLeft, landscapeRight, portraitUpsideDown, faceUp or faceDown
```

- **Status 0** says that it is done. It need not wait for the app: the runner does.
- **Another status** makes the step, or the test, fail with the last line that the program printed.
- It has 30 s for a call.

[The script for `hinge`](../Sample/control/hinge.sh) is 20 lines long and a good start.

## On CI

GitHub's `xcode-27` runner has Xcode 27.3, and simulators up to iOS 27.2 (December 2026). So a job for the iPhone Duo names this Xcode, and
loads the simulator with iOS 27.3 first. The other steps are those of [the README](../README.md#on-ci):

```yaml
env:
  DEVELOPER_DIR: /Applications/Xcode_27.3.app/Contents/Developer
steps:
  - name: Simulator
    run: |
      xcodebuild -downloadPlatform iOS
      udid=$(xcrun simctl create Tests "iPhone Duo")
      xcrun simctl bootstatus "$udid" -b
      echo "udid=$udid" >> "$GITHUB_ENV"
  - name: End-to-end tests, closed and open
    run: |
      app=build/Build/Products/Debug-iphonesimulator/App.app
      e2e run --app "$app" --udid "$udid" --out results/closed
      e2e run --app "$app" --udid "$udid" --pose open --out results/open
```

With `hinge` nothing has to be loaded, and the tests run with iOS 27.2: name `Xcode_27.2.app`, install `hinge` in place of the line with
`-downloadPlatform`, and add `--control e2e/hinge.sh` to both runs.

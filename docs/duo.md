# Tests on an iPhone Duo

[Writing tests](format.md#iphone-duo) shows the words of a test: `pose`, `fold` and `rotate`. This page is about the run: how far the
device is open, and what folds and turns it.

- [A run with the device open](#a-run-with-the-device-open)
- [What folds and turns the simulator](#what-folds-and-turns-the-simulator)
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

Apple's XCTest does it, with a new Xcode and a new iOS:

| Simulator | folds | turns |
| --- | --- | --- |
| iOS 27.3 and later, with Xcode 27.3 and later | yes | yes |
| iOS 27.3 and later, with an older Xcode | no | yes |
| iOS 27.1 and 27.2 | no | no |

The other tests run on each of them. A test that folds or starts half open fails with "This simulator folds with Xcode 27.3 and iOS 27.3
or later". When you have opened the device by hand, in Device Hub, run with `--pose open`: the run compares the screen, and takes it as it
is.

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

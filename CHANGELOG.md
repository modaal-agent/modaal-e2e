# Changelog

## 0.2.0

- While VoiceOver is on, `tap` and `type` give the app a short touch. It was one of 1.1 s, which a SwiftUI view with `onTapGesture` does
  not take, and which could open the menu of a text field.
- On a new simulator or a busy Mac the first touches of a test with VoiceOver could count three times, because VoiceOver did not work
  yet. Now the command waits until it says something.
- With iOS 27.3 touches can have no effect for minutes while VoiceOver is on. The command then starts VoiceOver anew, and touches again.
- `tap` on a point and `store.confirm` work while VoiceOver is on. VoiceOver took their touch.
- `type` and `clear` touch a text field once more when it did not take the keyboard.
- On a very busy Mac a test could fail with "the app ended 114.0 s after its launch": XCTest had not heard of the app after 30 s, and
  launched it a second time. Now the runner waits up to 90 s for XCTest, and does not launch the app.
- A test whose app was stuck after its launch failed with "the app ended 64.0 s after its launch". Now it says "the app did not answer
  for 60 s".
- The folder of the tests can be a link. The command said that there were no tests in it.

## 0.1.2 (2026-12-30)

- A step that looks into the app while the app is in the background fails with "the app is in the background" once its time is over.
  It took about 100 s, whatever its `timeout`, because XCTest waits that long for an app that iOS has suspended.
- `rotate` and `launch.orientation` give a warning when an app that allows both ways did not turn with the device. An iPhone Duo's
  simulator with iOS 27.2 does not turn, and the next check of the test failed without saying why.
- `e2e run` prints a step's warnings. They were in `result.json` only.
- An app that allows only one orientation starts in it also when its `Info.plist` names them for the iPhone alone
  (`UISupportedInterfaceOrientations~iphone`).

## 0.1.1 (2026-12-29)

- On an iPhone Duo a step could wait 30 s for an element that was on the screen, and fail with "off the screen". The app's window
  grows for up to half a second after the app came to the front, and the step measured it once, at its start. Now it measures the
  window at each look.
- `home` goes to the Home Screen on an iPhone Duo too. There the app stayed in front, and the step failed after 35 s.

## 0.1.0 (2026-12-29)

The first version.

- `e2e check` reads the tests of a folder, prints them as sentences and says what is wrong in the files.
- `e2e run` runs them on a simulator, on an app that it installs anew for each test, or on the app as it runs (`--attach`).
- The format `e2e/1.0`: 36 steps for touches, checks, pictures, VoiceOver, the app and its App Store; shared steps, values, settings,
  and tests that come with a Swift package.
- `result.json`, and with `--json` an event for each step, for other programs.
- `--pictures jpeg` writes the pictures as JPEG files, which take about a fifth of the room.

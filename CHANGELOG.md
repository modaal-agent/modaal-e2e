# Changelog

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

# Changelog

## 0.1.0 (not released)

The first version.

- `e2e check` reads the tests of a folder, prints them as sentences and says what is wrong in the files.
- `e2e run` runs them on a simulator, on an app that it installs anew for each test, or on the app as it runs (`--attach`).
- The format `e2e/1.0`: 36 steps for touches, checks, pictures, VoiceOver, the app and its App Store; shared steps, values, settings,
  and tests that come with a Swift package.
- `result.json`, and with `--json` an event for each step, for other programs.
- `--pictures jpeg` writes the pictures as JPEG files, which take about a fifth of the room.

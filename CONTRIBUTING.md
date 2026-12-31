# Contributing

Issues are welcome: a test that `e2e` should be able to express, or a step that did not do what it says. For a failure, add
`result.json`, `runner.log` and the test's folder from the run, after a look for anything you do not want to publish.

A pull request needs your agreement to [CLA.md](CLA.md), in a comment. For a new step or a new key, open an issue first: the format is
read by other programs too.

## Build and test

With Xcode 27, from the repository's folder:

```sh
swift build
swift test                  # the package's tests, without a simulator
scripts/sample.sh <udid>    # the sample's tests, on a booted simulator with iOS 27
```

`scripts/sample.sh <udid> game link` runs two of the sample's tests, and `scripts/sample.sh <udid> --pose open` runs them all on an iPhone
Duo that is open. `scripts/simulator.sh iphone` boots a simulator of the newest iOS and prints its udid; it takes one that you have.

CI runs the same: the sample on an iPhone, on an iPad and on an iPhone Duo, closed and open, and the tests that turn the device on an
iPhone SE (`.github/workflows/ci.yml`). The scripts in `Sample/control` call programs that CI does not have. After a change to them run
the sample on an iPhone Duo with iOS 27.2: `scripts/sample.sh <udid> --pose open --control Sample/control/hinge.sh`. Of its tests only
`upside-down-and-flat` fails there, because neither program can lay the device flat.

## Where things are

| path | |
| --- | --- |
| `Sources/E2EFormat` | the test files: the table of verbs (`Verb.swift`), the keys (`Form.swift`), reading and checking, and the schema and the reference made from the tables |
| `Sources/E2ERun` | a run: the simulator, the runner's build, the line to it, the results |
| `Sources/E2ERun/Runner` | the runner: an Xcode project with one UI test, which performs the steps. `e2e` holds its files and writes them to its cache |
| `Sources/e2e` | the command: its arguments and what it prints |
| `Tests/E2ETests` | the package's tests. `Stage.swift` stands in for the simulator, Xcode and the runner |
| `Sample` | the sample app, its tests in `e2e`, and in `failing` six that show failures |
| `Schema`, `docs` | the JSON schema and the documents |

## Rules

- **A step or a key is written down once**, in `Verb.swift` or `Form.swift`. The check, the JSON schema and `docs/reference.md` come from
  there. `UPDATE_GOLDEN=1 swift test` writes the schema, the reference and the files in `Tests/E2ETests/Golden` anew; look at their
  changes before you commit them.
- **A new step** has a row in the table, its work in the runner or in `Session.swift`, rows in `Golden/steps.json`, and a place in the
  sample's tests. A new file of the runner also goes into `Package.swift`.
- **The runner uses Apple's public interfaces only.**
- **A time or a limit in the code says where it comes from**: what was measured, and on which iOS.
- **An example in a document is checked by a test**: a block marked `json` is a test file, a settings file, or steps. Mark another kind of
  block with another word.
- **A changed behaviour has a line in [CHANGELOG.md](CHANGELOG.md).**
- Each Swift file begins with the copyright line and its license; [docs/license.md](docs/license.md) says which.

## Versions

A version is a tag `MAJOR.MINOR.PATCH`. `e2e --version` prints it from `Sources/e2e/main.swift`. The format has a version of its own,
`e2e/1.1`. A new step, key or value raises its minor version, unless no release has the last one yet, and gets a row in `Form.since`: a file
that uses it has to name that version, so that an older command says that it has to be updated. The schema's file takes the new name.

To publish one, set it in `main.swift`, write its day into the changelog's heading, and push both to `main`. When CI has passed, push the
tag. `.github/workflows/release.yml` then makes the release, with the archive that `scripts/archive.sh` writes.

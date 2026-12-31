# What a run and a check give to another program

- [A run's folder](#a-runs-folder)
- [`result.json`](#resultjson)
- [`e2e run --json`](#e2e-run---json)
- [`e2e check --json`](#e2e-check---json)
- [The exit status](#the-exit-status)
- [Stopping a run](#stopping-a-run)

A later version can add keys to these objects. It gives the `schema` a new number when a key changes its meaning or goes.

## A run's folder

`--out` names it. Left out, it is `.build/e2e/<time>` in the current folder, with the time in UTC. A run takes a new folder, an empty
one, or that of an earlier run, and refuses one with other files, because it replaces the folders of its tests.

```
result.json              the results, written in one piece before the first test and after each
runner.log               what xcodebuild and the runner printed
first-start/             a folder for each test that ran
  app.log                what the app printed
  02-welcome.png         a picture: the step's number and its name. With `--pictures jpeg` 02-welcome.jpg
  failed.png             the screen when the test failed
  elements.json          its elements at that moment
  stack.txt              for an app that hung: where each of its threads was
```

## `result.json`

| key | |
| --- | --- |
| `schema` | `e2e-results/1.0` |
| `command` | the version of `e2e` |
| `app`, `version` | the app's bundle id and its version |
| `folder` | the folder of the tests |
| `simulator` | `udid`, `name`, `model` (`iPhone 17`), `system` (`iOS 27.2`), `device` (`iphone` or `ipad`). For an iPhone Duo also `pose`, `closed`, `halfOpen` or `open`: how far it is open when a test starts that does not say it |
| `began`, `seconds` | when the run began, as `2026-12-27T15:00:00Z`, and how long it took |
| `isStopped` | whether somebody stopped it |
| `tests` | the tests, in their order |

A test:

| key | |
| --- | --- |
| `id`, `title`, `file` | its name, its title, its file |
| `state` | `passed`; `failed`; `skipped`: it is for another kind of device, or of run; `invalid`: the check found an error in it; `stopped`: the run was stopped before its end |
| `seconds` | how long it took |
| `error` | why it is not `passed`, in words |
| `steps` | the steps that were performed |
| `log` | the path of `app.log` |
| `picture`, `elements`, `stack` | after a failure: the paths of `failed.png`, `elements.json` and `stack.txt` |

A step:

| key | |
| --- | --- |
| `number` | from 1 |
| `verb`, `says` | what `do` holds, and the step as a sentence |
| `group` | the title of the shared steps it belongs to |
| `file`, `pointer` | the file that holds it and where in it: `/steps/3` |
| `state` | `passed`, `failed`, or `ignored`: it failed and is `optional` |
| `seconds`, `error` | how long it took, and why it failed |
| `warnings` | what iOS found wrong in the app while the step ran, that the app did not turn with the device, and that an iPhone Duo's simulator had to be folded twice |
| `picture`, `screen` | of a `screenshot`: the picture's path, and the `screen` of the step |
| `issues` | of an `audit`: `says`, `more` and `on` for each finding |

Paths of pictures and logs count from the run's folder. A key without a value is left out.

A picture has the screen's own size. `--pictures jpeg` writes JPEG files, which take about a fifth of the room: 53 MB in place of 294 MB
for 45 pictures of a game on an iPad.

`elements.json` has two lists, `app` and `system`. Each element has a `kind`, its `id`, `label` and `value` when it has them, and its
`frame` in fractions of the window, when it has a place: left, top, right, bottom. The elements of `system` have no `frame` while the
device is held sideways, and on an open iPhone Duo that is held upright, because XCTest tells wrong places for them there. On an iPhone
Duo `system` also has elements of the screen that is off.

## `e2e run --json`

One JSON object on each line:

| `event` | other keys |
| --- | --- |
| `building` | none. The runner is being built: the first run with this Xcode and this version of `e2e` |
| `ready` | `udid`, `name`, `model`, `system`, `device` and `pose`, as in `result.json`, and `seconds`: the runner waits for steps |
| `began` | `test`, `title`, and `steps`: `says` and `group` of each step to come |
| `step` | `test`, and `step`: as in `result.json` |
| `ended` | `test`, and `result`: as in `result.json`, with an empty `steps` |
| `finished` | `passed`, `failed`, `seconds`, `isStopped` |
| `refused` | `error`: the run could not start |

## `e2e check --json`

One JSON object:

| key | |
| --- | --- |
| `schema` | `e2e-check/1.0` |
| `folder` | the folder of the tests |
| `findings` | what is wrong with the folder's settings |
| `tests` | the tests |

A test has `id`, `file`, `title`, `isFresh`, `hasStore`, `canRun` and `findings`; `about`, `target`, `device` and `pose` when the file has
them; and `steps`, with `do`, `says`, `file` and `pointer`, and `group` and `screen` when they have them. With `folds` it is for an iPhone
Duo only. With `isForCover` it has VoiceOver, so a run skips it on an iPhone Duo that is open.

A finding has a `severity`, the `file`, the `pointer` in it, and a `text`. With an `error` the test does not run. A `warning` is
probably a mistake. A `note` names a step that depends on the device or on a fixed time.

## The exit status

| | |
| --- | --- |
| 0 | all is well |
| 1 | a test failed, or has an error |
| 2 | nothing could start. The reason is on the standard error output, and with `--json` also the last line |
| 128 + n | signal n stopped the run: 130 after Ctrl-C |

## Stopping a run

On SIGINT, SIGTERM and SIGHUP the step that runs is ended, and `e2e` leaves the simulator as after any test: the app is ended, and
its App Store session, VoiceOver and the system's messages are closed. It writes `result.json` and exits within 10 s. A second
signal ends it at once.

Two runs cannot share a simulator: the second one is refused. On two simulators they run side by side.

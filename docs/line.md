# The line between the command and its runner

`e2e` on the Mac reads the tests, installs and launches the app, and watches its process. The runner, a UI test in the
simulator, touches the app and looks at it. This page is for a change to either of them. Both come from the same version of `e2e`, so
the line has no version of its own.

`e2e` listens on `127.0.0.1` at a port that the system chooses, and starts the runner with three environment variables:

| | |
| --- | --- |
| `E2E_PORT` | the port |
| `E2E_TOKEN` | a random text, new for each runner |
| `E2E_APP` | the app's bundle id |

A simulator's programs share the Mac's network, so the runner connects to that port. Each side writes JSON objects, one on each line,
in UTF-8.

1. The runner says who it is: `{"token": "…", "os": "27.2", "device": "iPhone 17"}`. A connection with another token is closed. On an
   iPhone Duo it also says which `screen` is lit, `cover` or `inner`, and the `angle` of the hinge when XCTest can move it.
2. `e2e` sends a step. The runner performs it and answers with one line. Then `e2e` sends the next step.
3. After `{"do": "quit"}` the runner answers and ends. It also ends when the connection closes.

## An answer

| key | |
| --- | --- |
| `ok` | whether the step did what it should |
| `error` | why not, in words |
| `warnings` | what XCTest noted about the app meanwhile, such as an audio session that is activated on the main thread |

## The steps

The steps of a test come as the file has them, with their values filled in and a `timeout`. These have more keys, or are not in the
test files:

| `do` | |
| --- | --- |
| `attach` | takes the running app as the one to touch, and makes its window as large as the screen of an iPad. The answer has its `pid`, which `e2e` compares with the process it launched |
| `rotate` | `to`: a way, as in a test. `isMoved`: another program has turned the device already. `isTent`: an iPhone Duo can stand as a tent, where the app takes the other one of the two sideways ways. For an app in front the answer has `isTurned`: whether it stands as the device is held. Held upside down or flat an app can stay as it was, so the answer does not have it then |
| `front` | brings the runner's own empty screen before the Home Screen. It comes before an iPhone Duo is folded for a test's start |
| `fold` | `angle`: what the hinge gets, in degrees. `isMoved`: another program has moved it already. `screen`: `cover` or `inner`, the one that has to be lit in the `timeout`. The answer then has `isLit`: whether it was |
| `screenshot` | `path`: where the runner writes the picture, as JPEG when it ends with `.jpg`, else as PNG |
| `elements` | the answer has `app` and `system`: the lists of `elements.json`. The app's is empty when it is in the background |
| `audit` | the answer has `issues` |
| `voiceOver` | the answer has `reads`: what VoiceOver said. `e2e` compares it with the step, and asks once more when they differ |
| `store.start` | opens the App Store session: `config`, the path of the `.storekit` file, and `dialogs` and `storefront` of the test |
| `store.transactions` | the answer has `transactions`, each with `product`, `isPurchased`, `isRefunded`, `isPending`, `renews`, `purchased` and `expires`, both in seconds since 1970. `store.expect` is compared by `e2e` |
| `clean` | closes what a test left open: VoiceOver, the App Store's sheet, its message after a purchase, and the store session. It is the first step of a new runner and comes after each test. An app that ran before the run gets none: only `voiceOver.off`, after a test that turned VoiceOver on |
| `ended` | comes after `e2e` has ended the app. The runner waits until XCTest has heard of it, for the `timeout` at most. Before, it would look for a window that has gone |
| `quit` | ends the runner |

`e2e` itself performs `launch`, `end`, `open`, `pause`, `store.expect` and the comparison of `voiceOver`, and it puts shared steps in
place of a `use`. Where XCTest cannot fold or turn an iPhone Duo, it calls the program of `--control` first, and sends the line with
`isMoved`: true. So the runner waits for the app in the same way, whoever moved the device. While the program is at work the runner waits
for its next line, and its run loop goes on: the system opens no app until the screen in front, here the runner's own, has answered a turn.

At a test's start `rotate` comes before `front` and `fold`. After a turn XCTest waits until the system's animations have ended, and one that a
fold has begun can stay: then the turn takes 60 s. A turn with `isMoved` waits for none and comes after the fold.

## Ending a step early

XCTest reports neither an app that ended nor one that hangs, so `e2e` watches the app's process and the time: during a step, after
it, and for half a second after the last one. When a step cannot come to its end, because the app has gone or because somebody
stopped the run, `e2e` sends `{"do": "stop"}` while the step is still performed. A waiting step looks for the next line ten times
a second and gives up when there is one. The runner then answers twice: for the step and for `stop`.

A step may take the time it waits and 5 s more. After that `e2e` samples the app for a second. An app whose main thread did not come
back to its run loop meanwhile hangs: `e2e` keeps the sample as `stack.txt` and ends the app, because XCTest waits up to a minute for a
busy one. For an app that waits for events the step goes on, for 70 s at the most: on a Mac with much to do everything takes longer. A
runner that has not answered 90 s after a `stop` is ended, and the next test starts a new one.

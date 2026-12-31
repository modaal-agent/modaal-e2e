# Writing tests

[The reference](reference.md) lists every key and every step. This page shows how they work together.

- [The folder](#the-folder)
- [A test](#a-test)
- [Finding an element](#finding-an-element)
- [Waiting](#waiting)
- [Shared steps and values](#shared-steps-and-values)
- [Tests that come with a package](#tests-that-come-with-a-package)
- [iPhone and iPad](#iphone-and-ipad)
- [How the device is held](#how-the-device-is-held)
- [iPhone Duo](#iphone-duo)
- [Pictures](#pictures)
- [Purchases](#purchases)
- [VoiceOver](#voiceover)
- [The system and other apps](#the-system-and-other-apps)
- [The app as it runs now](#the-app-as-it-runs-now)
- [In an editor](#in-an-editor)
- [What a test cannot do](#what-a-test-cannot-do)

## The folder

```
e2e/
  settings.json           what the tests of this folder share
  first-start.json        a test; its name is first-start
  monthly.json
  shared/
    sign-in.json          steps that several tests use
    sign-in.ipad.json     the same steps on an iPad, when they differ
```

`e2e check` and `e2e run` read the folder `e2e` of the folder they are called in. `--tests <folder>` names another one. Tests run
in the order of their names, and each stands alone: no test needs what another one left.

`e2e check` prints the tests with their titles, and every mistake in them and in the shared steps that they use, with its file and its
place in it. `e2e check first-start` also prints the steps of that test as sentences.

## A test

```json
{
  "schema": "e2e/1.0",
  "title": "The welcome screen comes once, in German too",
  "about": "In May the screen came at each start, because its flag was written to a folder that iOS empties",
  "launch": { "arguments": ["-ShowWelcome", "YES"], "language": "de", "region": "DE", "permissions": { "photos": "grant" } },
  "steps": [
    { "do": "expect", "on": { "id": "welcome.title" }, "text": "Willkommen" },
    { "do": "tap", "on": { "id": "welcome.continue" } },
    { "do": "launch", "arguments": [] },
    { "do": "expect", "on": { "id": "home.play" } }
  ]
}
```

- `title` says in one line what the test shows. `about` says what it protects. Whoever finds the test failing reads both.
- The steps run in their order. The first one that fails ends the test, and the run goes on with the next test.
- The test fails when the app ends by itself: in any step, also one that needs nothing of the app, and in the half second after the last
  one.
- Each test starts from the same place. The app is installed anew, without its data and its settings, and the simulator's keychain is
  emptied. It starts in English for the United States, light and upright, and has asked for no permission yet. `launch` changes any of
  that.
- The step `launch` ends the app and starts it again with its data. Keys that it leaves out are those of the test.
- `launch.permissions` answers the system's questions before the app asks them, so no message comes up. `all` is answered first:
  `{ "all": "revoke", "photos": "grant" }` allows the photos alone.

## Finding an element

A test finds what VoiceOver finds. In order of preference:

1. **`id`**: the accessibility identifier. It is not spoken and does not follow the language. An element that only has the same word as
   its label is not found by it.
2. **`label`**: the accessibility label, for an element that you cannot give an identifier.
3. **`at`**: a place, in fractions from the top left. `{ "at": [0.5, 0.8] }` is a point of the app's window, for a drawing
   without an element. It fits the kinds of devices it was measured on, and `e2e check first-start` names each one.
   `{ "id": "home.map", "at": [0.1, 0.5] }` is a point of an element.

A game made with SpriteKit has elements when its nodes say so. Set `isAccessibilityElement` and `accessibilityLabel` of each node
that a person can touch. `SKNode` has no identifier; a class gets one by adopting `UIAccessibilityIdentification`:

```swift
final class PlayButton: SKSpriteNode, UIAccessibilityIdentification {
  var accessibilityIdentifier: String? = "menu.play"
}
```

`Sample/App/Game.swift` is such a game, and `Sample/e2e/game.json` its test.

When a test cannot find an element, look into `elements.json` of its results. It lists each element of the screen at the failure,
with its identifier, label, value and frame.

`text` in `expect` compares what the element shows: its value, or its label when it has no value. `label` and `value` compare one
of the two.

## Waiting

**Each step waits for what it needs**, so a test holds few times. A step waits up to 30 s, and up to 90 s for the system, the App
Store's sheet, VoiceOver's words or another app. `timeout` changes that, such as for a download that takes longer.

- **A touch** waits until the element is there, stands still, and lies on the screen, and until the screen takes touches. So no
  step is needed between a touch and the next one, also when a screen slides in between.
- **`expect`** waits until the element is there and shows what is given, or until it is gone: `"gone": true`. Expect that a card is gone
  when it closes by itself, such as half a second after a purchase. The screen looks still until then, and a touch would land on the
  card. A list can keep a row that has left the screen, so after a scroll expect a row that has come.
- **`"stays": 3`** asks for more: it must then stay so for 3 s. Use it for something that should not happen, such as a card that
  should not come:

  ```json
  { "do": "expect", "on": { "id": "paywall.title" }, "gone": true, "stays": 3 }
  ```

  Use it also when the thing was already so before the step in front. Without it such a check passes before the app has reacted, and
  `e2e check` warns about it.
- **`pause`** waits a fixed time. It is for a screen that starts to move by itself, where nothing on it tells when.
- **`"optional": true`** lets the test go on when the step fails, unless the app has ended. It is for a message that does not always
  come. Name its `timeout`: a run without the message waits that long, and on a slow Mac a message can come later than after 3 s.

## Shared steps and values

`shared/sign-in.json`:

```json
{
  "schema": "e2e/1.0",
  "title": "Sign in as ${name}",
  "steps": [
    { "do": "type", "on": { "id": "signin.name" }, "text": "${name}" },
    { "do": "tap", "on": { "id": "signin.continue" } },
    { "do": "expect", "on": { "id": "home.greeting" }, "text": "Hello, ${name}" }
  ]
}
```

A test uses them with

```json
{ "do": "use", "steps": "sign-in", "with": { "name": "Ann" } }
```

`${name}` stands for a value. It comes from `with`, or from `values` in `settings.json`, and can stand in any text of a test and of
shared steps. Shared steps can use other shared steps.

`settings.json` is optional. `values` are for all tests of the folder, and `defaults` is what a test has when it does not say it
itself:

```json
{
  "schema": "e2e/1.0",
  "values": { "monthly": "com.example.shop.monthly" },
  "defaults": {
    "launch": { "arguments": ["-AnimationsOff", "YES"] },
    "store": { "config": "../Shop.storekit" }
  }
}
```

A path in a file counts from the folder of that file.

## Tests that come with a package

`include` in `settings.json` takes in the tests, the shared steps and the settings of other folders: a folder by its path, or one
of a Swift package that the app is built with.

```json
{
  "schema": "e2e/1.0",
  "include": ["../../common/e2e", { "package": "Paywall", "folder": "E2E" }],
  "values": { "monthly": "com.example.shop.monthly" }
}
```

What a folder has itself wins over what it includes, and a later folder in the list wins over an earlier one. So a package can hold
tests for all its apps, and each app gives the values and the shared steps that differ: how its menu opens, what a locked touch is.
A file of the same name replaces the package's test.

`e2e run --app` finds the package beside the app's build, in `SourcePackages/checkouts`. `e2e check` needs `--app`, `--packages
<folder of checkouts>`, or `--package Paywall=<folder>`, which also serves a package you are changing.

## iPhone and iPad

`e2e run` reads the kind of the simulator. `e2e check --device ipad` checks the tests as an iPad runs them.

- `"device": "ipad"` in a test: it is skipped on an iPhone, and `e2e check` always checks it as an iPad runs it.
- `shared/touch.ipad.json` takes the place of `shared/touch.json` on an iPad. The same goes for `.iphone.json`.

On an iPad the app's window is made as large as the screen at each launch, and when `--attach` takes an app that runs. iPadOS opens an
app as large as the last one was, so one test could change the size for all after it.

## How the device is held

A test starts with the device upright, or sideways for an app that allows nothing else. `launch.orientation` says another way, and the
step `rotate` turns the device:

| `to` | The device is held |
| --- | --- |
| `portrait` | upright |
| `landscapeLeft`, `landscape` | sideways, its top to the left |
| `landscapeRight` | sideways, its top to the right |
| `portraitUpsideDown` | upside down |
| `faceUp`, `faceDown` | flat on its back, flat on its screen. For `rotate` only |

```json
{ "do": "rotate", "to": "landscapeRight" },
{ "do": "tap", "on": { "id": "game.board", "at": [0.9, 0.5] } },
{ "do": "screenshot", "name": "Sideways" }
```

- **`rotate` waits until the app has turned too.** When the app did not turn, the step passes with a warning in the results, because one
  screen of an app can allow less than the others. The warning for `launch.orientation` is at the first step.
- **Three ways have no such warning**, because an app can stay as it was. No app turns when the device is laid flat, and on an iPhone
  without a Home button none stands upside down.
- **A picture is upright** however the device is held, and `at` counts from the top left of the app as it stands.
- An iPhone Duo's simulator turns with iOS 27.3 and later. For an older one, see [Tests on an iPhone Duo](duo.md).

## iPhone Duo

`launch.pose` says how far the device is open when the app starts, and the step `fold` opens and closes it:

| `pose`, `to` | The hinge | The app is on |
| --- | --- | --- |
| `closed` | 0° | the cover screen: 466 × 678 points |
| `halfOpen` | 90° | the inner screen: 951 × 669 points |
| `open` | 180° | the inner screen |

```json
{
  "schema": "e2e/1.1",
  "title": "A round goes on when the device opens",
  "launch": { "pose": "closed" },
  "steps": [
    { "do": "tap", "on": { "id": "menu.play" } },
    { "do": "tap", "on": { "id": "game.ball" } },
    { "do": "expect", "on": { "id": "game.score" }, "value": "1" },
    { "do": "fold", "to": "open" },
    { "do": "expect", "on": { "id": "game.score" }, "value": "1", "stays": 1 },
    { "do": "screenshot", "name": "Open" }
  ]
}
```

- **A test without a `pose` starts as the run says**: closed, or open with `e2e run --pose open`. So one set of tests shows the app on
  both screens.
- **`fold` waits until the app is on the other screen.** `"angle": 120` in place of `to` gives the hinge any other angle. Which screen is
  lit then depends on the angle before, so the step does not compare it: say with `expect` what the app should show.
- **A test with a `pose` or a `fold` is skipped on every other device.** With `"optional": true` on its `fold` it runs there without
  that step.
- **The inner screen is wider than high when the device is held upright**, and higher than wide when it is held sideways. Shared steps
  that differ for it have a file of their own: `shared/turned.open.json` takes the place of `shared/turned.json` in a test that starts
  open or half open. `e2e check --pose open` checks the tests as such a run reads them.
- **VoiceOver works on the cover screen only**, so a test with VoiceOver has no `pose` or `fold` that opens the device.

A device that stands like a tent shows the app on its cover screen. In a test with `"pose": "open"`, and with 30°, because the first touch
after a fold to 40° or 50° can wait a minute (iOS 27.3):

```json
{ "do": "fold", "angle": 30 },
{ "do": "rotate", "to": "landscapeRight" },
{ "do": "screenshot", "name": "A tent" }
```

Before you close a tent, open it: `"to": "open"`, then `"to": "closed"`. After a fold from 30° to closed the next touch or turn can wait a
minute too.

The hinge needs Xcode 27.3 and a simulator with iOS 27.3, or a program that you name. [Tests on an iPhone Duo](duo.md) shows both.

## Pictures

```json
{ "do": "screenshot", "name": "The menu", "on": { "id": "menu.play" }, "screen": "menu" }
```

With `on`, the picture is taken once that element stands still. `screen` is a name of your own for the screen; the results hand it
on, for a program that compares pictures with a design.

A failed test has a picture of its last moment without a step for it: `failed.png`.

## Purchases

A test with a `store` has an App Store of its own, through Apple's StoreKit testing. `"store": {}` is enough when `settings.json`
names the `.storekit` file. Nothing is charged, and no Apple Account is needed. The app talks to it as to the real one.

```json
{
  "schema": "e2e/1.0",
  "title": "The free week, and the subscription after it",
  "store": { "config": "../Shop.storekit" },
  "steps": [
    { "do": "store.renewEvery", "seconds": 30 },
    { "do": "tap", "on": { "id": "paywall.monthly" } },
    { "do": "expect", "on": { "id": "home.access" }, "value": "subscribed" },
    { "do": "store.expect", "owned": ["com.example.shop.monthly"], "renews": true },
    { "do": "store.stopRenewal", "product": "com.example.shop.monthly" },
    { "do": "store.expect", "owned": [], "timeout": 60 },
    { "do": "expect", "on": { "id": "home.access" }, "value": "none" }
  ]
}
```

- **The App Store's sheet.** A purchase goes through without it. `"dialogs": "on"` in `store`, or the step `store.dialogs`, shows it;
  `store.confirm` buys in it and `store.cancel` closes it. On an iPhone held sideways the sheet is higher than the screen, and
  its button cannot be touched: use an iPad for that test, or leave the sheet out.
- **Outside the app.** `store.buy` and `store.refund` happen as on another device, or at Apple.
- **Ask to Buy.** After `store.askToBuy` a purchase waits for a parent: `store.approve`. `store.decline` works too, but on the
  simulators of iOS 27.0 to 27.3 the app gets the product nevertheless.
- **The end of a subscription.** `store.renewEvery` shortens a period, and after `store.stopRenewal` the subscription ends by
  itself at the end of it: the app hears of it at once. `store.expire` ends it now, and takes 16 s. StoreKit answers an app from a
  copy of its purchases that is up to 15 s old, also after a new start, and that end does not renew the copy.
- **An App Store that does not answer.** `store.fail` makes loading the products or a purchase fail, and `"to": "off"` ends it.
- **What was really bought.** `store.expect` asks the App Store, and `expect` asks the app. A test of a purchase holds both.

StoreKit testing needs a simulator with iOS 27. On iOS 26.5 no products load, and the run says so.

## VoiceOver

`voiceOver` goes through the screen as swipes to the right do, and compares what is said for each element:

```json
{
  "do": "voiceOver",
  "reads": ["Welcome Heading", "Name Text field Double tap to edit.", "Continue dimmed Button"]
}
```

Write the list from the failure of a first run: `"reads": []` fails with everything that VoiceOver said. VoiceOver speaks the app's
language, so a list is the same on every Mac. With `--attach` it speaks the simulator's.

`"launch": { "voiceOver": true }` starts the app with VoiceOver on, and the steps `voiceOver.on` and `voiceOver.off` change it in a
test. While it is on, `tap` and `type` go on working: the app gets an ordinary touch, at the place of the element. What it does for
VoiceOver alone, as in `accessibilityActivate()`, is not called. Each touch takes about 6 s then, because XCTest waits for the app.

`voiceOver.expect` waits for what is said when a screen comes up:

```json
{ "do": "voiceOver.expect", "says": "Premium Heading" }
```

When VoiceOver comes into the app, as after a launch, it says the app's name, at times in one utterance with the element it goes to:
"Sample Premium Heading". `says` takes the words with the name before them too.

On an iPad an app can have a window. The window's own controls are left out, so a list is the same on an iPhone and an iPad. The
system's announcements, such as "Keyboard visible", can come between the elements, so a list that differs is read a second time.

`audit` runs Apple's accessibility audit on the screen. Its findings are in the results and fail nothing. XCTest gives an audit up when
the app does not answer for 15 s, as on a busy Mac; the command then asks for it again, for up to 90 s.

## The system and other apps

`in` names where an element is: `"system"` for the system's messages and sheets, or another app's bundle id.

```json
{ "do": "tap", "on": { "label": "Allow", "in": "system" } },
{ "do": "tap", "on": { "id": "settings.privacy" } },
{ "do": "expect", "front": "com.apple.mobilesafari" },
{ "do": "expect", "on": { "label": "Privacy Policy", "in": "com.apple.mobilesafari" } },
{ "do": "return" }
```

`home` goes to the Home Screen and `return` comes back to the app. iOS stops an app in the background, so a step that looks into the
app waits until it is in front again, and fails with “the app is in the background” when it does not come.

`open` opens a link as another app would, for a link that your app handles. After the step `end` the link starts the app, and what the
app prints from there on is not in `app.log`.

The first time that a link of a scheme opens an app, the system asks “Open in “App”?”. A simulator keeps the answer, also when the
app is installed anew, so the question comes on a new simulator only:

```json
{ "do": "open", "url": "example://round/3" },
{ "do": "tap", "on": { "label": "Open", "in": "system" }, "optional": true, "timeout": 30 }
```

## The app as it runs now

`e2e run --attach <bundle id>` runs tests on an app that runs already: it is neither installed nor launched, and it keeps running
afterwards. It is for writing a test, and for a state that is hard to reach. A test with `"start": "running"` is for such a run
only: `e2e run --app` skips it. A test with a `store` is skipped with `--attach`, because its App Store begins before the app's start.

## In an editor

`e2e schema > e2e.schema.json` writes the JSON schema, and an editor then offers the keys and marks mistakes. For Visual Studio
Code, in `.vscode/settings.json`:

```jsonc
{ "json.schemas": [{ "fileMatch": ["/e2e/**/*.json"], "url": "./e2e.schema.json" }] }
```

`e2e check` finds more than the schema does: a value that is missing, shared steps that are not there, a product that the
`.storekit` file does not have.

## What a test cannot do

- **Touch with two fingers.** No step pinches, turns or swipes with two fingers.
- **Decide.** A test has no conditions and no loops. Write one test for each case; `optional` is for a message that may come.
- **Record sound**, or use a camera. Give the app a launch argument that stands in for them.
- **Buy in the real App Store.** The `store` steps are for StoreKit testing.
- **Run on a device.** `e2e` runs on simulators.

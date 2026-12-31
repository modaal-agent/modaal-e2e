# Reference of e2e/1.1

`e2e reference` prints this page. [The guide](format.md) shows how the parts work together.

A file names the format's version as its `schema`. These words came with `e2e/1.1`: `faceDown`, `faceUp`, `fold`, `landscapeLeft`, `landscapeRight`, `portraitUpsideDown`, `pose`.

## A test

A test: a file `<name>.json` in the folder of the tests.

- `schema` (text, needed): The first version of the format that has all of the file: `e2e/1.0` or `e2e/1.1`.
- `title` (text, needed): What the test shows, in one line.
- `about` (text): What it protects, for a reader.
- `target` (text): The app's target, for a program that builds the app before the run.
- `device` (`iphone`, `ipad`): The only kind of device the test is for. Left out: it runs on both.
- `start` (`fresh`, `running`): `fresh`: the app is installed anew and launched. `running`: the test goes on with the app as it is. Left out: `fresh`.
- `launch` (object): How the app starts.
- `store` (object): The test's own App Store.
- `steps` (list of steps, needed): The steps, in order. The first one that fails ends the test.

## `launch`

How the app starts.

- `arguments` (list of texts): Launch arguments of the app.
- `language` (text): The app's language, such as `de`. Left out: `en`.
- `region` (text): The region for prices, dates and numbers, such as `DE`. Left out: `US`, also for a language such as `pt-BR`.
- `appearance` (`light`, `dark`): Left out: `light`.
- `orientation` (`portrait`, `landscape`, `landscapeLeft`, `landscapeRight`, `portraitUpsideDown`): How the device is held. `landscape` is `landscapeLeft`. Left out: `portrait`, or `landscape` for an app that allows nothing else on the device; an iPhone Duo that is not closed is held `portrait` for this app too.
- `pose` (`closed`, `halfOpen`, `open`): How far an iPhone Duo is open. A test with a `pose` is skipped on a device that does not fold. Left out: the run's `--pose`.
- `permissions` (object: `all`, `calendar`, `contacts`, `contacts-limited`, `location`, `location-always`, `media-library`, `microphone`, `motion`, `photos`, `photos-add`, `reminders`, `siri`, each `grant`, `revoke`, `reset`): Answers to the system's questions, given before the launch: `{"photos": "grant"}`.
- `voiceOver` (`true` or `false`): `true`: VoiceOver is on before the launch. iOS 27 and later.

## `store`

A test with this key, `{}` at least, has an App Store of its own, without the purchases of another test.

- `config` (text): The app's `.storekit` file, seen from the folder of this file. Left out: the one named by `--storekit`.
- `dialogs` (`off`, `on`): `off`: a purchase goes through without the App Store's sheet. `on`: the sheet comes, for `store.confirm` or `store.cancel`. Left out: `off`.
- `storefront` (text): The App Store's country, in three letters: `DEU`. Left out: the file's.

## Shared steps

Steps that several tests use: a file `shared/<name>.json` in the folder of the tests.

- `schema` (text, needed): The first version of the format that has all of the file: `e2e/1.0` or `e2e/1.1`.
- `title` (text, needed): Shown above the steps.
- `about` (text): What the steps are for, and the values they take, for a reader.
- `steps` (list of steps, needed): The steps, in order.

## The folder's settings

The folder's settings: a file `settings.json` in the folder of the tests.

- `schema` (text, needed): The first version of the format that has all of the file: `e2e/1.0` or `e2e/1.1`.
- `include` (list of folders and packages): Folders whose tests, shared steps and settings this folder has too.
- `values` (object of texts): Texts that the folder's tests name as `${name}`.
- `defaults` (object): What the folder's tests have when they do not say it themselves.

## `defaults`

What the folder's tests have when they do not say it themselves.

- `launch` (object): For every test. Without a `pose`: `--pose` is for a whole run.
- `store` (object): For every test that has a `store`.

## A package in `include`

A folder of a Swift package that the app is built with.

- `package` (text, needed): The name of the package's repository.
- `folder` (text): The folder in it. Left out: `e2e`.

## A step

`do` names what the step does. Every step but `use` may have these keys too:

- `note` (text): Shown in place of the step's own sentence.
- `timeout` (seconds): How long the step waits for what it needs.
- `optional` (`true` or `false`): `true`: the test goes on when the step fails.

A step waits 30 s for what it needs, or what is named below. For the system or another app it waits 90 s.

## An element, or a place

The value of `on`, `to` and `from`. An element has an `id` or a `label`. A place can have `at` too, or alone.

- `id`: The accessibility identifier. It does not follow the language.
- `label`: The accessibility label, for an element without an identifier.
- `in`: `system`: one of the system's messages and sheets. A bundle id: another app.
- `at`: Fractions from the top left, `[0.5, 0.8]`: of the app's window, for a drawing without an element, or of the element beside it. A place of the window fits the devices it was measured on.

## Shared steps in a test

### `use`

The steps of `shared/<steps>.json`, with the values it asks for.

- `steps` (text, needed): The name of the shared file.
- `with` (object of texts): Texts for the `${name}` of the shared steps.

## Touches and checks

### `tap`

Touches an element or a place.

- `on` (place, needed): The element, a point of the window, or a point of an element.

### `doubleTap`

Touches it twice.

- `on` (place, needed): The element, a point of the window, or a point of an element.

### `press`

Holds a finger on it.

- `on` (place, needed): The element, a point of the window, or a point of an element.
- `seconds` (seconds): How long. Left out: 1.

### `type`

Taps a field and types into it.

- `on` (element, needed): The field.
- `text` (text, needed): The text.

### `clear`

Taps a field and deletes its text.

- `on` (element, needed): The field.

### `swipe`

Moves a finger across an element, or across the app's window.

- `direction` (`up`, `down`, `left`, `right`, needed): The way the finger goes.
- `on` (element): Left out: the window.

### `scrollTo`

Drags until the element is in the middle of the screen, or as near to it as the list goes. Waits 90 s.

- `on` (element, needed): The element looked for.
- `direction` (`up`, `down`): The way the finger goes while the element is not in the list yet: `up` looks below, `down` above. Left out: `up`.
- `from` (place): The lower end of the finger's way, up or down, for a list whose rows keep a drag for themselves. Left out: the way lies around the middle of the window.

### `drag`

Drags from one place to another.

- `on` (place, needed): Where the finger goes down. An element without `at`: its middle.
- `to` (place, needed): Where it goes up.
- `hold` (seconds): How long the finger rests at the end before it goes up.

### `rotate`

Turns the device. A warning in the results says when the app did not turn with it.

- `to` (`portrait`, `landscape`, `landscapeLeft`, `landscapeRight`, `portraitUpsideDown`, `faceUp`, `faceDown`, needed): How it is held from here on. `landscapeLeft`, or `landscape`, has the top of the device on the left. `faceUp` lays it on its back, and `faceDown` on its screen.

### `fold`

Opens or closes an iPhone Duo. A test with this step is skipped on a device that does not fold, unless the step is `optional`.

- `to` (`closed`, `halfOpen`, `open`, one of `to` and `angle` is needed): `closed` is 0°, `halfOpen` 90° and `open` 180°. The step waits until the app is on the cover screen, or for the other two on the inner screen.
- `angle` (degrees, 0 to 180, one of `to` and `angle` is needed): The hinge's angle, in place of `to`. Which screen is lit then depends on the angle before, and the step does not compare it.

### `expect`

Waits until an element is there and shows what is given, or until an app is in front.

- `on` (element, one of `on` and `front` is needed): The element. It can lie off the screen, below in a list.
- `front` (text, one of `on` and `front` is needed): The bundle id of the app that comes to the front, such as `com.apple.mobilesafari`.
- `gone` (`true` or `false`): `true`: waits until the element is gone.
- `text` (text): What it shows: its value, or its label when it has no value.
- `label` (text): Its accessibility label.
- `value` (text): Its accessibility value.
- `matches` (regular expression): A regular expression that is found in what it shows.
- `stays` (seconds): It must then stay so for this long. Needed where it was already so before the step in front.

### `screenshot`

Takes a picture of the screen.

- `name` (text, needed): The picture's name in the results.
- `on` (element): The picture is taken once this element stands still.
- `screen` (text): Your own name of the screen, passed on in the results.

### `audit`

Runs Apple's accessibility audit on the screen. Its findings go into the results and fail nothing. Waits 90 s.

## VoiceOver

Needs Xcode 27 and a simulator with iOS 27 or later. The words follow the app's language.

### `voiceOver`

Goes through the screen as swipes to the right do, and compares what VoiceOver says for each element. Waits 90 s.

- `reads` (list of texts, needed): What it says, in its order: an element's label and its kind, `Close Button`.

### `voiceOver.on`

Turns VoiceOver on. `tap` works while it is on, as an ordinary touch.

### `voiceOver.off`

Turns VoiceOver off.

### `voiceOver.expect`

Waits until VoiceOver has said it: where it went after a screen came or changed. Waits 90 s.

- `says` (text, one of `says` and `matches` is needed): What it said last, in full. The app's name can stand before it.
- `matches` (regular expression, one of `says` and `matches` is needed): A regular expression that is found in it.

## The app

### `launch`

Ends the app and launches it again, with its data.

- `arguments` (list of texts): Left out: the test's.
- `language` (text): Left out: the test's.
- `region` (text): Left out: the test's.

### `end`

Ends the app.

### `home`

Goes to the Home Screen. The app stays in the background.

### `return`

Comes back to the app.

### `open`

Opens a link, as another app would.

- `url` (address, needed): The address.

### `pause`

Waits. For a screen that starts to move by itself, where nothing on it tells when.

- `seconds` (seconds, needed): How long.

## The App Store

For a test with a `store`. Needs a simulator with iOS 27 or later: on iOS 26.5 the products do not load.

### `store.confirm`

Buys in the App Store's sheet, and closes the message after it. Waits 90 s.

### `store.cancel`

Closes the App Store's sheet without a purchase. Waits 90 s.

### `store.dialogs`

Shows the App Store's sheets from here on, or hides them.

- `to` (`on`, `off`): `off`: a purchase goes through without a sheet. Left out: `on`.

### `store.buy`

Buys a product outside the app, as on another device.

- `product` (text, needed): The product's id.

### `store.refund`

Refunds the last purchase of a product.

- `product` (text, needed): The product's id.

### `store.askToBuy`

Turns Ask to Buy on or off: a purchase then waits for a parent's answer.

- `to` (`on`, `off`): `off`: purchases go through again. Left out: `on`.

### `store.approve`

The parent approves the purchase that waits.

- `product` (text, needed): The product's id.

### `store.decline`

The parent declines the purchase that waits. On the simulators of iOS 27.0 to 27.3 the app gets the product nevertheless.

- `product` (text, needed): The product's id.

### `store.stopRenewal`

The customer stops the renewal of a subscription.

- `product` (text, needed): The product's id.

### `store.expire`

Ends a subscription now. The step takes 16 s: StoreKit answers an app from a copy of the purchases that can be 15 s old.

- `product` (text, needed): The product's id.

### `store.renewEvery`

How long a subscription's period lasts from here on.

- `seconds` (2, 10, 30, 60, 300, 900, needed): How long.

### `store.fail`

The App Store answers with an error from here on, as without a connection.

- `what` (`loadProducts`, `purchase`, needed): What fails.
- `to` (`on`, `off`): `off`: it works again. Left out: `on`.

### `store.expect`

Waits until the store's purchases are as given. Keys that are left out are not compared.

- `owned` (list of texts): The products the customer has now, without the refunded and the ended ones. `[]`: none.
- `pending` (list of texts): The products that wait for a parent's answer.
- `renews` (`true` or `false`): Whether a subscription renews.
- `lasts` (days): The days from a subscription's purchase to its end.

# charger-watts

See which charger your MacBook is on, right in the menu bar: `140W` when plugged in, `batt` when not.

![The menu bar item showing 140W](docs/menu-bar.png)

Click it for the rest:

```
140W
---
Charger: 140W USB-C Power Adapter
Rated: 140 W
Agreed: 28.0 V x 4.99 A
Live draw: 133.1 W
Battery: charging, 79%
---
Refresh
```

It reads what macOS already knows. No sudo, no network, nothing to sign in to.

## Two ways to run it

### 1. SwiftBar or xbar script

Needs macOS 12 or later and [SwiftBar](https://github.com/swiftbar/SwiftBar) (`brew install --cask swiftbar`) or [xbar](https://xbarapp.com). Copy one file into your plugin folder:

```bash
cp charger-watts.30s.sh "/path/to/your/plugin folder/"
```

It's plain bash plus `ioreg` and `plutil`, which ship with macOS. The `30s` in the file name is how often it runs.

### 2. Small native app

Needs macOS 13 or later and Apple's Command Line Tools (`xcode-select --install`). No Xcode, SwiftBar or xbar.

```bash
./app/build.sh
open "build/Charger Watts.app"
```

To start it at login, add it in System Settings, General, Login Items.

Can't see it? Your menu bar may be full. On our macOS 27 test Mac the item was tucked behind a `«` until another item was closed.

**Gatekeeper:** the app is not signed with an Apple developer account. An app you build yourself opens normally. If someone sends you a built copy, macOS blocks the first launch: open System Settings, Privacy & Security, and click Open Anyway next to the app's name. Only do that if you trust where the copy came from.

## What the lines mean

| Line | Meaning | macOS key (`AppleSmartBattery`) |
|---|---|---|
| title, Rated | The most this charger agreed to give this Mac. With a weak cable it can be less than the number printed on the charger, and then the line says both | `AdapterDetails.Watts`, `Name` |
| Agreed | The volts and amps behind that number | `AdapterDetails.AdapterVoltage`, `Current` |
| Live draw | What the Mac is taking right now. macOS updates it about once a minute | `PowerTelemetryData.SystemPowerIn` |
| Battery | charging, not charging, full or on battery, with percent | `IsCharging`, `FullyCharged`, `CurrentCapacity`, `MaxCapacity` |

## The weak charger warning

A low live draw is normal: a nearly full or idle Mac doesn't need much. So a low draw on its own never warns.

One "battery is draining" reading doesn't warn either. On a 140 W charger under heavy load the battery flips between charging and helping out from one minute to the next.

It warns (`⚠ 30W`) only when the battery has lost 3 points or more while every reading showed the charger at 80% of its rating or above. The count starts over when the draw drops, when you unplug, or after a gap of more than 5 minutes, such as sleep.

This can happen on a full-size charger too: if a heavy job needs more than 140 W for long enough, the warning is true there as well. In 40 minutes of heavy load on our 140 W charger the battery fell 3 points, but the draw dipped below 80% in between, so it did not warn.

## Tested and not tested

- **Seen on a real Mac:** an Apple silicon MacBook Pro on a 140 W charger, plugged in, under heavy load, with the battery charging and with the battery helping out.
- **Only tested with made-up samples:** unplugged, full, plugged in but not charging, a weak charger, a cable that limits the watts, missing keys, a Mac with no battery.
- **Never run:** xbar. The script uses only the basic plugin format that SwiftBar and xbar share, but we only ran it in SwiftBar. macOS versions before 27 are untested too.
- **Untested guess:** Intel Macs. The code handles the keys we expect there, but nobody has run it on one.

The samples in `test/samples` hold only the keys the code reads, plus `Amperage` (below zero means the battery is draining). No serial numbers or device ids. Files starting with `real-` carry real readings, `made-` ones are made up.

```bash
./test/run.sh
```

runs every sample through the script, and through the app as well once it's built. Both must print the same text. It also checks that the built app is stripped of local symbols and that its signature verifies.

## Other tools

There are good ones already, so check these first (looked at in December 2026):

- [Wacchi](https://github.com/piro0919/wacchi): app showing live draw over the charger's maximum. Its menu doesn't show volts and amps.
- [Watt](https://github.com/yaslab/watt): App Store app with the charger's watts in the menu bar. Its code doesn't read the live draw.
- [Stats](https://github.com/exelban/stats): full system monitor. Its battery panel has live and rated adapter watts, volts and a computed current, and a custom title can show the rating.
- [power_wattage](https://github.com/matryer/xbar-plugins/blob/main/System/power_wattage.30s.sh): xbar script with the charger's watts only.

What's different here: the charger's watts as the title, with rating, agreed volts and amps, live draw and battery state together in one click, as a single script you can read in a few minutes or as an app. Nothing here updates itself or goes online.

## License

MIT

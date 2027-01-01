# Linux Insert Menu for Googlebook

Linux Insert Menu makes the Googlebook's insert key open the real Gboard insert menu inside Linux apps, exactly
the same menu Android apps get. Press the key in the Caps Lock position while you type in any Linux app, the
genuine Gboard panel appears with its emoji search, clipboard history and tools, you pick what you want, and it
lands in the Linux app you were typing in. No custom replacement menu anywhere in the chain: the panel you see is
Gboard's own SuperInsert interface, pixel for pixel, because Gboard itself draws it.

This is the project I am most proud of in the whole family. Nothing about it is supposed to be possible. The key
never reaches the input method when a Linux window is focused, the menu belongs to a closed source Google app,
and the device has no root. It works anyway, and it works through official Android channels only.

## The problem

The Googlebook keyboard has no Caps Lock key in the usual sense. The key in that position is a Contextual Insert
key, the same idea as the Quick Insert key on Chromebooks. In Android apps it opens Gboard's insert menu, which is
a panel with emoji search, GIFs, clipboard history and smart tools. I verified this by reading the raw keyboard
device over adb: the key emits `KEY_CONTEXTUAL_INSERT` at hardware level. Capitals come from the Fn combination,
which is a separate keycode entirely.

In Linux apps the key does absolutely nothing. No menu, no capitals, nothing. I traced why, and the answer is a
wall with no door. Linux apps on the Googlebook run inside a virtual machine, and the bridge that connects the VM
to GooglebookOS consumes every single key to forward it into the VM. Nothing ever falls through to the input
method, so Gboard never sees the key. I proved this with input method tracing: pressing the key in an Android app
delivers key events to Gboard, pressing it in a Linux app delivers zero. And even the forward into the VM goes
nowhere, because the contextual insert keycode is too new for the VM's translation table, so the key evaporates
completely.

I want to be precise about how dead this looked. The menu is Gboard's internal interface and only Gboard can draw
it. Gboard is closed source. Its debug content provider exists on the device but is permission gated behind root.
The key cannot reach it through Linux windows. Every normal path is sealed.

## How I solved it

The breakthrough came from separating two things that look like one problem. The trigger is dead, but the
insertion channel is alive. When you type in a Linux app, the VM bridge maintains a real Android input connection
to that text field, and Gboard happily opens editing sessions on it. Text inserted through that channel lands in
the Linux app. The system can receive text perfectly well. It just can never be asked for the menu.

So the design rebuilds the chain around the wall, using only official Android mechanisms:

1. **Detection.** A tiny accessibility service, Insert Bridge, uses the accessibility key event filter, which is
   the one channel in Android that sees keys before the VM bridge can swallow them. It watches for the insert key
   and, critically, only reacts when a Linux window is focused. Everywhere else the key passes through untouched
   and Android apps keep their completely normal menu. The filter makes its decision instantly on the input
   thread and does all real work on a background thread, because a slow accessibility filter freezes the whole
   input pipeline (I hit exactly that freeze during development and fixed it properly).
2. **Focus holding.** The Gboard menu vanishes the moment focus leaves the Android world, which clicking into a
   Linux app obviously does. So the service launches a transparent helper activity, invisible on screen, that
   holds an Android window in focus. With focus held, the injected keypress reaches Gboard and the real menu
   opens and stays open while you browse and pick.
3. **Triggering.** A small daemon on GooglebookOS (adb shell user, no root) watches for the helper and injects
   the contextual insert keypress through the official input pipeline. I verified that injected keypresses are
   faithful enough for Gboard: the SuperInsert panel fires exactly as it does for a hardware press.
4. **Capture.** You pick an emoji or anything else in the menu. Gboard commits it into the helper's text field,
   because as far as Gboard knows that is the focused app. The helper copies the committed text to the Android
   clipboard and finishes.
5. **Delivery.** The clipboard bridge that GooglebookOS already maintains syncs the clipboard into the Linux
   environment, which takes a moment because Android refuses clipboard reads to unfocused Linux apps. The daemon
   waits for the Linux window to actually be focused again, then waits out the sync, and finally pastes with a
   real Ctrl+V chord. Android's own key injection physically cannot press a chord (it types keys one at a time,
   which is how I ended up with stray letters during testing), so the daemon uses a tiny virtual keyboard instead:
   a 200 line C program that creates a uinput device and presses control and V together exactly like a human
   hand. The shell user is allowed to do this without root because it belongs to the input and uhid groups.

Every layer is the genuine article. The menu is Gboard's. The keypress goes through the official pipeline. The
insertion uses the real input connection. The paste is a real key chord from a real (virtual) keyboard. The only
thing I built myself is the plumbing that carries your pick across the wall, and the plumbing is invisible.

## Requirements

- A Lenovo Googlebook running GooglebookOS with the Linux Terminal environment.
- Wireless debugging turned on and paired once from the Linux Terminal, the same pairing the other Googlebook
  Linux projects use.
- Gboard as the input method (the Googlebook default).
- For color emoji inside Linux apps, a color emoji font installed in the Linux environment. I use the literal
  font file from the device itself, `NotoColorEmoji.ttf` pulled out of `/system/fonts`, so Linux renders the same
  glyphs Android does. Apps pick it up at their next start.

## Installation

Download `InsertBridge.apk` from the Releases page and put it next to the installer (or build it yourself with
`android-app/build.sh`, the same gradle free pipeline the Sleep Guard project uses). Then, inside the Linux
Terminal:

```sh
bash install-insertmenu.sh
```

The installer compiles the keyboard synthesizer natively (the Googlebook is x86_64 on both sides of the wall, so
no cross compilation is needed), pushes the GooglebookOS pieces over adb, installs the app, enables the
accessibility service, installs the supervisor, hooks it into session startup and starts everything. One command,
start to finish.

## Using it

Click a text field in any Linux app and press the key in the Caps Lock position. The Gboard insert menu appears.
Pick what you want and it lands in the Linux app a few seconds later. In Android apps the key behaves exactly as
it always did, because the service only intercepts it when a Linux window is focused.

The few seconds of delay are honest physics: the pick has to cross the clipboard bridge, and Android only lets
the bridge sync once the Linux window is focused again. The daemon measures this properly instead of guessing,
because guessing is how you paste yesterday's screenshot into your chat box (ask me how I know).

## Updating

Copy the new files over the old ones and run `bash install-insertmenu.sh` again.

## Uninstalling

Remove the insertbridge lines from `~/.bashrc`, delete
`~/.config/autostart/insertbridge-supervisor.desktop`, delete `~/bin/insertbridge-supervisor.sh` and
`~/bin/insertbridge-host/`, and run these once over adb:

```sh
adb shell 'sh /data/local/tmp/ibkill.sh; rm -f /data/local/tmp/ibdaemon.sh /data/local/tmp/ibkill.sh /data/local/tmp/vkey2 /data/local/tmp/ibdaemon.pid'
adb shell 'pm uninstall local.insertbridge'
```

Then open Settings, Accessibility, and remove Insert Bridge from the enabled services if it is still listed.

## Troubleshooting

If the menu does not open in a Linux app, check these in order:

1. Wireless debugging is on and the Linux Terminal is paired.
2. The supervisor is running: `pgrep -f insertbridge-supervisor` should print a number.
3. The daemon is alive on GooglebookOS: `adb shell 'cat /data/local/tmp/ibdaemon.pid'` should print a number, and
   `adb shell ls /proc/THATNUMBER` should succeed.
4. The accessibility service is enabled: Settings, Accessibility, Insert Bridge should be on.
5. The daemon log tells you exactly which stage ran or failed: `adb shell cat /data/local/tmp/ibdaemon.log`.

If the menu opens but nothing lands in the Linux app, the clipboard sync is the suspect. Copy something small in
an Android app, paste it in the Linux app by hand, and if that takes a moment to appear you are seeing the same
bridge latency the daemon waits out.

## Safety

The accessibility service reads nothing except which window is focused and the key events it needs to recognize,
and it only ever consumes the insert key when a Linux window is focused. It has no network permission and talks
to nothing. The virtual keyboard exists only for the fraction of a second the paste chord takes. Everything runs
with adb shell permissions; there is no root anywhere in the design, and nothing survives a device reboot except
the installed app, exactly like any normal app.

## Limitations

- The pick takes a few seconds to land, because of the clipboard bridge latency described above. In Android apps
  insertion is instant because the menu writes straight into the app. Crossing into a virtual machine is the
  price of admission.
- The system depends on wireless debugging staying enabled, like the other Googlebook Linux projects.
- A Linux environment reset wipes the Linux side; reinstall with the installer. The GooglebookOS pieces survive
  everything short of a factory reset, and the supervisor rebuilds them anyway if they vanish.
- Modifier chords that use the insert key itself are not a thing, since the key is dedicated to opening the menu.

## Files

- `android-app/`: the Insert Bridge Android app, containing the accessibility service, the transparent helper activity, and the
  gradle free build script.
- `host/ibdaemon.sh`: the GooglebookOS daemon that injects the keypress, waits for focus and fires the paste.
- `host/ibkill.sh`: exact daemon management, kills by pid file and process table inspection, never by name
  pattern (learned the hard way: pattern matching kills your own management scripts because the pattern appears
  in their own command lines).
- `host/vkey.c`: the virtual keyboard that presses real key chords through uinput.
- `linuxd/insertbridge-supervisor.sh`: the Linux side supervisor that keeps the whole chain converged to
  healthy: repushes host files, reinstalls the app if it vanishes, re-enables the accessibility service and
  restarts the daemon, every thirty seconds, forever.
- `install-insertmenu.sh`: the installer.

## Related

Part of the [googlebook-projects](https://github.com/iamflying29-sketch/googlebook-projects) family. Pairs
naturally with Linux Screen-Keep, which stops the screen sleeping during Linux video playback, and with the Linux
Firefox fix, which makes Firefox stable enough to type this very sentence into.

## Disclaimer and license

This software is not affiliated with Google, Lenovo or Cognition. It interacts with your device through Android's
own documented and semi-documented user space mechanisms, but it is provided as is, with no warranty. MIT
licensed; see LICENSE.

# Keylet

Keylet runs in the macOS menu bar. Click the keyboard to open Settings, pause, or quit.
An outlined keyboard means paused. A filled keyboard means active. Keylet has no Dock icon.

## Install

Use macOS 13 or later with Xcode Command Line Tools. Run these commands in this directory.

```sh
make test
make install
open ~/Applications/Keylet.app
```

The build targets the current Mac and uses an ad hoc signature. Quit Keylet before replacing it.
macOS may require new permission grants after a rebuild.

## First use

1. Switch Karabiner to **Disable all** or quit it. Keep it installed until you have tried Keylet.
2. Allow Keylet in **Privacy & Security → Accessibility** and **Input Monitoring**. Reopen the app if macOS asks.
3. Pick layouts for each Command key and for Command-Space. **Keep current** disables that switch.
4. Click **Enable**. Try the shortcuts below in TextEdit. Then check your window shortcuts in Bloodcast.
5. Turn on **Open at login** to start Keylet when you sign in.

Pause or quit Keylet before turning Karabiner back on. Keylet restores the mappings it saved if they
still match what it applied. If Keylet quits unexpectedly, reopen it and pause. Reconnecting the
keyboard or restarting macOS also clears temporary HID mappings.

## Controls

Type intervals in milliseconds and press Return or leave the field. Keylet rounds to the nearest
25 ms. The Command tap timeout accepts 100–800 ms and the right Shift interval accepts 100–500 ms.
An empty or invalid entry restores the previous value.

| Gesture | Default result |
| --- | --- |
| Tap left or right Command within 300 ms | Seigiard English or Cyrillic |
| Command-Space | Select English and pass the shortcut through |
| Hold Caps Lock with a key | Control-Shift-Command on that key |
| Caps Lock with H, J, K, L | Left, down, up, right |
| Hold D or F during navigation | Add Shift or Option |
| Caps Lock with U, O, semicolon | Command-Up, Command-Down, Command-Right |
| Double-tap right Shift within 150 ms | Toggle Caps Lock |

The ISO key swap follows the Seigiard Cyrillic input source. Turn it off for other keyboards.
Hyper reserves F18. Keylet temporarily maps Caps Lock to F18 to receive both press and release.
It modifies keyboard events in the signed-in session. Secure input can prevent interception.
Mouse gestures and per-app rules for remote desktops are outside this version.

`make test` exercises synthetic events and runs a read-only check of the settings view, layouts
and keyboard services. It does not grant permissions, send events to other apps or remap hardware.

# Wake a mirrored display before closing the lid

On `mbp2026`, WindowServer stopped responding when the lid closed after the
displays went to sleep. Waking the displays first avoided the failure in two
observed sessions. The agent tries to do this automatically. A fast lid close
can still finish before the external display wakes.

A lid below 30° leaves no time to react: macOS reported the lid closed from 7°
before one sample showed movement. While the lid is open below 30° over a
mirrored display, the agent holds a `PreventUserIdleDisplaySleep` assertion, so
the displays stay awake until the lid closes or reopens. It checks once a
second. The assertion does not stop a display sleep that you request yourself.

On this Mac, `chezmoi apply` compiles the helper with the Xcode Command Line
Tools and loads the LaunchAgent in the current GUI session. It also starts at
login. Other machine roles do not install it.

The agent requests a lid reading every 50 ms while the screens sleep and an
external display mirrors the built-in panel. It ignores extended desktops.
If the lid starts below 70°, the agent watches for a 5° drop from the widest
angle seen during monitoring. If the lid reaches 70° or more, closing it
below 70° triggers the wake. The agent checks the mirror again before running
`/usr/bin/caffeinate -u -t 5`. It ignores a fully closed lid. Within the same
display sleep period, the lid must reopen to at least 80° to rearm the trigger.
The agent stops sampling when the screens wake or the Mac goes to sleep.

## Check the agent

```sh
launchctl print "gui/$(id -u)/com.andrew.lid-wake"
~/.local/bin/lid-wake --status
/usr/bin/log show --last 1d --style compact --predicate 'subsystem == "com.andrew.lid-wake"'
```

The status command reads the current sensor and display state without waking a
display. The macOS unified log records display IDs, start angle, threshold
crossing, previous angle, sample interval in milliseconds, the caffeinate
process and exit code, screen wake notifications, and when the low-lid
assertion starts and ends. `pmset -g assertions` lists it while it is held.
An exit code of zero only confirms that caffeinate completed. Compare the
time of `Screens awake` with lid closure in the power log.

Save your work before testing. With the mirrored displays awake, lower the
lid to about 55° from the keyboard. Wait for the displays to sleep. Lower
the lid to 45° without touching the keyboard or mouse and pause for five
seconds. If the monitor stays dark, reopen the lid and inspect the log.
This checks automatic wake from a partial opening. It cannot establish
whether the monitor wakes in time during a fast close.

## Pause or resume for this login

```sh
launchctl bootout "gui/$(id -u)/com.andrew.lid-wake"
launchctl bootstrap "gui/$(id -u)" ~/Library/LaunchAgents/com.andrew.lid-wake.plist
```

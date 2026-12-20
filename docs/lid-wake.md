# Wake a mirrored display before closing the lid

On `mbp2026`, WindowServer stopped responding when the lid closed after the
displays went to sleep. Waking the displays first avoided the failure in two
observed sessions. The agent tries to do this automatically. A fast lid close
can still finish before the external display wakes.

On this Mac, `chezmoi apply` compiles the helper with the Xcode Command Line
Tools and loads the LaunchAgent in the current GUI session. It also starts at
login. Other machine roles do not install it.

The agent samples the lid sensor every 50 ms while the screens sleep and an
external display mirrors the built-in panel. It ignores extended desktops.
When the angle crosses below 70° it checks the mirror again, then runs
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
crossing, the caffeinate process and exit code, and screen wake notifications.
An exit code of zero only confirms that caffeinate completed. Compare the
time of `Screens awake` with lid closure in the power log.

To check timing, save your work and let the mirrored screens sleep. Lower the
lid slowly to about 60° and pause there. Check for an image before closing it
fully. If the screen stays dark, reopen the lid and inspect the log.

## Pause or resume for this login

```sh
launchctl bootout "gui/$(id -u)/com.andrew.lid-wake"
launchctl bootstrap "gui/$(id -u)" ~/Library/LaunchAgents/com.andrew.lid-wake.plist
```

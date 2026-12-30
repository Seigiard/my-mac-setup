# Bloodcast on macOS

The standard macOS setup includes Bloodcast and its profile. Use macOS 15
or later and Bloodcast 0.1.4 or later for keyboard and script support.

## Set up a Mac

1. If you already use Bloodcast, back up `~/.bloodcast` before applying
   the profile. Quit the old app when ready to lose its in-memory
   clipboard history.
2. Review the chezmoi diff. The profile manages the preferences listed in
   `modify_private_settings.txt` and keeps other settings.
   The files `bindings.tsv` and `commands.tsv` are managed in full. Copy local
   changes to their chezmoi sources before applying or they will be lost.
3. Apply the configuration and run the macOS Brewfile if needed. Open
   Bloodcast from Applications. Verify the download before allowing an
   unsigned or unnotarized build. Check Accessibility for selection and
   window commands, and Automation for Spotify.
4. Free Option-Space for Bloodcast. Switchblade uses Command-Space.
   Open Bloodcast with Option-Space. Check Ghostty with `t`, clipboard history
   with Shift-Command-V, and try `200 uah in eur` and `password 24`. The built-in
   generator has no 90-second clipboard timer.
5. Check Spotify with `sp`, `spn`, `spp` and `np`. Run `np` again to
   update the track. The scripts can launch Spotify.
6. With jq installed and Codex CLI signed in, select non-sensitive text and run `en`, `ua`,
   `sk` or `fix`. The selection goes to Codex and can appear in the shell
   process arguments. Command-Return copies the result. The command leaves
   the original text unchanged.

## Window shortcuts

Switchblade 0.1.15 handles window placement. Quit both launchers before
applying the two profiles, then reopen them. Allow Switchblade to use
Accessibility. Hold Control-Shift-Command and press an arrow key.

- Left and Right cycle the window width through ½, ⅔ and ⅓ on that side.
- Up maximizes the window within the usable screen area.
- Down centers the window at half width. Repeating it keeps the same width.

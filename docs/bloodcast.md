# Bloodcast on macOS

Use this profile after the Homebrew cask `chloevpin/tap/bloodcast` includes the
keyboard and script changes from upstream commit `5f3cf7e`. Version 0.1.3 lacks
them. Check the [cask](https://github.com/ChloeVPin/homebrew-tap/blob/main/Casks/bloodcast.rb)
and the release notes before enabling it. This profile needs macOS 15 or later.

## Switch one Mac

1. Confirm this checkout is the source that chezmoi uses. Save a private copy
   of `~/.bloodcast` outside the managed directory. Quit the fork when ready
   to lose its in-memory clipboard history.
2. Run `mkdir -p ~/.config && touch ~/.config/bloodcast-homebrew`. This local
   marker enables both the cask and the profile. Review the chezmoi diff
   before applying it. The profile manages the preferences listed in
   `modify_private_settings.txt` and keeps other settings. It replaces the listed
   bindings and writing commands by target, removes the old password and
   writing plugin bindings, and keeps other rows. Check for alias conflicts.
3. Apply the configuration and run the macOS Brewfile if needed. Open
   Bloodcast from Applications. Verify the download before allowing an
   unsigned or unnotarized build. Check Accessibility for selection and
   window commands, and Automation for Spotify.
4. Free Command-Space in Spotlight or other launchers first.
   Open search with Command-Space. Check Ghostty with `t`, clipboard history
   with Shift-Command-V, and window placement with Control-Shift-Command
   and each arrow. Try `200 uah in eur` and `password 24`. The built-in
   generator has no 90-second clipboard timer.
5. Check Spotify with `sp`, `spn`, `spp` and `np`. Run `np` again to
   update the track. The scripts can launch Spotify.
6. With Codex CLI signed in, select non-sensitive text and run `en`, `ua`,
   `sk` or `fix`. The selection goes to Codex and can appear in the shell
   process arguments. Command-Return copies the result. The command leaves
   the original text unchanged.

To roll back, quit the Homebrew app, remove the opt-in marker and restore
the saved profile before reopening the fork. Removing the marker alone
stops management. It does not uninstall Bloodcast or undo file changes.

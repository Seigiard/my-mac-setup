#!/bin/sh
# @bloodcast.title Play or Pause
# @bloodcast.packageName Spotify
# @bloodcast.icon /Applications/Spotify.app
# @bloodcast.mode silent
exec /usr/bin/osascript -l JavaScript "$HOME/.bloodcast/helpers/spotify.jxa" toggle

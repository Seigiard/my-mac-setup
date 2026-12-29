#!/bin/sh
# @bloodcast.title Next Track
# @bloodcast.packageName Spotify
# @bloodcast.icon /Applications/Spotify.app
# @bloodcast.mode silent
exec /usr/bin/osascript -l JavaScript "$HOME/.bloodcast/helpers/spotify.jxa" next

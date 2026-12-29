#!/bin/sh
# @bloodcast.title Volume Up
# @bloodcast.packageName Spotify
# @bloodcast.icon /Applications/Spotify.app
# @bloodcast.mode silent
exec /usr/bin/osascript -l JavaScript "$HOME/.bloodcast/helpers/spotify.jxa" louder

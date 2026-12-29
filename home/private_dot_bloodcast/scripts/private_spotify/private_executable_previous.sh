#!/bin/sh
# @bloodcast.title Previous Track
# @bloodcast.packageName Spotify
# @bloodcast.icon /Applications/Spotify.app
# @bloodcast.mode silent
exec /usr/bin/osascript -l JavaScript "$HOME/.bloodcast/helpers/spotify.jxa" previous

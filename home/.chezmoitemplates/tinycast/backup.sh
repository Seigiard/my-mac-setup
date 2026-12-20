#!/bin/bash
set -euo pipefail

backup=$1
local_file=$2
[[ -f "$local_file" && -f "$backup" ]] || exit 0
cmp -s "$backup" "$local_file" && exit 0

# Keep the reviewed pair stable while Tinycast can still write settings.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$backup" "$work/backup"
cp "$local_file" "$work/local"
diff -u -L 'my-mac-setup (Tinycast backup)' -L 'This Mac (~/.config/tinycast/settings.json)' "$work/backup" "$work/local" || [[ $? == 1 ]]
echo
echo 'Press Enter to leave the backup unchanged and continue chezmoi apply.'
printf "Replace the Tinycast backup in my-mac-setup with this Mac's settings.json? [y/N] "
IFS= read -r answer || exit 1
case "$answer" in
  y|Y|yes|YES) ;;
  *) exit 0 ;;
esac
if ! cmp -s "$work/backup" "$backup" || ! cmp -s "$work/local" "$local_file"; then
  echo 'Tinycast settings changed during review. Run chezmoi apply again.' >&2
  exit 1
fi
mv "$work/local" "$backup"
echo 'Replaced the Tinycast backup in my-mac-setup. Review with git diff before committing.'

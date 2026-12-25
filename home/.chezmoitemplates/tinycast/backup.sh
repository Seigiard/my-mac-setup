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
echo 'Tinycast settings differ.'
echo '  [Enter] Skip     Keep both copies unchanged'
echo '  [s]     Save     Copy settings from this Mac to my-mac-setup'
echo '  [r]     Restore  Replace settings on this Mac with the my-mac-setup backup'
printf 'Choose Skip, Save or Restore [Skip] '
IFS= read -r answer || answer=
case "$answer" in
  s|S|save|Save|SAVE) action=save ;;
  r|R|restore|Restore|RESTORE) action=restore ;;
  *) echo 'Skipped Tinycast settings. Both copies are unchanged.'; exit 0 ;;
esac
if ! cmp -s "$work/backup" "$backup" || ! cmp -s "$work/local" "$local_file"; then
  echo 'Tinycast settings changed during review. Run chezmoi apply again.' >&2
  exit 1
fi
if [[ $action == save ]]; then
  cat "$work/local" > "$work/backup"
  mv "$work/backup" "$backup"
  echo 'Saved Tinycast settings in my-mac-setup. Review with git diff before committing.'
else
  cat "$work/backup" > "$work/local"
  mv "$work/local" "$local_file"
  echo 'Restored Tinycast settings on this Mac.'
fi

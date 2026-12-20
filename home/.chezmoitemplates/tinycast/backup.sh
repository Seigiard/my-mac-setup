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
diff -u -L 'Tinycast (repository)' -L 'Tinycast (this Mac)' "$work/backup" "$work/local" || [[ $? == 1 ]]
printf 'Update the repository backup with settings from this Mac? [y/N] '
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
echo 'Updated Tinycast settings in the repository. Review with git diff before committing.'

#!/bin/bash
set -euo pipefail
umask 077

# A stale config can silently keep a revoked laptop or add the agents VM.
chezmoi --source ./home execute-template <<'TEMPLATE'
{{- $expected := list -}}
{{- range .machines.roles -}}
  {{- if and (hasKey . "age_recipient") (not (hasKey . "secrets_scope")) -}}
    {{- $expected = append $expected .age_recipient -}}
  {{- end -}}
{{- end -}}
{{- if or (empty $expected) (ne (sortAlpha $expected | toJson) (sortAlpha .chezmoi.config.age.recipients | toJson)) -}}
  {{- fail "Refresh the laptop recipient list with chezmoi init before re-encrypting" -}}
{{- end -}}
TEMPLATE

api=home/private_dot_config/secrets/encrypted_private_api-keys.yaml.age
keylet='home/private_Library/private_Application Support/private_Keylet Signing/private_release.pem.age'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Finish both pipelines before replacing either encrypted source.
for file in "$api" "$keylet"; do
  chezmoi decrypt "$file" | chezmoi encrypt > "$work/${file##*/}"
done
for file in "$api" "$keylet"; do
  mv -f "$work/${file##*/}" "$file"
  echo "re-encrypted $file"
done

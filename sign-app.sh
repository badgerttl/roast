#!/bin/bash
set -eu
bundle=${1:?Specify an app bundle}
identity=${MAC_SIGNING_IDENTITY:-}
config="$HOME/.config/mac-apps/signing-identity"
if [[ -z "$identity" && -f "$config" ]]; then
    identity=$(cat "$config")
    [[ -n "$identity" ]] || { echo "Signing identity file is empty" >&2; exit 1; }
fi
if [[ -z "$identity" ]]; then
    echo "No configured identity. Using ad hoc signing for $bundle." >&2
    identity=-
fi
codesign --force --sign "$identity" "$bundle"
codesign --verify --strict "$bundle"

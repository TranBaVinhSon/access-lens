#!/bin/sh
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
python3 "$here/../../access-lens/scripts/selftest.py" --demo "$work"
cp "$work/map.json" "$here/../Resources/sample-map.json"
chmod 644 "$here/../Resources/sample-map.json"
echo "Wrote mac/Resources/sample-map.json"

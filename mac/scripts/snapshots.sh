#!/bin/bash
set -euo pipefail

out="${1:?usage: snapshots.sh OUT [SCREEN ...]}"
shift
mac="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
cd "$mac"
swift build --product AccessLensSnapshots
tool="$(swift build --show-bin-path)/AccessLensSnapshots"
screens=("$@")
if [ ${#screens[@]} -eq 0 ]; then
  read -r -a screens <<<"$("$tool" list | tr '\n' ' ')"
fi
for screen in "${screens[@]}"; do
  for lang in en ja; do
    "$tool" "$screen" --out "$out/$screen-$lang.png" --lang "$lang"
    "$tool" "$screen" --out "$out/$screen-$lang-dark.png" --lang "$lang" --dark
  done
done

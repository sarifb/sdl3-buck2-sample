#!/usr/bin/env bash
# Build once, then let Nix compare fresh offline outputs with the originals.
set -euo pipefail
cd "$(dirname "$0")/.."
if (( $# == 0 )); then set -- coldeer web; fi
options=(--no-link --keep-going)
targets=()
mobile=0
for package in "$@"; do
  case "$package" in
    android) echo "Choose android-unsigned to exclude the temporary debug signature." >&2; exit 2 ;;
    ios|ios-sim|android-unsigned) mobile=1 ;;
    coldeer|web|windows) ;;
    *) echo "Unknown package $package" >&2; exit 2 ;;
  esac
  targets+=(".#$package")
done
if (( mobile )); then options+=(--impure); fi
nix build "${options[@]}" "${targets[@]}"
nix build --offline --rebuild "${options[@]}" "${targets[@]}"

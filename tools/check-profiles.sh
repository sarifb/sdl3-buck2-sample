#!/usr/bin/env bash
# Run in nix develop. Build only the pinned source targets.
set -euo pipefail
cd "$(dirname "$0")/.."
args=()
for project in SDL SDL_image SDL_mixer SDL_ttf; do
  source_dir=$(buck2 build "//third_party:${project}_src" --show-simple-output)
  if [[ $project == SDL ]]; then
    args+=(--sdl "$source_dir")
  else
    args+=(--addon "$project" "$source_dir")
  fi
done
python3 tools/update-profiles.py "${args[@]}" "$@"

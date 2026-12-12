#!/usr/bin/env bash
# Fetch read-only reference repos into references/ (git-ignored).
# These are for reading only: nothing here is built, installed, or used by the game.
# Safe to re-run: repos that already exist are skipped.
# Windows: run scripts/fetch_references.ps1 instead (or this file from Git Bash).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REF_DIR="$ROOT/references"

# Make sure references/ is git-ignored before cloning anything.
touch "$ROOT/.gitignore"
if ! grep -qxF 'references/' "$ROOT/.gitignore"; then
  printf '\n# Read-only reference repos\nreferences/\n' >> "$ROOT/.gitignore"
  echo "Added references/ to .gitignore"
fi
mkdir -p "$REF_DIR"
# Keep Godot from importing these repos as part of the game (it would try to load their addons).
touch "$REF_DIR/.gdignore"

# name|url|extra clone flags
REPOS=(
  "JoltPhysics|https://github.com/jrouwe/JoltPhysics.git|"
  "Terrain3D|https://github.com/TokisanGames/Terrain3D.git|"
  "EffekseerForGodot4|https://github.com/effekseer/EffekseerForGodot4.git|--recursive --shallow-submodules"
  "recastnavigation|https://github.com/recastnavigation/recastnavigation.git|"
)

for entry in "${REPOS[@]}"; do
  IFS='|' read -r name url flags <<< "$entry"
  dest="$REF_DIR/$name"
  if [ -d "$dest/.git" ]; then
    echo "skip   $name (already cloned)"
    continue
  fi
  echo "clone  $name"
  # Skip Git LFS downloads: binary assets stay as small pointer files, which is
  # fine for reading code and avoids needing git-lfs installed.
  # shellcheck disable=SC2086
  if ! GIT_LFS_SKIP_SMUDGE=1 git -c filter.lfs.process= -c filter.lfs.smudge= \
       -c filter.lfs.required=false clone --depth 1 $flags "$url" "$dest"; then
    rm -rf "$dest"   # don't leave a half-cloned repo that later runs would skip
    echo "ERROR: failed to clone $name" >&2
    exit 1
  fi
done

echo "Done. Reference repos are in $REF_DIR (read-only; see docs/REFERENCES.md)."

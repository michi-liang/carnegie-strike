#!/usr/bin/env bash
# Run every Godot test script headless. Each test_*.gd extends SceneTree and
# calls quit(0) on pass / quit(1) on fail, printing "PASS name" / "FAIL name: reason".
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT="${GODOT:-godot}"
status=0
shopt -s nullglob
tests=("$ROOT"/tests/godot/test_*.gd)
if [ ${#tests[@]} -eq 0 ]; then
  echo "no Godot tests found"
  exit 1
fi
# Rebuilding the generated shell must never touch the hand-maintained playable scene.
PLAYABLE="$ROOT/map/cuc_1f/cuc_1f.tscn"
if [ -f "$PLAYABLE" ]; then
  before="$(mktemp)"
  cp "$PLAYABLE" "$before"
  "$GODOT" --headless --path "$ROOT" -s res://map/cuc_1f/build_cuc.gd >/dev/null 2>&1
  if cmp -s "$PLAYABLE" "$before"; then echo "PASS test_rebuild_safe"; else echo "FAIL test_rebuild_safe: cuc_1f.tscn changed"; status=1; fi
  rm -f "$before"
else
  echo "INFO test_rebuild_safe skipped (cuc_1f.tscn not created yet)"
fi

for t in "${tests[@]}"; do
  rel="res://${t#"$ROOT"/}"
  out="$("$GODOT" --headless --path "$ROOT" -s "$rel" 2>&1)"
  code=$?
  echo "$out" | grep -E '^(PASS|FAIL|INFO)' || true
  echo "$out" | grep -E 'SCRIPT ERROR|Parse Error' | head -5 || true
  if [ $code -ne 0 ]; then
    echo "FAIL $(basename "$t") (exit $code)"
    status=1
  fi
done
exit $status

#!/bin/sh
# Test cli.gd: run each tests/cli/NAME.b4i and compare with NAME.out.
#
# Run: GODOT=/path/to/godot tools/test_cli.sh
# Prints "ok: NAME" or "FAIL: NAME" lines. Exit code 0 when all pass.
set -eu
ROOT=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
GODOT=${GODOT:-godot}
fail=0
for src in "$ROOT"/tests/cli/*.b4i; do
  name=$(basename "$src" .b4i)
  # godot prints a version header and a blank line: skip them.
  got=$(timeout -k 10 60 "$GODOT" --path "$ROOT" --headless --script cli.gd \
    -- "tests/cli/$name.b4i" 2>&1 | tail -n +3) || true
  want=$(cat "$ROOT/tests/cli/$name.out")
  if [ "$got" = "$want" ]; then
    echo "ok: $name"
  else
    echo "FAIL: $name"
    echo "--- want"; echo "$want"
    echo "--- got"; echo "$got"
    fail=1
  fi
done
exit $fail

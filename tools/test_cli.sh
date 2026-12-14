#!/bin/sh
# Tests for cli.gd. Needs a Godot 4 binary in $GODOT (default: godot).
# No network.
# Usage: GODOT=/path/to/godot sh tools/test_cli.sh
#
# Part 1: run each tests/cli/NAME.b4i and compare with NAME.out.
# Part 2: rules that b4-tests.org (in the b4 repository) does not cover.
# Prints "ok   NAME" or "FAIL NAME" lines. Exit code 0 when all pass.
set -eu
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}

fails=0
# compare NAME GOT EXPECTED
compare() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    echo "     got:      $2"
    echo "     expected: $3"
    fails=1
  fi
}

# godot prints a version header and a blank line: "tail -n +3" skips them.
for src in tests/cli/*.b4i; do
  name=$(basename "$src" .b4i)
  got=$(timeout -k 10 60 "$GODOT" --headless --path . --script cli.gd \
    -- "tests/cli/$name.b4i" 2>&1 | tail -n +3) || true
  compare "file: $name" "$got" "$(cat "tests/cli/$name.out")"
done

# check NAME INPUT EXPECTED: send INPUT on stdin, compare the output.
check() {
  got=$(printf '%s\n' "$2" | timeout -k 10 60 "$GODOT" --headless --path . --script cli.gd 2>&1 | tail -n +3) || true
  compare "$1" "$got" "$3"
}

check "the program stops at the end of input without /q" \
  "1 2 ?d" "ds: [1 2]"
check "upper case hex is a number, lower case is an op" \
  ":100 AD DC CD DB ad dc
?100 /q" "AD DC CD DB ad dc .. .. .. .. .. .. .. .. .. .."
check "AD in immediate mode is a number" \
  "AD ?d /q" "ds: [AD]"
check "a negative number" \
  "-5 ?d /q" "ds: [-5]"
check ":R in the middle of a line" \
  ":A 7F :B FF
?A ?B /q" "00000100
00000101"
check "a semicolon ends assembly" \
  ":100 c1 c2 ; 5 ?d /q" "ds: [5]"
check "a comment ends the line" \
  "1 # 2 3
?d /q" "ds: [1]"
check "a label is called by name, in a word and from the prompt" \
  ":two c2 rt
:four two two ad rt
four ?d /q" "ds: [4]"
check "the address of a label" \
  ":100 .. ..
:lbl 11 22
\`lbl ?d /q" "ds: [102]"
check "@name in a word is li, the address, ri" \
  ":200 ..
:v 04 03 02 01
:100 @v !v
?100 /q" "li ^A ^B .. .. ri li ^A ^B .. .. wi .. .. .. .."
check "/C clears the labels" \
  ":two c2 rt
/C
two" "!! what does 'two' mean?"
check "an unknown word in assembly is an error" \
  ":100 zz
?100" "unknown word: zz"
check "io 'e' output shows at the end of the line" \
  ":E lb 'e io rt
'h ^E 'i ^E ?d
/q" "ds: []
hi"

if [ "$fails" = 0 ]; then
  echo "All cli tests passed."
else
  exit 1
fi

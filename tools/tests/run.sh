#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export LUA="${LUA:-lua5.1}" TZ=UTC
shopt -s nullglob
for test in tools/tests/test_*.lua; do
  echo "$test"
  "$LUA" "$test"
done
python_tests=(tools/tests/test_*.py)
if (( ${#python_tests[@]} )); then
  python3 -B -m unittest discover -s tools/tests -p 'test_*.py' -v
fi

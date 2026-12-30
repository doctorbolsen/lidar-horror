#!/bin/sh
# Runs every check in parallel. Usage: tests/run.sh
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
# Stop straight away if the game does not even compile.
timeout 20 godot --headless --path . --quit-after 5 >"$out/compile" 2>&1
if grep -E -A1 'SCRIPT ERROR|ERROR:' "$out/compile"; then echo "DOES NOT COMPILE"; exit 1; fi
for part in maps player entity hunt systems doors finish rooms kill crawl puzzles story tracker building depths; do
	timeout 90 godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn -- $part >"$out/$part" 2>&1 &
done
for who in host join join2; do
	timeout 60 godot --headless --path . res://tests/coop.tscn -- $who >"$out/coop_$who" 2>&1 &
done
wait
grep -hE '^(PASS|FAIL|RESULT|  [a-z])|ERROR|at: .*gd' "$out"/*
echo "Same map and puddles for all three players (expect 3 and 3):"
grep -hE '^(MAP|PUDDLES)' "$out"/coop_* | sort | uniq -c
if grep -qE 'SCRIPT ERROR' "$out"/*; then echo "SCRIPT ERRORS (logs in $out)"; exit 1; fi
[ "$(grep -lE '^RESULT.* 0 failure' "$out"/* | wc -l)" = 18 ] && echo "ALL PASSED" || { echo "SOMETHING FAILED (logs in $out)"; exit 1; }

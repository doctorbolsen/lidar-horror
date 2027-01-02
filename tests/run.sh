#!/bin/sh
# Runs every check, several at a time. Usage: tests/run.sh
cd "$(dirname "$0")/.." || exit 1
# One at a time on this computer: the co-op part needs its network port to itself.
exec 9>"${TMPDIR:-/tmp}/detection-tests.lock"
flock 9
out=$(mktemp -d)
# Stop straight away if the game does not even compile.
timeout 20 godot --headless --path . --quit-after 5 >"$out/compile" 2>&1
if grep -E -A1 'SCRIPT ERROR|ERROR:' "$out/compile"; then echo "DOES NOT COMPILE"; exit 1; fi
for who in host join join2; do
	timeout 75 godot --headless --path . res://tests/coop.tscn -- $who >"$out/coop_$who" 2>&1 &
done
for who in host escape quit crash; do
	timeout 75 godot --headless --path . res://tests/leave.tscn -- $who >"$out/leave_$who" 2>&1 &
done
for who in host fallen carrier quitter; do
	timeout 90 godot --headless --path . res://tests/regrow.tscn -- $who >"$out/regrow_$who" 2>&1 &
done
for who in host guest; do
	timeout 60 godot --headless --path . res://tests/slow.tscn -- $who >"$out/slow_$who" 2>&1 &
done
for who in host guest; do
	timeout 140 godot --headless --path . res://tests/tunnel.tscn -- $who >"$out/tunnel_$who" 2>&1 &
done
for who in host guest; do
	timeout 60 godot --headless --path . res://tests/feats.tscn -- $who >"$out/feats_$who" 2>&1 &
done
wait # not all at once: they play in real time
for who in host named plain; do
	timeout 75 godot --headless --path . res://tests/people.tscn -- $who >"$out/people_$who" 2>&1 &
done
for who in host guest quitter; do
	timeout 75 godot --headless --path . res://tests/vote.tscn -- $who >"$out/vote_$who" 2>&1 &
done
for who in host guest; do
	timeout 75 godot --headless --path . res://tests/practice.tscn -- $who >"$out/practice_net_$who" 2>&1 &
done
for who in host guest; do
	timeout 90 godot --headless --path . res://tests/jobs.tscn -- $who >"$out/jobs_$who" 2>&1 &
done
for who in host guest; do
	timeout 110 godot --headless --path . res://tests/loot.tscn -- $who >"$out/loot_$who" 2>&1 &
done
for who in host guest; do
	timeout 60 godot --headless --path . res://tests/preset.tscn -- $who >"$out/preset_$who" 2>&1 &
done
wait
# A full house: eight, and one too many. On its own, for that is nine copies of the game.
timeout 100 godot --headless --path . res://tests/crowd.tscn -- host >"$out/crowd_host" 2>&1 &
timeout 100 godot --headless --path . res://tests/crowd.tscn -- late >"$out/crowd_late" 2>&1 &
for i in 1 2 3 4 5 6 7; do
	timeout 100 godot --headless --path . res://tests/crowd.tscn -- join >"$out/crowd_$i" 2>&1 &
done
# These play in real time and talk to each other: with everything else going on at once they
# miss their cues. So the rest waits for them.
wait
parts="crawl hunt maps player entity systems doors finish rooms kill puzzles story tracker building depths"
for f in tests/part_*.gd; do
	[ -e "$f" ] && f=${f#tests/part_} && parts="$parts ${f%.gd}"
done
# The slowest go first, so that none of them is left running alone at the end.
slow="crawl_beast custom mixed jobs jobs_big jobs_small loot practice rounds advanced remains cloning ranging deluge maps hunt layout puzzles careless_late chamber careless opening entity crawl opening_skip building systems"
{ echo $slow $parts | tr ' ' '\n' | awk '!seen[$0]++'; } | OUT="$out" xargs -P 10 -I{} sh -c 'timeout 400 godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn -- {} >"$OUT/{}" 2>&1'
wait
want=$(($(echo $parts | wc -w) + 40))
grep -hE '^(PASS|FAIL|RESULT|  [a-z])|ERROR|at: .*gd' "$out"/*
echo "Same map, puddles, cold rooms and dots on the test room's screen for all three players (expect 3 of each):"
grep -hE '^(MAP|PUDDLES|COLD|SCREEN)' "$out"/coop_* | sort | uniq -c
echo "And the same custom building for both (expect 2):"
grep -hE '^MAP' "$out"/slow_* | sort | uniq -c
echo "And the same saved building and objectives (expect 2 of each):"
grep -hE '^(MAP|GOALS)' "$out"/preset_* | sort | uniq -c
echo "And the same tunnels, and the drowned washed up at the same spot, for both (expect 2 of each):"
grep -hE '^(TUNNELS|ASHORE)' "$out"/tunnel_* | sort | uniq -c
echo "And the same stars (expect 2 of each):"
grep -hE '^STARS' "$out"/jobs_* | sort | uniq -c
echo "And the same valuables, taken, dropped and brought out (expect 2 of each):"
grep -hE '^(LOOT|HOLDER|LIES|AFTER)' "$out"/loot_* | sort | uniq -c
if grep -qE 'SCRIPT ERROR' "$out"/*; then echo "SCRIPT ERRORS (logs in $out)"; exit 1; fi
[ "$(grep -lE '^RESULT.* 0 failure' "$out"/* | wc -l)" = "$want" ] && echo "ALL PASSED" || { echo "SOMETHING FAILED (logs in $out)"; exit 1; }

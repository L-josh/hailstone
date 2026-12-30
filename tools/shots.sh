#!/bin/sh
# tools/shots.sh <out folder> <art folder or ""> scene...: plays and draws the scenes, eight at a time.
out=$1; art=$2; shift 2
one() { HAIL_ART="$art" lua5.1 tests/scenes.lua "$1" "$out/$1.txt" 2>&1 | head -6 | cut -c1-220 | sed "s/^/$1: /"; python tools/draw.py "$out/$1.txt" "$out/$1.png" "$art" 2>&1 | sort | uniq -c | tail -4; }
n=0
for s in "$@"; do one "$s" & n=$((n + 1)); [ $((n % 8)) = 0 ] && wait; done
wait

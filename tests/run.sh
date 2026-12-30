#!/usr/bin/env bash
# The tests in six low-priority processes:  bash tests/run.sh [filter] [--files=a,b] [--all: also the slow ones of slow.txt]
# WUBER_DIR=<folder with Wuber.toc> also plays the tests against the untouched Wuber addon (tests/interop).
here="$(cd "$(dirname "$0")" && { pwd -W 2>/dev/null || pwd; })"
n="${JOBS:-6}"
out="$(mktemp -d)"
start=$SECONDS
for k in $(seq 1 "$n"); do
	nice -n 15 lua5.1 "$here/run.lua" "$@" --times --shard "$k/$n" > "$out/$k" 2>&1 &
done
fail=0
for job in $(jobs -p); do wait "$job" || fail=1; done
grep -h -A 12 "^ *[0-9.]*  FAIL  " "$out"/* | cut -c1-600
# a process that stopped without its last line broke while loading
for k in $(seq 1 "$n"); do grep -q "passed, .* failed" "$out/$k" || { fail=1; echo "process $k stopped:"; tail -5 "$out/$k"; }; done
awk '/ passed, .* failed$/ { p += $1; f += $3 } END { printf "\n%d passed, %d failed", p, f }' "$out"/*
echo " in $((SECONDS - start)) s"
rm -rf "$out"
exit $fail

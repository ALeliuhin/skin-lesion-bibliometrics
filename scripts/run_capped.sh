#!/usr/bin/env bash
# Run one bibliometrix script in a memory-capped cgroup so that a runaway R
# process is killed alone instead of triggering a system-wide out-of-memory kill.
# Usage: scripts/run_capped.sh <script.R> [args...]   (MEM_MAX defaults to 6G)
exec systemd-run --user --scope --quiet -p MemoryMax="${MEM_MAX:-6G}" -p MemorySwapMax=0 Rscript "$@"

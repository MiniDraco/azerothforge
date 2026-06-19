#!/usr/bin/env bash
# ============================================================================
#  34-performance-watch-diff.sh
#  Tail a worldserver log and surface the tick-DIFF / slow-map warnings that
#  actually tell you the server is falling behind. Linux/macOS (bash).
#
#  USAGE:
#     chmod +x 34-performance-watch-diff.sh
#     ./34-performance-watch-diff.sh /path/to/Server.log
#
#  If no path is given it tries the common AzerothCore location.
#  Windows users: use the worldserver console directly, or run this under WSL.
# ============================================================================

set -euo pipefail

LOG="${1:-/home/acore/azerothcore/env/dist/logs/Server.log}"

if [[ ! -f "$LOG" ]]; then
  echo "Log not found: $LOG"
  echo "Pass the path to your worldserver log: $0 /path/to/Server.log"
  exit 1
fi

echo "Watching $LOG for performance signals (Ctrl+C to stop)..."
echo "Looking for: tick diff, slow map updates, deadlocks, DB query errors."
echo "----------------------------------------------------------------------"

# grep -E patterns:
#   diff           -> the core's average update time diff lines
#   Update time     -> per-map "Update time diff" slow-map warnings
#   takes too long  -> assorted "X took too long" warnings
#   Deadlock        -> InnoDB deadlocks (DB contention)
#   query           -> SQL errors that often hide a perf problem
tail -n 0 -F "$LOG" | grep --line-buffered -iE \
  'diff|update time|takes? too long|deadlock|query|slow' \
  | while IFS= read -r line; do
      ts="$(date '+%H:%M:%S')"
      echo "[$ts] $line"
    done

#!/usr/bin/env bash
# Tests for scripts/plan-path.sh. Run from anywhere: ./tests/plan-path.test.sh
set -euo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/scripts/plan-path.sh"
failures=0

check() {
  # check <name> <expected> <actual>
  if [ "$2" = "$3" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1"
    echo "  expected: $2"
    echo "  actual:   $3"
    failures=$((failures + 1))
  fi
}

path() { "$script" "$1" "$2" | awk '/^ *[0-9]+\. /{printf "%s%s", sep, $2; sep=" "}'; }
status() { "$script" "$@" >/dev/null 2>&1 && echo 0 || echo $?; }

check "16.7 to 18.2" "16.11 17.1 17.3 17.5 17.8 17.11 18.2" "$(path 16.7.10 18.2)"
check "target between stops is added" "19.2 19.4" "$(path 18.11.1 19.4)"
check "target on a stop is not repeated" "19.2 19.5" "$(path 18.11 19.5)"
check "two-digit minors sort after single-digit" "18.11" "$(path 18.8 18.11)"
check "same minor needs no stop" "" "$(path 18.11.1 18.11.4)"
check "PostgreSQL gate precedes 19.x" "1" "$("$script" 18.11 19.2 | grep -c 'PostgreSQL 17 or newer before GitLab 19.0')"
check "no gate within a major" "0" "$("$script" 18.2 18.11 | grep -c 'gate:' || true)"
check "pre-15 start is refused" "1" "$(status 12.10.14 16.3)"
check "downgrade is refused" "1" "$(status 18.5 18.2)"
check "bad input shows usage" "2" "$(status latest 18.2)"

exit "$((failures > 0))"

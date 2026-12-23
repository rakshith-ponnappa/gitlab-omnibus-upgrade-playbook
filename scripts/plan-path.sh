#!/usr/bin/env bash
# Print the required GitLab upgrade stops between two versions, plus PostgreSQL gates.
# Offline and read-only. Usage:
#   ./scripts/plan-path.sh <current> <target>      e.g. ./scripts/plan-path.sh 16.7.10 19.5
# Stops come from https://docs.gitlab.com/update/upgrade_paths/ (checked December 2026).
# Confirm the result with the official Upgrade Path tool before raising a change.
set -euo pipefail

usage() {
  echo "Usage: $0 <current-version> <target-version>   (e.g. 16.7.10 19.5)" >&2
  exit 2
}

[ $# -eq 2 ] || usage
for v in "$1" "$2"; do
  [[ $v =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || usage
done

# version|condition (empty = always required)
stops=(
  "15.0|"
  "15.1|multiple web nodes"
  "15.4|"
  "15.11|"
  "16.0|many users or a large pipeline variables history"
  "16.1|NPM packages in the package registry"
  "16.2|large pipeline variables history"
  "16.3|"
  "16.7|"
  "16.11|"
  "17.1|large ci_pipeline_messages table"
  "17.3|"
  "17.5|"
  "17.8|"
  "17.11|"
  "18.2|"
  "18.5|"
  "18.8|"
  "18.11|"
  "19.2|"
  "19.5|"
  "19.8|"
  "19.11|"
)

# Minimum PostgreSQL per major: https://docs.gitlab.com/install/requirements/
pg_min() {
  case "$1" in
    16) echo "13.6" ;;
    17) echo "14.14" ;;
    18) echo "16.5" ;;
    19) echo "17" ;;
  esac
}

# Comparable number from major.minor; the patch level never adds or removes a stop.
num() {
  local major minor
  IFS=. read -r major minor _ <<<"$1"
  echo $((10#$major * 1000 + 10#$minor))
}

from=$(num "$1")
to=$(num "$2")

if [ "$from" -lt 15000 ]; then
  echo "Stops before 15.0 are not in this list. Plan the path to 15.0 with:" >&2
  echo "  https://gitlab-com.gitlab.io/support/toolbox/upgrade-path/" >&2
  exit 1
fi
if [ "$to" -ge 20000 ]; then
  echo "Targets after 19.x are not in this list yet. Update the stops from the docs first." >&2
  exit 1
fi
if [ "$to" -lt "$from" ]; then
  echo "Target $2 is older than current $1. Downgrades are not supported." >&2
  exit 1
fi

major=$((from / 1000))
hop=0

emit() {
  # emit <major.minor> <note>
  local next_major="${1%%.*}"
  if [ "$next_major" -gt "$major" ]; then
    # Majors cannot be skipped, but list every gate in case the stops ever allow it.
    while [ "$major" -lt "$next_major" ]; do
      major=$((major + 1))
      echo "      gate: PostgreSQL $(pg_min "$major") or newer before GitLab ${major}.0"
    done
  fi
  hop=$((hop + 1))
  printf '%3d.  %s (latest patch)%s\n' "$hop" "$1" "${2:+  [$2]}"
}

echo "Path from $1 to $2:"
last=$from
for entry in "${stops[@]}"; do
  version="${entry%%|*}"
  condition="${entry#*|}"
  n=$(num "$version")
  if [ "$n" -gt "$from" ] && [ "$n" -le "$to" ]; then
    emit "$version" "${condition:+only if: $condition}"
    last=$n
  fi
done
if [ "$to" -gt "$last" ]; then
  emit "$((to / 1000)).$((to % 1000))" "target"
fi
[ "$hop" -gt 0 ] || echo "  No minor upgrade needed; install the latest patch of $2."
echo "Finish all background migrations at every stop before the next hop."

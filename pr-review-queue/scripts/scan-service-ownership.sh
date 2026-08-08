#!/usr/bin/env bash
#
# Grep-level pre-check for the recurring service-ownership Mountain on a PR.
#
# Flags CANDIDATES, not verdicts. Every hit needs a human to confirm. The point
# is to stop the same architectural review being re-derived by hand each time.
#
# Checks:
#   1. New Mongoose usage (connectDB / @cheehoo/models) in a Studio API route
#   2. Any ADDITION to the eslint mongoose-api-baseline.json
#   3. Hand-edits to generated CheehooData types, and dropped OpenAPI paths
#
# Usage:
#   ./scan-service-ownership.sh <pr-number> [owner/repo]
#
# Exit codes:
#   0  no flags
#   1  one or more flags raised
#   2  could not read the PR

set -uo pipefail

PR="${1:-}"
REPO="${2:-CheehooLabs/cheehooStudio}"

if [ -z "$PR" ]; then
  echo "usage: $0 <pr-number> [owner/repo]" >&2
  exit 2
fi

command -v gh >/dev/null 2>&1 || { echo "gh CLI is required" >&2; exit 2; }

diff=$(gh pr diff "$PR" -R "$REPO" 2>/dev/null)
if [ -z "$diff" ]; then
  echo "could not read diff for $REPO#$PR" >&2
  exit 2
fi

flags=0
note() { flags=$(( flags + 1 )); printf '\n⚠️  %s\n' "$1"; }

# ---------------------------------------------------------------------------
# 1. New Mongoose in a Studio API route
# ---------------------------------------------------------------------------
# Walk the diff tracking the current file, and only consider ADDED lines (+)
# inside a route.ts under apps/studio/src/app/api/.
route_hits=$(printf '%s' "$diff" | awk '
  /^\+\+\+ b\// { file = substr($0, 7); next }
  /^\+/ && file ~ /^apps\/studio\/src\/app\/api\/.*route\.tsx?$/ {
    if ($0 ~ /connectDB|@cheehoo\/models|from "mongoose"|require\("mongoose"\)/) {
      print file
    }
  }
' | sort -u)

if [ -n "$route_hits" ]; then
  note "New Mongoose usage in Studio API route(s) — CheehooData should own this:"
  printf '%s\n' "$route_hits" | sed 's/^/      /'
  echo "      → convention: Studio is a thin callCheehooDataAPI client."
  echo "      → exceptions are waitlist (pre-auth) and /admin/assets only."
fi

# ---------------------------------------------------------------------------
# 2. Baseline growth — the loudest signal
# ---------------------------------------------------------------------------
baseline_adds=$(printf '%s' "$diff" | awk '
  /^\+\+\+ b\// { file = substr($0, 7); next }
  /^\+/ && file ~ /mongoose-api-baseline\.json$/ && $0 ~ /"apps\// { print $0 }
' | sed 's/^+[[:space:]]*//')

if [ -n "$baseline_adds" ]; then
  note "Entries ADDED to mongoose-api-baseline.json — the baseline exists to shrink:"
  printf '%s\n' "$baseline_adds" | sed 's/^/      /'
  echo "      → apps/model-scripts is exempt; new product routes are not."
fi

# ---------------------------------------------------------------------------
# 3. Generated types: hand-edits and dropped paths
# ---------------------------------------------------------------------------
gen_touched=$(printf '%s' "$diff" | grep -E '^\+\+\+ b/.*lib/cheehooData/generated/.*\.d\.ts' \
  | sed 's|^+++ b/||' | sort -u)

if [ -n "$gen_touched" ]; then
  dropped=$(printf '%s' "$diff" | awk '
    /^\+\+\+ b\// { file = substr($0, 7); next }
    /^-/ && file ~ /lib\/cheehooData\/generated\/.*\.d\.ts$/ && $0 ~ /"\/api\// { print $0 }
  ' | sed 's/^-[[:space:]]*//' | head -20)

  if [ -n "$dropped" ]; then
    note "Generated schema DROPPED API paths — likely a partial OpenAPI export:"
    printf '%s\n' "$dropped" | sed 's/^/      /'
    echo "      → re-export from the FULL internal_app; a correct regen only adds paths."
    echo "      → if the removal was intentional, say so in the PR."
  else
    note "Generated CheehooData types touched — confirm regenerated, never hand-edited:"
    printf '%s\n' "$gen_touched" | sed 's/^/      /'
  fi
fi

# ---------------------------------------------------------------------------
echo
if [ "$flags" -eq 0 ]; then
  echo "✅ no service-ownership flags on $REPO#$PR"
  exit 0
fi

echo "── $flags flag(s) on $REPO#$PR. Candidates only — confirm before commenting."
echo
echo "If confirmed, the reusable verdict is:"
echo '  ⛰️ Mountain — CheehooData should own the data + expose APIs;'
echo '  Studio is a thin callCheehooDataAPI client.'
echo
echo "Recovery: migration-first — pause the Studio PR as UI-only, build the"
echo "CheehooData backend, re-point. CheehooData merges and deploys first."
exit 1

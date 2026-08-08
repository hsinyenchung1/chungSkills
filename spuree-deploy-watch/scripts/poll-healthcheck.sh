#!/usr/bin/env bash
#
# Poll a Spuree healthcheck until the ECS fleet converges on a single buildSha.
#
# During a rolling update the load balancer serves a mixed fleet, so one read
# proves nothing. Convergence = STREAK_TARGET consecutive reads reporting the
# same buildSha with every dependent service healthy.
#
# Usage:
#   ./poll-healthcheck.sh [url]
#   EXPECTED_SHA=abc123 ./poll-healthcheck.sh
#
# Env:
#   EXPECTED_SHA   Require this exact sha (default: accept whatever stabilises)
#   STREAK_TARGET  Consecutive matching reads required   (default 8)
#   INTERVAL       Seconds between reads                 (default 15)
#   TIMEOUT        Seconds before giving up              (default 1500 = 25m)
#
# Exit codes:
#   0  converged
#   1  timed out without converging
#   2  hard failure (misconfigured task / URL unreachable throughout)

set -uo pipefail

URL="${1:-https://studio.spuree.com/api/healthcheck}"
EXPECTED_SHA="${EXPECTED_SHA:-}"
STREAK_TARGET="${STREAK_TARGET:-8}"
INTERVAL="${INTERVAL:-15}"
TIMEOUT="${TIMEOUT:-1500}"

case "$URL" in
  *://spuree.com*|*://www.spuree.com*)
    echo "refusing: $URL is the marketing apex, not the app healthcheck." >&2
    echo "use https://studio.spuree.com/api/healthcheck" >&2
    exit 2
    ;;
esac

command -v jq >/dev/null 2>&1 || { echo "jq is required" >&2; exit 2; }

started=$(date +%s)
deadline=$(( started + TIMEOUT ))
streak=0
last_sha=""
reads=0
misconfigured=0

printf 'polling %s\n' "$URL"
printf 'need %s consecutive healthy reads on one buildSha (timeout %ss)\n\n' \
  "$STREAK_TARGET" "$TIMEOUT"

while [ "$(date +%s)" -lt "$deadline" ]; do
  body=$(curl -fsS --max-time 10 -H 'Cache-Control: no-cache' "$URL" 2>/dev/null)
  rc=$?
  reads=$(( reads + 1 ))
  now=$(( $(date +%s) - started ))

  if [ $rc -ne 0 ] || [ -z "$body" ]; then
    streak=0
    printf '[%4ss] unreachable (curl rc=%s) — streak reset\n' "$now" "$rc"
    sleep "$INTERVAL"
    continue
  fi

  status=$(printf '%s' "$body" | jq -r '.status // "unknown"')
  sha=$(printf '%s' "$body" | jq -r '.buildSha // "unknown"')
  unhealthy=$(printf '%s' "$body" \
    | jq -r '[.services[]? | select(.health != "ok") | .name] | join(",")')

  if [ "$status" = "misconfigured" ]; then
    misconfigured=$(( misconfigured + 1 ))
    streak=0
    printf '[%4ss] MISCONFIGURED task (STUDIO_SITE invalid) — streak reset\n' "$now"
    if [ "$misconfigured" -ge 3 ]; then
      echo
      echo "FAIL: repeated 'misconfigured' responses. This is a real deploy failure," >&2
      echo "not a rollout artifact. Check STUDIO_SITE on the prod task definition." >&2
      exit 2
    fi
    sleep "$INTERVAL"
    continue
  fi

  if [ -n "$unhealthy" ]; then
    streak=0
    printf '[%4ss] sha=%s services degraded: %s — streak reset\n' \
      "$now" "${sha:0:12}" "$unhealthy"
    sleep "$INTERVAL"
    continue
  fi

  if [ -n "$EXPECTED_SHA" ] && [ "$sha" != "$EXPECTED_SHA" ]; then
    streak=0
    printf '[%4ss] sha=%s (want %s) — old task still serving\n' \
      "$now" "${sha:0:12}" "${EXPECTED_SHA:0:12}"
    sleep "$INTERVAL"
    continue
  fi

  if [ "$sha" = "$last_sha" ]; then
    streak=$(( streak + 1 ))
  else
    [ -n "$last_sha" ] && printf '[%4ss] sha changed %s -> %s — mixed fleet, streak reset\n' \
      "$now" "${last_sha:0:12}" "${sha:0:12}"
    streak=1
    last_sha="$sha"
  fi

  printf '[%4ss] sha=%s healthy  streak %s/%s\n' \
    "$now" "${sha:0:12}" "$streak" "$STREAK_TARGET"

  if [ "$streak" -ge "$STREAK_TARGET" ]; then
    echo
    printf 'CONVERGED on %s after %ss (%s reads)\n' "$sha" "$now" "$reads"
    if [ "$sha" = "unknown" ]; then
      echo
      echo "WARNING: buildSha is 'unknown' — the Docker BUILD_SHA build-arg was not" >&2
      echo "supplied. Convergence on 'unknown' does not prove the new build is live." >&2
      exit 1
    fi
    exit 0
  fi

  sleep "$INTERVAL"
done

echo
printf 'TIMEOUT after %ss (%s reads). Last sha seen: %s, streak %s/%s.\n' \
  "$TIMEOUT" "$reads" "${last_sha:-none}" "$streak" "$STREAK_TARGET" >&2
echo "The fleet did not settle. Do not report this as deployed." >&2
exit 1

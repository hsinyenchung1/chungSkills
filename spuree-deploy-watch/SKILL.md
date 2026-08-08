---
name: spuree-deploy-watch
description: Dispatch and watch a Spuree production deploy end-to-end — cut tag does not deploy, so trigger CheehooInfra manually, ignore the known-red render-service placeholder, and poll the healthcheck until the ECS fleet converges on one buildSha
---

# Spuree Deploy Watch

## Overview

Cutting a `prod-x.x.x` tag **does not deploy production.** Every visible signal
goes green while prod keeps serving the old build indefinitely. This skill owns
the gap: dispatch the real deploy, ignore the one failure that is always false,
and poll until the fleet actually converges.

Use this skill when asked to:

- Deploy or promote Spuree to production
- Check whether a prod deploy actually landed
- Explain why prod is still serving an old build after a release

This is a long-running, mostly-unattended job. Confirm the dispatch with the
user, then run the convergence poll to completion and report the result — do
not ask for input during the poll.

## Rules

- **Ask before dispatching.** The dispatch is state-changing and hits production.
  Confirm the tag and environment with the user first, in one message.
- **Never judge the infra run by its conclusion.** It reports `failure` on
  successful deploys. See "Red herring 1".
- **Never poll the apex domain.** `spuree.com` is the marketing site.
- **One healthcheck read proves nothing.** Require a streak (below).
- Report the real outcome. If convergence times out, say so with the observed
  SHAs — do not round up to "deployed".

## Step 1 — Preflight

Confirm the release tag exists and the bot config commit has landed:

```bash
gh release view prod-<x.x.x> -R CheehooLabs/cheehooStudio --json tagName,publishedAt
gh api repos/CheehooLabs/CheehooInfra/contents/application/studio/prod.json \
  --jq '.content' | base64 -d | grep -i imageTag
```

If `imageTag` does not yet show the new build, `cheehoocicd[bot]` has not
committed it. Wait for that before dispatching — dispatching early deploys the
previous tag.

## Step 2 — Dispatch the real deploy

The `push` trigger on `trigger-deploy-infra` filters to `dev.json`, `stage.json`,
and `pr-*.json` with an inline comment reading *"production are excluded"*, so a
prod config commit never auto-deploys. Prod deploys are manual by design.

Confirm with the user, then:

```bash
gh workflow run trigger-deploy-infra.yaml \
  -R CheehooLabs/CheehooInfra --ref main -f environment=prod
```

## Step 3 — Watch the run, ignoring the known-red

```bash
gh run list -R CheehooLabs/CheehooInfra --workflow=trigger-deploy-infra.yaml -L 1
gh run watch <run-id> -R CheehooLabs/CheehooInfra
```

### Red herring 1 — the run always reports `failure`

Post-deploy verification fails on `application/render-service/prod.json`, which
still declares the bootstrap placeholder `REPLACE_AFTER_FIRST_BUILD`. Observed
on the 2026-08-03 and 2026-08-04 promotes, and on every promote since.

Judge the promote by the **per-service lines** in the log, not the conclusion:

```
verify-deploy: OK — N service(s) for <svc>/prod are on one verified tag ...
```

A promote is good when every service except `render-service` prints that line
and the healthcheck converges. Fixing the render-service placeholder would stop
this masking a real failure — worth a ticket, it is a live risk.

### Red herring 2 — "Promote to Production" cannot help here

That workflow compares dev vs prod `imageTag`s and skips any service where they
already match. The bot commit has already made them match, so it emits a no-op
promote PR. It is not the deploy path once the bot has run.

## Step 4 — Poll until the fleet converges

During an ECS rolling update the load balancer serves a mixed fleet. On
2026-08-04, dev returned 7 new / 5 old across 12 requests mid-rollout. A single
lucky read is meaningless.

```bash
./scripts/poll-healthcheck.sh https://studio.spuree.com/api/healthcheck
```

Convergence means a streak of consecutive reads with an identical `buildSha`
and all `services[].health == "ok"`. Observed convergence times on 2026-08-04:
dev ~12 min, prod ~13 min. The script defaults to a 25-minute ceiling.

Pin the expected SHA when you know it:

```bash
EXPECTED_SHA=<sha> ./scripts/poll-healthcheck.sh
```

### Healthcheck response shape

```json
{
  "status": "ok",
  "timestamp": "2026-08-08T00:00:00.000Z",
  "buildSha": "<commit sha, or 'unknown' when the build-arg was not supplied>",
  "site": "<site id>",
  "brandProfile": "<deprecated alias of site>",
  "services": [
    { "name": "modelService", "health": "ok", "statusCode": 200 },
    { "name": "dataService",  "health": "ok", "statusCode": 200 }
  ]
}
```

A `503` with `status: "misconfigured"` means `STUDIO_SITE` (or legacy
`STUDIO_BRAND_PROFILE`) is invalid on that task. That is a real failure —
surface it immediately rather than continuing to poll.

`buildSha: "unknown"` means the Docker build-arg was not supplied. Convergence
on `"unknown"` is not proof of anything; flag it instead of reporting success.

## Step 5 — Report

Notify the user with:

- Dispatched tag and run URL
- Which services printed `verify-deploy: OK`
- Whether `render-service` was the only failure (expected) or there were others
- Converged `buildSha`, the streak length, and elapsed time
- Anything that timed out, with the SHAs actually observed

## Environments

| Environment | Healthcheck URL |
| --- | --- |
| Production | `https://studio.spuree.com/api/healthcheck` |
| Dev | `https://dev.spuree.com/api/healthcheck` |

Never `https://spuree.com` — that is the marketing site and will not report a
`buildSha`.

## Related

- Rollback and cadence: `docs/deployment/release-verification-process.md` in
  the cheehooStudio repo
- The Mon/Wed→Tue/Thu clock around this deploy: the **release-cadence** skill

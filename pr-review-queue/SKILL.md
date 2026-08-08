---
name: pr-review-queue
description: Morning digest of GitHub PRs blocked on Steven's review across Cheehoo repos, pre-triaged with the Feedback Ladder and auto-flagged for the recurring service-ownership Mountain (new backend domains belong in CheehooData, not Studio Mongoose)
---

# PR Review Queue

## Overview

`hsinyenchung` is a required reviewer on effectively every PR, which makes the
review queue a standing bottleneck. Most of the cost is not the reading — it is
re-deriving the same architectural verdict over and over. One verdict in
particular has been issued at least three times (ENG-4971 / PR #1689, again on
PR #2022, and on PR reviews since): **new product-domain backend surface
belongs in CheehooData, not Studio-side Mongoose.**

This skill produces a morning digest of what is blocked on you, ordered by how
much of your judgment each PR actually needs, with the mechanical checks
already run.

Use this skill when asked to:

- Show what PRs are waiting on review
- Triage the review queue / produce a morning digest
- Pre-check a specific PR for the service-ownership violation

## Rules

- **Read-only.** Never approve, request changes, comment, or merge. This skill
  reports; the human reviews.
- Flags are **candidates, not verdicts.** The scan is a grep-level heuristic and
  will produce false positives. Say "worth checking" — never "this PR is wrong".
- Always name the Feedback Ladder level with the reasoning, so the digest can be
  pasted into a review with minimal editing.
- Do not re-flag a PR the user has already dismissed this cycle.

## Building the digest

```bash
# PRs awaiting your review across the org
gh search prs --review-requested=@me --state=open --json repository,number,title,author,updatedAt

# and the ones you already touched that have new pushes
gh search prs --reviewed-by=@me --state=open --json repository,number,title,updatedAt
```

Required reviewers on this repo are `cades-cheehoo` and `hsinyenchung`, so a PR
missing only the other reviewer is not blocked on you — sort those down.

Order the digest by:

1. Anything the service-ownership scan flagged (architectural, expensive to fix late)
2. PRs blocking the current release cycle (cross-check the **release-cadence** skill)
3. Oldest un-reviewed
4. Re-reviews with new commits since your last pass

## The recurring Mountain — service ownership

Run before reading the diff:

```bash
./scripts/scan-service-ownership.sh <pr-number> [repo]
```

It checks three things, all of which have burned real PRs:

**1. New Mongoose in a new API route.** New or modified
`apps/studio/src/app/api/**/route.ts` that calls `connectDB` or imports from
`@cheehoo/models`. The convention: CheehooData owns the data and exposes APIs;
Studio is a thin `callCheehooDataAPI` client.

The trap is that the wrong pattern is *abundantly available to copy* — the
ESLint baseline (`libs/eslint-plugin-cheehoo-studio/mongoose-api-baseline.json`)
currently grandfathers **225 routes**. Pattern-matching against `waitlist` or
`/admin/assets` is exactly the mistake: those are narrow exceptions (pre-auth
marketing capture, and an internal admin override tool), not templates.

**2. Baseline growth.** Any *addition* to `mongoose-api-baseline.json` is the
loudest possible signal. The baseline exists to shrink. `apps/model-scripts` is
genuinely exempt; new product routes are not.

**3. Hand-edited generated types.** Direct edits to
`apps/studio/src/lib/cheehooData/generated/*.d.ts`. These must be regenerated
from a full OpenAPI export, never edited. A removed `"/api/...` path in the diff
means someone regenerated from a partially-mounted export and silently deleted
unrelated API surface.

### The verdict to reuse

> ⛰️ Mountain — CheehooData should own the data + expose APIs; Studio is a thin
> `callCheehooDataAPI` client.

### The established recovery

Do not ask for a rewrite in place. The move that has worked before is
**migration-first**: pause the Studio PR as UI-only, build the CheehooData
backend (mirroring `cheehoodata/notifications/` — PyMongo-async, `documents/`
model ported 1:1, camelCase DTOs with `response_model`, Postman contract file),
then re-point Studio at it. Note the deploy order in the PR: **CheehooData
merges and deploys first.**

Studio legitimately keeps: UI, org-flag *writes* (`appConfig` is Studio-owned),
model-scripts, e2e Mongo assertions, and any Mongoose model documented as
"e2e + shared enums only".

## Feedback Ladder

Tag every finding. Blocking status is the whole point of the ladder.

| Level | Meaning |
| --- | --- |
| ⛰️ **Mountain** | Blocking, immediate action — security, data loss, architecture |
| 🧗‍♀️ **Boulder** | Blocking — wrong behavior, wrong collection, broken contract |
| **Pebble** | Address soon after merge |
| **Sand** / **Dust** | Nice to have |

Mountain and Boulder must be fixed before merge. Pebble should not block.

## Standing checklist

Beyond the auto-scan, the repo's review checklist:

- Follows project conventions
- No hardcoded secrets or sensitive data
- Proper error handling (no silent failures)
- Tests cover new functionality
- Performance and security implications considered
- Docs updated
- Studio/CheehooData API changes follow the API change workflow
- Authorization: server-side gate present, not just UI hiding, with tests for
  both allowed and denied roles

## Digest format

```
## Review queue — <date>

### Needs your architecture call (1)
- CheehooLabs/cheehooStudio#2131 — "feat(billing): usage endpoint"  @author, 2d
  ⚠️ scan: new connectDB in apps/studio/src/app/api/billing/usage/route.ts
  ⚠️ scan: +1 entry added to mongoose-api-baseline.json
  → likely ⛰️ Mountain (service ownership). Suggested: migration-first.

### Straightforward (3)
- ...#2129 — "chore: bump deps"  @author, 1d — no flags

### Waiting on cades, not you (2)
- ...
```

## Related

- `docs/processes/code-review.md` and `docs/processes/feedback-ladder.md` in cheehooStudio
- `apps/studio/AGENTS.md` § Service Ownership — the authoritative rule and the
  single circumstance in which a baseline entry may be added
- `cto-pr-review` skill (cheehooStudio) — the deep, at-the-desk review this digest feeds

---
name: release-cadence
description: The Spuree release clock — Mon/Wed dev tags and Tue/Thu prod promotes across a PST/Taiwan handoff; nudge the release manager at the right hour in the right timezone, draft the Slack messages, and never post them directly
---

# Release Cadence

## Overview

Spuree ships on a fixed two-beat rhythm: **dev tag Mon/Wed, prod promote
Tue/Thu**, with a ~24h verification window in between so both PST and Taiwan
get a full workday on their own PRs. Deploys land at 5:45 PM PST because that
is the natural handoff — the US day ending, the Taiwan day starting, both teams
awake, rollback ownership transferring cleanly.

This skill is the **clock**, not the executor. Cutting tags, creating Linear
issues, and rendering templates already belong to the `create-release-ticket`
skill in the cheehooStudio repo. What has no owner is the part that happens
away from the keyboard: knowing that it is 5:40 PM PST on a Monday and the
dev tag has not been cut yet.

Use this skill when asked to:

- Track where the current release cycle is
- Get reminded what is due next, and when
- Draft (never send) a release Slack message
- Work out what a given PST time is in Taiwan for this process

## Rules

- **Never post to Slack.** Every message is produced as a **draft** for
  @hsinyenchung to review and send. This is a hard rule inherited from
  `create-release-ticket`.
- **Never cut a tag or merge a promotion PR autonomously.** Nudge; do not act.
- Times are anchored to **PST** with the Taiwan (UTC+8) equivalent always shown
  alongside. Never state one without the other.
- The release manager is **@hsinyenchung**. Nudges go to them, not the channel.
- If a beat has already been done, say so and stay quiet — a duplicate nudge on
  a completed step is worse than no nudge.

## The clock

Cycle A starts Monday, cycle B starts Wednesday. Both run identically, offset
by two days.

| PST | Taiwan | Who | What is due |
| --- | --- | --- | --- |
| **Mon/Wed 5:45 PM** | Tue/Thu 8:45 AM | Release manager | Cut dev tag + deploy, run `release-prs`, create Linear release issues |
| **Mon/Wed 6:00 PM** | Tue/Thu 9:00 AM | Release manager | Post Slack verification message — window opens |
| overnight → next day | Tue/Thu workday | Taiwan team | Verify their own PRs on dev |
| **Tue/Thu 9:00 AM – 5:30 PM** | late evening | US team | Verify their own PRs on dev |
| **Tue/Thu 5:45 PM** | Wed/Fri 8:45 AM | Release manager | Go/no-go from the thread, then create + review + merge the Infra promotion PR |
| **Tue/Thu 6:30 PM** | Wed/Fri 9:30 AM | Whole team | Eng sync. Prod verification starts — authors verify, on-call watches |
| Tue/Thu 7:30 PM onward | Wed/Fri workday | Taiwan on-call | Watch prod dashboards; Taiwan owns rollback monitoring while fresh |

Note the asymmetry that makes this worth automating: the person who must act at
**5:45 PM PST** is ending their day, and the people who pick it up are starting
theirs eleven hours away. Both ends of every handoff are easy to miss.

## Nudge windows

Fire a nudge to @hsinyenchung, then verify whether the step is already done
before repeating.

| Nudge at (PST) | Message |
| --- | --- |
| Mon/Wed 5:30 PM | "Dev tag due in 15 min. Taiwan starts in 3h15m." |
| Mon/Wed 6:15 PM | "Verification window should be open — Slack message posted?" |
| Tue/Thu 4:30 PM | "Go/no-go in ~75 min. Unverified PRs still in thread?" |
| Tue/Thu 5:30 PM | "Promotion PR due in 15 min." |
| Tue/Thu 6:20 PM | "Eng sync in 10. Prod verification starts after." |

Before each nudge, check state cheaply:

```bash
# has the dev tag been cut today?
gh release list -R CheehooLabs/cheehooStudio -L 5

# is there an open promotion PR on infra?
gh pr list -R CheehooLabs/CheehooInfra --search "promote in:title" --state open
```

## Cutting the release (delegate)

The actual work belongs elsewhere. Point at it rather than reimplementing:

```
release-prs <dev|prod> --to=<tag> [--repo=<studio|cheehoodata|cheehooasync>] [--from=<tag>]
```

Lives at `apps/cli/source/commands/release-prs/` in cheehooStudio.
`--repo=infra` and `--repo=shuttle` are **not supported** — those release
issues are still created by hand.

Use `<channel>-current` as `--from` for the latest, e.g.
`release-prs dev --from=prod-current --to=dev-0.0.411`.

Linear release issues are parented under the umbrella **Releases** epic
[ENG-4898](https://linear.app/cheehoo-labs-inc/issue/ENG-4898), one issue per
service-release.

## Slack drafts

Render from the checked-in templates so wording never drifts. All live in
`docs/deployment/release-templates/` in cheehooStudio:

| Template | When |
| --- | --- |
| `slack-verification-message.md` | Dev verification, posted in `#spuree-eng` the evening before the promote |
| `slack-tag-update-message.md` | Mid-cycle, when a new dev tag is cut during an open window (supersede / delta variants) |
| `slack-prod-verification-message.md` | Reply in the same thread immediately after the prod deploy |
| `linear-issue-body.md` | Body of each `<Service> · Release <tag>` issue |

Render PR authors as real Slack `@`-mentions, not plain text — the
`release-cycle` CLI handles this. Produce the draft and hand it over. Do not
send it.

## The prod promote is not automatic

Merging the promotion PR does **not** by itself put the build on ECS. The prod
deploy requires a manual CheehooInfra dispatch, and the run that performs it
reports `failure` even when it succeeds. That whole problem belongs to the
**spuree-deploy-watch** skill — hand off to it at the Tue/Thu 5:45 PM beat
rather than duplicating the logic here.

## Related

- `docs/deployment/release-verification-process.md` — the source of truth for
  this cadence. If it changes, this skill is stale.
- `create-release-ticket` skill (cheehooStudio) — cuts tickets and renders templates
- **spuree-deploy-watch** skill — the actual prod deploy and convergence poll

# ChungSkills

Agent skills for the parts of running Spuree that happen **away from the
keyboard** — dispatching and watching deploys, keeping the release clock across
a PST/Taiwan handoff, and triaging the review queue before you open a laptop.

These follow the [Agent Skills](https://agentskills.io/specification) standard
(`SKILL.md` + YAML frontmatter), so they load in OpenClaw, Claude Code, Codex,
Cursor, and the other ~40 tools that adopted the spec.

## Why these three, and not more

The filter for this repo is: **does it benefit from running while you are
asleep or in a meeting?** Deep, at-the-desk work stays in `.claude/skills/` in
the cheehooStudio repo — `cto-pr-review` and `implement-feature` want your
attention and should keep it. Everything here waits, polls, or nudges.

| Skill | Job | Acts on its own? |
| --- | --- | --- |
| [spuree-deploy-watch](./spuree-deploy-watch/SKILL.md) | Dispatch the prod deploy the tag doesn't trigger, ignore the always-red run, poll until the fleet converges | Asks before dispatch, then polls unattended |
| [release-cadence](./release-cadence/SKILL.md) | The Mon/Wed → Tue/Thu clock; nudge at the right hour in the right timezone, draft Slack | Never — nudges and drafts only |
| [pr-review-queue](./pr-review-queue/SKILL.md) | Morning digest of what's blocked on you, with the recurring service-ownership Mountain pre-flagged | Never — read-only |

## Install

**OpenClaw**

```bash
openclaw skills install ./spuree-deploy-watch
openclaw skills install ./release-cadence
openclaw skills install ./pr-review-queue
```

Or from git once this is pushed:

```bash
openclaw skills install git:CheehooLabs/ChungSkills
```

**Claude Code** — symlink or copy into `~/.claude/skills/`, or add the repo as
a plugin marketplace.

## Requirements

- `gh` CLI, authenticated with access to `CheehooLabs/cheehooStudio` and
  `CheehooLabs/CheehooInfra`
- `jq`
- `bash`

## Before you add a fourth skill

Two constraints that apply to anything in this repo:

1. **Sesame IP requires self-hosted models.** The legal agreement mandates
   self-hosted open-source models for all Sesame Street IP processing. OpenClaw
   routes to cloud models by default. Any skill that could touch Sesame assets
   must pin its model routing explicitly.
2. **Third-party skills run next to your API keys.** ClawHub has security
   scanning and trust envelopes, but read the `SKILL.md` before installing
   anything on a box that holds Spuree credentials.

## Related

- [CheehooLabs/SpureeSkills](https://github.com/CheehooLabs/SpureeSkills) — the
  agent-facing Spuree API skills (projects, folders, files, comments)

---
name: check-logs
description: Audits the overall health of a production app by correlating CleverCloud logs, Messenger state and every open Sentry issue, then triages them. Use when checking on prod as a whole, triaging Sentry in bulk, or chasing down noise in the logs. One precise bug or Sentry issue to fix is diagnosing-bugs.
---

# Check prod logs

Pull the signals, correlate them against the current code, triage. This is the audit of
production as a whole; one precise bug or Sentry issue to fix goes to `/diagnosing-bugs`,
and each real bug this audit finds goes there too.

The window differs by source, because they do not keep their data for the same time.
CleverCloud retains logs for 7 days, so `--since 7d` is the ceiling and asking for more
returns 7 days plus the illusion of a wider audit. Sentry keeps its issues far longer:
take the widest window it will give you.

## Where the signals live

### CleverCloud, Sentry, Messenger

clever-tools ≥ 5.0. Both commands stream by default: `--before` bounds the range and
gives a finite tail.

```bash
clever logs --alias <ALIAS> --since <PERIOD> --before 30s
```

Read the access logs as JSON, never by column position. Since 5.0 they also carry TCP and
SSH connections, which have no `http` field:

```bash
clever accesslogs --alias <ALIAS> --since <PERIOD> --before 30s -F json \
  | jq -r '.[] | select(.http) | "\(.http.response.statusCode) \(.http.request.method) \(.http.request.path)"' \
  | sort | uniq -c | sort -rn
```

Messenger state, read in the production database through `/prod-sql`: read-only `psql` on
the instance, the SQL in a file. Never a `DATABASE_URL` copied out of `clever env` into a
local client, which puts the production credentials in a terminal and a shell history, and
never `dbal:run-sql`, whose least typo is logged CRITICAL and lands in Sentry as an
incident of its own. Without that private skill, the project's documented read-only script
does the same.

```sql
SELECT message_type, failure_type, COUNT(*) AS n, MAX(received_at) AS last
FROM processed_messages
WHERE failure_type IS NOT NULL AND received_at > NOW() - INTERVAL '<PERIOD>'
GROUP BY 1,2 ORDER BY n DESC;
```

`processed_messages` comes from the monitor bundle the guidelines prescribe. A project
without it only has the `failed` transport, which keeps the final failures and no history:
count them per queue, then read them with
`clever ssh --alias <ALIAS> --command 'cd "$APP_HOME" && php bin/console messenger:failed:show'`,
as `/prod-sql` runs a console command: without `--command`, the shell has no environment.

```sql
SELECT queue_name, COUNT(*) AS n, MAX(created_at) AS last
FROM messenger_messages GROUP BY 1;
```

The missing bundle is itself a finding for `/gap-code`.

A cron with no success within its period is a finding even with no failure row: a fatal
error (memory) kills the worker before the monitor writes anything. Compare each scheduled
task with its last successful run (`MAX(finished_at) WHERE failure_type IS NULL`).

Sentry issues come from its MCP.

### Vercel and Convex

`npx convex logs` follows a deployment, `npx convex dashboard` opens it. Vercel keeps its
own runtime logs per deployment.

Nothing else here is documented yet, because nothing else has been run yet. The first
audit on this host records what worked.

### A static site with no backend

There is nothing to audit. Say so rather than producing a report out of Vercel's
request logs.

## Correlate before judging

Cross each signal with the code as it stands now:

- a Sentry culprit file → `git log -- <file>`: a fix may already have landed since the
  last event
- a 500 endpoint in the access logs → find the controller, form a hypothesis
- a Messenger failure → the same error should appear in Sentry; if it does not, the
  logging is the finding

## Triage

| Pattern | Decision |
|---|---|
| 404 on stale JS bundles after a deploy | **Ignore** in `sentry.yaml`: users on cached HTML, not a bug |
| 404 on entities that no longer exist | **Ignore**, same family: a legitimate 404 belongs in access logs, not Sentry |
| 422 with a message | **Keep**: validation doing its job, but an empty message is a real bug |
| Upstream 5xx with retry already configured | **Resolve**: Sentry reopens on regression, which is the safety net |
| Real bug, few events, code path clearly wrong | **Fix**, commit referencing the issue id so Sentry auto-resolves on deploy |
| Nothing seen for more than 14 days | **Bulk resolve**, same safety net |

**Resolve without asking** an issue the audit explained (fixed and deployed, upstream
flake, nothing for 14 days), with a comment giving the reason: Sentry reopens it on
regression. Ignoring, archiving or filtering hides the next events, and waits for the
user's go. When fixing: `/quality`, push, wait for the deploy, then resolve. Resolving
first loses the issue if the fix does not hold.

## Gotchas worth knowing

- **An empty-message exception in Sentry** usually means a resolver's default branch.
  Read the event's `payload` context, the shape of the request body, to see which field
  caused it: frame variables are not sent (`symfony-guidelines.md`, "What an event carries").
  The oversize-upload case is documented in `reactony.md` §3.
- **A Messenger worker exiting in a loop every few seconds**: `--keepalive` against the
  Doctrine connection's `idle_connection_ttl`. Drop `--keepalive`.

## Report

Only what is wrong. Nothing on what is green, and no noise that calls for no decision: an
app with nothing wrong is its name and « rien ». Each finding is a few lines: what,
since when and how many, the cause read in the code, the proposed action.

Group by return on investment, not by volume: mass pollution first, then real bugs,
then what can be resolved (upstream flake, already fixed, stale). Every line carries its
event count and a decision.

**Close the loop.** For each real bug, one question in the report: *which step of the
chain should have caught this, and why did it not?* A 500 on an unvalidated payload
points at `/investigate`; a regression on an untouched page points at a missing spec, so at
`/live-test`; a pattern repeated across files points at `/gap-code`.

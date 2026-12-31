# Writing things down

When something seems worth keeping for later, it goes in the repository, or in the private
notes when it is about where a project stands. Never in the auto-memory: that directory is machine-local, unversioned, invisible to review, and it
goes stale without telling anyone.

| What it is | Where it goes |
|---|---|
| True of this repository: architecture, conventions, a gotcha that cost an hour | its `AGENTS.md`, with `CLAUDE.md` reduced to the single line `@AGENTS.md` |
| Long enough to deserve its own file: a design system, a runbook, an ADR | its `docs/` |
| True on every project, about behaviour or writing | `dev-standards/agent/` |
| Technical, tied to one stack | that stack's file in `dev-standards/` |
| A procedure run on demand | a skill in `dev-standards/skills/` |
| The same, but nobody outside should read it | `dev-standards/local/`, gitignored here and its own private repository: `skills/` for a skill, `agent/` for a rule. `install.sh` links it like the rest. This repository is public: an infrastructure access path, an internal address, anything whose publication is itself the problem, goes here. On a new machine it is cloned there by hand |
| What moves on a project: its state, a decision, who is awaited | the project's folder in the private notes (Obsidian), as `local/agent/obsidian.md` says; the note links to the repository, never the reverse |
| Working state for the feature in progress | `.claude/plan.md`, deleted by `/deploy` |
| Where a project currently stands against its guidelines | nowhere: `/gap-code` measures it |
| A page made to be looked at: a mock-up, a report, a plan to discuss | it is a dated view, never the only copy: what it decides goes to its row above in the same turn |

**The test**: would it survive a fresh clone on another machine? If not, it is in the
wrong place.

**A project's `docs/` never restates a stack rule.** A rule true of every project on the
stack goes in the stack's file, and the project links to it. A project file that
disagrees with a guideline is a defect, not a local exception: fix one or the other,
never leave both standing. Seen: a project doc prescribing Stimulus controllers that the
stack guide forbade, which an agent followed.

**A project's repository never carries** a colleague's first name, what was said in a private
message or where, who holds which account, or how it is paid: the others read it. A choice is
recorded with its reason. Who is awaited for what goes in
Alexandre's private notes.

**An edit to a skill, a guideline or an `AGENTS.md` adds the fewest lines that carry the
rule**: one sentence by default, an example only when the rule reads wrong without it.

**What is not worth writing anywhere**: what the code already says, what git history
already holds, what the tool documents itself, and anything true only of this
conversation.

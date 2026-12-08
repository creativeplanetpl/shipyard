---
name: shipping-plans-with-agents
description: Use when a spec, design, or implementation plan is ready to build and the work will be split across subagents — triage into shipyard or boatyard, planning, plan review, parallel implementation in worktrees, per-task review, branch review, and PR.
---

# Shipping Plans With Agents

Five stages, in order. No skipping, no reordering.

## Stage 0 — triage: shipyard or boatyard

Before anything else, even before stage 1, decide which pipeline the spec gets:

- **Shipyard** (everything below) if the work is **large or hard**: you expect more than five tasks, it crosses more than one module or service, or any part of it leaves open a decision about API shape, data format, security, compatibility, concurrency or migration. Also if the user asked for the strongest models.
- **Boatyard** otherwise. Read `boatyard.md` next to this file; it swaps the cast and keeps every rule here.

When unsure, it is shipyard. An explicit "use shipyard" / "use boatyard" from the user wins. Tell the user the call in one line, with the reason, then go on without waiting.

**Every run is a process with its own folder.** Read `process-layout.md` next to this file. If the run has no process folder yet, open one before stage 1 (it creates SPEC, PLAN, STATUS, DECISIONS, the `INDEX.md` row and the integration worktrees); record the triage call in STATUS.md. From then on every worktree lives in that process's `wt/`, every review is saved to `reviews/`, every brief to `briefs/`, and STATUS.md is updated whenever the stage changes or you stop to wait for the user. A run that stopped is picked up with `/shipyard:resume <process>`.

**Replacing an existing tool starts with a parity inventory, before stage 1.** When the spec rewrites, ports or replaces something that already exists (a panel, a script, a service, a UI), the new one is assumed to do everything the old one did unless the user says otherwise — "a new clean version" or "for the new workflow" does not narrow that. Before the plan is written:

1. Dispatch a read-only agent to build `PARITY.md` in the process folder **from the code**, not from old docs: every button, window, menu action, command, flag and endpoint a user can reach, with `file:line`, and for each a status — `keep` (same behaviour in the new tool), `moves` (to another system, say where), `drop?` (looks dead or obsolete, with the reason). Old inventory documents are hints only; they go stale.
2. Show the user the counts and every `drop?` and `moves` row, and stop until they confirm or correct the scope. Record the answer in DECISIONS.md. Pieces the user names as separate tools stay out.
3. The confirmed PARITY.md is part of the spec: stage 1 maps every `keep` row to a task or to an explicit later wave, and stage 2 and stage 5 reviewers check the plan and the branch against it — a `keep` row with no task is a blocker.

This rule exists because a rewrite once planned only from where the old tool touched an API; about twenty features that never touched the API were silently left out and surfaced only at install time.

## Cast

| Name | Agent | Model | Access |
|---|---|---|---|
| Astra | `astra` | gpt-6-astra, medium | read-only |
| Fable | `fable` | Claude Fable | read-only |
| Luna | `codex` | gpt-6-luna, max | write |
| Opus | `opus-reviewer` | Claude Opus | read-only |
| Sonnet | `sonnet-implementer` | Claude Sonnet 5.5 | write |
| Grok | `grok-implementer` | grok-4.7, xhigh | write |
| Bonsai | `bonsai-implementer` | Ternary-Bonsai-2-27B via `claude-local` (opt-in) | write, edits only |
| Grok | `grok-reviewer` | grok-4.7, xhigh | read-only |
| Mythos | `mythos` | Claude Mythos 5.1 (opt-in) | read-only |

Every review in this pipeline is **adversarial** — Fable, Astra, Grok, Opus and Mythos all hunt for reasons to reject. The gate is blockers, not an empty findings list. `EXECUTE AS-IS` / `MERGE AS-IS` / `APPROVE` mean no blockers, not praise. `grok-reviewer` returns no verdict word at all — its blocker list *is* its verdict, because its verdicts ran lenient while its findings ran sharp. Astra wrote the plan and reviews it again in stage 2, and the branch in stage 5; the fresh dispatch is what keeps that honest — a new subagent, a new `codex exec`, none of the planning context.

**Grok is optional, and the env var is the only switch.** Before stage 2, run `printenv SHIPYARD_NO_GROK`. Any non-empty value (use `1`) turns Grok off for this project, which changes exactly three dispatch sites: stage 2 drops `grok-reviewer` (leaving Fable and a fresh Astra), stage 3 routes ROUTINE tasks to `codex` along with the easy ones (HARD still goes to `sonnet-implementer`), stage 5 drops `grok-reviewer`. Say once, in stage 2, that Grok is disabled; every gate stays as it is. With the var unset, a missing or unauthenticated `grok` is a hard stop exactly like a missing `codex` — report it and wait, don't decide for yourself to run without Grok.

**The local Bonsai tier is opt-in, and the env var is the only switch.** Before stage 2, also run `printenv CLAUDE_LOCAL_AVAILABLE`. Any non-empty value routes stage-3 `TRIVIAL` tasks to `bonsai-implementer`; unset, `TRIVIAL` goes to `codex` with the easy ones. Nothing else changes — Opus still reviews every Bonsai commit. Say once, in stage 2, that the local tier is enabled. With the var set, an unreachable `claude-local` is a hard stop exactly like a missing `codex` — report it and wait.

**Grok first is opt-in, and the env var is the only switch.** Before stage 2, also run `printenv SHIPYARD_GROK_FIRST`. Any non-empty value (use `1`) sends every stage-3 and repair task tagged `TRIVIAL`, `EASY` or `ROUTINE` to `grok-implementer` at `xhigh`, instead of `bonsai-implementer` or `codex`; `HARD` still goes to `sonnet-implementer`, and every review stays as it is. The one exception is Grok's weekly usage at 99% or more (read it from `$SHIPYARD_USAGE_MONITOR/pace` before each wave; without the monitor, a 402 or limit error from `grok`): then tell the user once and route by the default table until Grok is back under 99%. The switch also overrides usage balancing for those tags. Say once, in stage 2, that Grok first is on. `SHIPYARD_NO_GROK` wins over it.

**`SHIPYARD_GROK_FIRST=max` loads Grok as heavily as the gates allow.** It is meant for a user with a large Grok quota, and it does everything `1` does, plus:
- Astra tags a task `HARD` only when it really leaves open a decision about API shape, data format, security, concurrency or migration. Anything else is `ROUTINE`, and you re-tag a borderline `HARD` down before dispatch.
- Every repair (stage 4 and stage 5) that is not `HARD` goes to `grok-implementer` at `xhigh`.
- Recon and extra checks go to `grok-reviewer` at `xhigh`: reading a codebase before the plan, checking a merge, re-running a suspicious gate. These are checks you would otherwise do yourself or give to a Claude model.

What stays as before:
- `HARD` still goes to `sonnet-implementer`.
- Every reviewer seat stays as defined.
- The 99% exception above still applies; read `/pace` before each wave.
- **Above 90%, `max` turns itself off.** When Grok's weekly usage is above 90%, the extras listed above stop and routing works as with `1`: tags are not re-tagged down, and recon goes back to you. Tell the user once, and turn `max` back on when Grok is at 90% or below again, for example after the reset.

Say once, in stage 2, that Grok first is on at `max`.

**The security scan is opt-in, and the env var is the only switch.** Before stage 2, also run `printenv SHIPYARD_SECURITY_SCAN`. Any non-empty value (use `1`) adds `mythos` to stage 5 as one more enabled reviewer: it is dispatched in the same message as the others, its blockers gate the PR like theirs, and it is re-dispatched as a delta on every repair. Nothing else changes. Say once, in stage 2, that the security scan is enabled. With the var set, a `mythos` dispatch that fails because the model is unavailable is a hard stop exactly like a missing `codex` — report it and wait, never open the PR without the scan.

**Usage balancing is opt-in, and the env var is the only switch.** Before stage 2, also run `printenv SHIPYARD_USAGE_MONITOR`. A non-empty value is the URL of the usage monitor (`/shipyard:usage-setup` installs it; normally `http://127.0.0.1:43821`). With it set, unused weekly quota is waste — it is gone at reset — so the aim is to finish each provider's week near 100% without running dry early:

- **Before every wave of dispatches** (stage 2, each stage-3 wave, stage 5 and every repair loop) read `curl -s $SHIPYARD_USAGE_MONITOR/pace` and `/model`. Grok and Codex are read by the monitor itself; record Claude's numbers from the app's usage tool (`get_usage` in Claude Desktop) with `rec.ps1 -ClaudeWeekly <used> -ClaudeReset <iso> -Claude5h <used> -Claude5hReset <iso>` (`%LOCALAPPDATA%\cp-AImonitor\service\rec.ps1`).
- **Record every dispatch** with `rec.ps1 -Task <unique id> -Provider claude|grok|chatgpt -Kind <plan|plan-review|impl-TRIVIAL|impl-EASY|impl-ROUTINE|impl-HARD|task-review|stage5-review|stage5-review-delta|recon> -Phase start`, and `-Phase end` when it returns. Claude-model agents (fable, opus, opus-reviewer, sonnet-*, mythos) are `claude`; `astra` and `codex` are `chatgpt`; the grok agents are `grok`. The monitor reads usage right before a start and right after an end, polls every 5 min while anything runs and every 30 min when idle, and `/model` turns that into the average % each kind of task costs per provider and how many of each still fit before reset (`budget.<provider>.fits`, keeping a 4% reserve for final reviews).
- **Route by urgency within the capability the tag allows.** Urgency is `perHourToUseAll` (what is left ÷ hours to reset). The tag sets the *minimum* model, not the only one: `HARD` stays on `sonnet-implementer`; `ROUTINE` may go to `grok-implementer`, `sonnet-implementer`, or `codex` when the task is fully prescribed; `EASY`/`TRIVIAL` may go to any implementer. Send most work to the provider with the highest urgency whose 5-hour window still has room; a provider whose projection at reset is under ~90% gets implementation work, not only reviews; one about to run dry before its reset gets less. Reviewer seats are never re-routed — the reviewer set of each stage stays as defined above.
- Tell the user the numbers and the split in one or two lines whenever the split changes.

Without the variable, routing is exactly the tag table below.

**A CLI wrapper can stall without telling you.** `astra`, `codex` and both grok agents run a CLI that may hang on a rate limit or die when credits run out, and the wrapper does not always report it. After dispatching any of them in the background, start a background watcher that exits — and so wakes you — when the expected result appears (the review file, a new commit in the worktree) or when no CLI process for that run has existed for 5 minutes (60-minute cap). Match processes by command line, not by name: on Windows the Grok CLI often runs inside WSL, so the live process is `wsl.exe … .grok/bin/grok …` with the worktree path in its arguments, never `grok.exe`; Codex shows as `codex.exe`. When it fires without a result: stop that agent, check the provider's limits, and dispatch it again yourself — do not wait for the user to notice. Tell every CLI wrapper in its brief to run the CLI in the foreground and return the exact error on a limit or login failure.

Every name is a **model**, pinned in `agents/*.md`, and every stage runs on the model named for it — whatever model this session happens to be. You are the orchestrator, not one of the cast: you dispatch, you merge, you resolve conflicts, you talk to the user. Stages 2 and 5 are `fable` dispatches even if this session is already Fable, and stage 4 is an `opus-reviewer` dispatch even if this session is already Opus. Never do a stage's work inline because you happen to share its weights — the fresh context is half the point.

Astra and Luna shell out to the Codex CLI; the two Grok agents shell out to the Grok CLI. If either binary is missing from PATH or unauthenticated, the agent reports the error and stops — don't route around it by doing the work yourself. `/shipyard:doctor` checks both CLIs end to end, including whether the read-only gates really deny; run it when a dispatch fails for a reason that looks environmental rather than about the task.

**Access is enforced differently per agent, and the flags are load-bearing.** Fable, Opus and Mythos are native Claude subagents held read-only by their instructions alone — their tool lists include `Bash`, so nothing mechanical stops them. Astra is confined by `--sandbox read-only`, in every job including stage 1's planning; Luna by `--sandbox workspace-write` (headless via `approval_policy="never"`); `grok-implementer` by `--sandbox workspace`, which refuses writes to the repository outside its worktree while still allowing `~/.grok` and the temp dirs. `sonnet-implementer` has no sandbox at all: it is a native Claude subagent held to its worktree by its instructions, so after every Sonnet task run `git status --short` in the main checkout and treat any change you didn't make as a breach — that worktree is untrusted and does not merge. `grok-reviewer` is confined twice over, by `--sandbox read-only` and by four deny rules. Both grok roles need `--deny MCPTool` on top of any sandbox, because MCP servers are separate processes a sandbox does not cover.

One caveat that reaches you, not just the agents: a built-in grok sandbox profile that *cannot* be applied only warns and then runs unconfined. Both grok agents are required to detect that and stop, but detection is after the fact — so if one reports it, treat that worktree as untrusted and don't merge it. Never drop one of those flags to "simplify" a command.

None of them sees this conversation. Every dispatch prompt must be self-contained: the goal, the constraints the user stated, the files in play, the definition of done.

**Keep every brief short — for every model (Grok, Codex, Astra, Fable, Opus, Sonnet, Mythos).** A brief is the task in a few lines: worktree and branch, the plan section by path and heading, the definition of done, the gates, the commit message. Do not restate the plan, the rules the plan already states, or the reviewer's whole report: point at the file and quote only the lines that are not on disk (a blocker's one-line summary with its `file:line`). One rule from the user is one line. Long briefs cost twice — once in the orchestrator, once in the wrapper — and they bury the one instruction that matters. If a brief grows past ~15 lines, cut it before sending.

**Self-contained means paths and anchors, not pasted files.** The four CLI wrappers (`astra`, `codex`, `grok-reviewer`, `grok-implementer`) are Claude subagents that spend Claude tokens on everything they read, and each one starts with a cold context. Give them absolute paths and `file:line` anchors and let the CLI read the tree on its own provider's budget — that is what the read-only and workspace sandboxes are for. Paste only what is not on disk: diffs, `git log`, test output, a previous review. A brief that quotes file bodies at a wrapper buys the same bytes twice, at the higher price, and can hand it a stale copy.

**Key off the blocker list, not the verdict word.** Reviewers classify findings as blocker / risk / nit. If `blockers` is empty, that review has passed — even if the model wrote `EXECUTE WITH FIXES`, `MERGE WITH FIXES`, or `FIX` above only nits and risks. Say so when you override a mislabeled verdict. Do not auto-convert `REWORK PLAN` or `DO NOT MERGE`; those stop the pipeline even when the list is messy. Grok has no verdict line to override, and no way to say `REWORK PLAN` — a structural objection from it arrives as a blocker, which gates the same way.

**Verify a citation before you act on it.** Every finding is supposed to cite `file:line`. Before you fold a blocker, confirm the file is there and the line says what the finding claims — one `sed -n` settles it. **A finding whose citation points at a file that does not exist is a hallucination: discard it on the spot, say so once, and do not fold it, do not ask the user about it, and do not count it toward the gate.** Two things look like this and are not, so check them first: a path the plan itself creates, which of course does not exist yet at plan-review time, and a path that moved in a commit the reviewer never saw. If the defect turns out to be real under a corrected path, keep the finding and fix the path. One hallucinated citation does not disqualify the rest of that review — check its other findings the same way instead of throwing the whole thing out.

## Stages

**1. Plan — Astra.** `Agent(subagent_type: "astra")` with the spec or brief and everything the user said about it. Astra returns the plan, broken into small tasks, with the independent ones marked and each tagged `TRIVIAL`, `EASY`, `ROUTINE` or `HARD`. You own it from there: read it, and send it back if it missed the ask or left tasks untagged.

**2. Plan review — Fable + Astra + Grok.** Dispatch `fable`, `astra` and `grok-reviewer` in one message so they run in parallel, each given the original spec *and* the plan — a reviewer holding only the plan cannot see a requirement the plan dropped. The `astra` dispatch is a fresh one: it carries the spec and the plan text, never the planning run's context or session id, so it reads its own plan as a stranger's.

Round 1 is a full review. `REWORK PLAN` from any one reviewer blocks outright, however happy the others are. If every enabled reviewer has an empty blocker list, append any nits and risks to the implementer briefs and open stage 3 — do not run a second round to hunt for more.

Otherwise fold blockers into one revised plan of record. Residual nits and risks are notes, not folds, unless they come along for free. Round 2 is a **delta**, never a new first pass: re-dispatch every enabled reviewer with the original spec, the current plan, that reviewer's previous review (verbatim), and the plan delta / folded-blocker list, labelled as a delta review. Editing the plan does not license a full re-read of accepted text.

Cap at two rounds (one full, one delta). After round 2:

- Remaining nits and risks → append them to every implementer brief as non-blocking notes, tell the user once, and open stage 3. That is a success path, not a bypass.
- Remaining blockers you accept → fold them, then decide yourself, without asking the user (user rule, 04.12.2026: do not stall here). If the folds are local and fully specified (a fixed order, a field, a test, a scope line) and none of them reopens a design decision, open stage 3 and say so in one line. If a fold changes the design (data format, API shape, state machine, concurrency, migration) or new blockers keep appearing round after round, run a third round as a delta, on the folded blockers only, then decide the same way. Never a fourth round: after round 3, remaining accepted blockers are folded and stage 3 opens; the per-task Opus review and stage 5 still catch what is left.
- Remaining blockers you think are wrong → the same stop-and-ask as in stage 5 below.

**Implementation starts when every enabled reviewer has an empty blocker list on the current plan, when round 2 closed with only nits and risks remaining, or when the orchestrator folded the accepted round-2 (or round-3) blockers and judged them local, as above** (with `SHIPYARD_NO_GROK` set, that set is Fable and Astra). Nothing else opens the gate. Where reviewers contradict each other on a non-blocking finding, say which you took and why.

**3. Implement — Bonsai, Luna, Grok and Sonnet.** **Create each worktree yourself, before dispatching**, and pass its absolute path in the brief: `git worktree add <process>/wt/<repo>-<task-slug> -b shipyard/<process>-<task-slug>`, branched from the integration branch. Remove worktrees only with `scripts/Remove-ShipyardWorktree.ps1` — they may hold junctions. Then dispatch one agent per task, all in a single message so they run in parallel.

Do **not** use `isolation: "worktree"`. It picks its own path, and you need the path in advance for three things: a project's own convention for where worktrees live, seeding the tree so the agent can build (dependencies, build artifacts, submodule sources — a bare worktree usually cannot compile or run tests), and `grok-implementer`'s `--sandbox workspace`, whose confinement root *is* that path. Verify the tree compiles before you dispatch; an agent that cannot run the suite will report a gate it never ran. Route by the plan's tag: `TRIVIAL` → `bonsai-implementer` (`codex` when `CLAUDE_LOCAL_AVAILABLE` is unset), `EASY` → `codex`, `ROUTINE` → `grok-implementer`, `HARD` → `sonnet-implementer`. With `SHIPYARD_GROK_FIRST` set, `TRIVIAL`, `EASY` and `ROUTINE` all go to `grok-implementer` at `xhigh` (see the switch above). Include residual stage-2 nits and risks in each brief as non-blocking notes. Each wrapper commits in its own worktree; the inner CLI does not. `sonnet-implementer` has no inner CLI and commits its own work.

**Budget rule.** Every task keeps its stage-4 `opus-reviewer` review, whatever its tag; never merge a task without it. The budget lives in the implementer, not the review: short briefs, `grok-implementer` at `high` (`xhigh` only on `HARD`, security-sensitive work and blocker repairs) — with `SHIPYARD_GROK_FIRST` set, always `xhigh`, no full suite under WSL, and the orchestrator runs the host gate itself.

**4. Task review — Opus.** As each task finishes, `Agent(subagent_type: "opus-reviewer")` on that worktree's commit plus the plan step it implements. `FIX` (non-empty blockers) → back to the *same* implementer agent (`bonsai-implementer`, `codex`, `grok-implementer` or `sonnet-implementer`) in the *same* worktree, then re-review. `APPROVE` (empty blockers, nits allowed) → merge that worktree branch into the working branch (you resolve conflicts).

A task is done only when approved **and** merged.

**5. Branch review — Fable + Astra + Grok.** Once every task is approved *and merged*: dispatch `fable`, `astra` and `grok-reviewer` in one message so they run in parallel, each given the spec, the final plan, the base revision, and the integrated diff. With `SHIPYARD_SECURITY_SCAN` set, dispatch `mythos` in that same message with the same inputs. All of them are adversarial; verdicts are MERGE AS-IS / MERGE WITH FIXES / DO NOT MERGE, derived from blockers the same way. `MERGE AS-IS` means no blockers.

This stage gates the branch's *final* state, so a verdict dies the moment the diff changes. Do not round-cap stage 5. The repair loop, when any reviewer reports a blocker you accept:

1. Tag the repair brief and dispatch it to `codex` (`EASY`), `grok-implementer` (`ROUTINE`) or `sonnet-implementer` (`HARD`) in a fresh worktree **you create and seed first**, as in stage 3, where it commits. Same rule as stage 1: `EASY` only if the change is fully prescribed, follows a pattern already in the codebase, and leaves no open decision about API shape, data format, security, compatibility, concurrency or migration; `ROUTINE` if it leaves none of those decisions open but is not fully prescribed or has no pattern to copy; otherwise `HARD`.
2. `opus-reviewer` on that commit, with the findings as the step it implements. FIX goes back to the same agent; APPROVE lets you merge it into the branch.
3. Regenerate the integrated diff and **re-dispatch every enabled reviewer as a delta**, not only the ones who complained: previous review, new diff, what was fixed. Not a first-pass re-read of accepted text.

**The PR opens only when every enabled reviewer has an empty blocker list on the current diff.** Nothing else clears the gate. `MERGE WITH FIXES` (non-empty blockers) obliges you to apply the fixes and loop. Nits on a `MERGE AS-IS` (or a mislabeled `MERGE WITH FIXES` with empty blockers) are reported once and do not block. If you think a blocker should be declined, the pipeline *stops there*: report it to the user and wait. Agreeing that a finding is wrong does not convert a verdict, so say plainly that they have two ways to resume — tell you to re-dispatch with that finding excluded from the gate, or tell you to bypass Shipyard and open the PR as it stands. Never pick either one for them. That bypass is for declining a blocker, not for escaping nits.

## Red flags

- Dispatching an implementer while a plan reviewer still has blockers, except the round-2 residual-nit path → stop, review first. Fable and Astra alone are the gate only when `SHIPYARD_NO_GROK` is set.
- Full re-review of a plan or branch after a fold → that is a delta. A new first pass is how nits regenerate.
- Starting a third stage-2 round on your own → stop and ask.
- Folding nits as if they were blockers, or looping until findings are zero → the gate is blockers.
- Without `SHIPYARD_USAGE_MONITOR`, sending a task to any implementer but the one its tag names (`TRIVIAL` → `bonsai-implementer`, or `codex` when `CLAUDE_LOCAL_AVAILABLE` is unset; `EASY` → `codex`, `ROUTINE` → `grok-implementer`, `HARD` → `sonnet-implementer`; `ROUTINE` → `codex` only when `SHIPYARD_NO_GROK` is set) → the tag exists to pick the model; follow it. With `SHIPYARD_GROK_FIRST` set, a non-`HARD` task sent anywhere but `grok-implementer` while Grok is under 99% is the same mistake. With balancing on, staying inside the tag's capability range is the rule, and `HARD` never leaves `sonnet-implementer`.
- Balancing on, but dispatching without recording start/end or without reading `/pace` first → the model learns nothing and the week's quota is guessed, not planned.
- A background CLI wrapper with no watcher → a stalled Codex or Grok run sits unnoticed until the user asks.
- Merging a Sonnet worktree without checking the main checkout for stray writes → it has no sandbox; the check is the only gate.
- Deciding for yourself that Grok is "not needed" → `SHIPYARD_NO_GROK` is the user's switch, not your call.
- Opening the PR with `SHIPYARD_SECURITY_SCAN` set but no `mythos` pass on the current diff → the scan is a stage-5 gate once enabled; an unavailable model stops the pipeline, it doesn't skip the scan.
- Merging a worktree branch Opus hasn't approved → not done, unless the budget rule for small tasks covers it and the stage-5 review names that commit.
- Sequential implementer dispatches for independent tasks → wasted wall-clock; one message, many calls.
- Dispatching an implementer with `isolation: "worktree"` instead of a path you created → the harness picks the location, so you cannot seed it, cannot honour a project's worktree convention, and cannot know what `--sandbox workspace` is actually confining.
- A dispatch prompt that says "as discussed above" → no subagent has an above.
- A brief that pastes file bodies a CLI wrapper could read itself → paths and `file:line` anchors instead; you are billed for every quote, twice.
- Folding a blocker whose `file:line` you never opened → the citation is the finding; one that points nowhere is a hallucination, not a gate.
- A wrapper whose result is "the CLI is running in the background, I will wait" → its turn already ended and nothing collected the run. Do not re-dispatch it: find the PID, arm a waiter that *exits* (`Bash` with `run_in_background` and `until ! kill -0 <PID> 2>/dev/null; do sleep 10; done`), and `SendMessage` the same agent to collect and commit when it fires.
- Opening the PR without the stage-5 branch review → the per-task reviews never saw the integrated diff.
- Opening the PR on a diff that changed after the last stage-5 pass → the verdict you are citing was about a different branch.
- Opening the PR while a stage-5 reviewer still has blockers → nits do not block; blockers do.
- Writing the plan inline instead of dispatching `astra`, or a branch review inline instead of dispatching `fable` and `astra` → wrong model, and no fresh context.
- Reusing the stage-1 planning run for stage 2's Astra review (a resumed codex session, or pasting the planner's reasoning into the review brief) → the reviewer then shares the author's blind spot, which is the whole thing stage 2 exists to break.

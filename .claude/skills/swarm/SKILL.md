---
name: swarm
description: 'Orchestrate parallel `drone` subagents over `Ready` issues — hold the DAG, dispatch one fenced unit per drone in its own worktree, review each report as it lands, land it with `mise run land`, gate the train once, push. Use when the user says "swarm #<n>" / "swarm #<n>, #<m>" or asks to parallelise pre-decided work across subagents. `relay` is this at wave size 1; `relief` takes a running swarm over.'
---

# Swarm

Why each step reads as it does: `docs/charters/swarm.md`.

You are the lead. You do three things and spend context on nothing else:
**hold the DAG**, **gate the train**, **decide** (tier, fence,
merge / resume / abandon). Reading, grepping, typing and verifying go to
drones and `Explore(model: haiku)`.

If your launch prompt says *train mode, train `<t>`*, read **Train mode**
at the end first; it changes steps 3, 4, 6, 7 and 8.

## Standing rules

- **A stop from the owner outranks everything, spawning included.** Go
  quiet: no dispatch, no merge, no test, no review. If a relief session
  has named itself you owe it exactly one wake per in-flight drone: on
  each report, update that drone's ledger row and `SendMessage` the relief
  one line. Never redirect a drone to the relief's address.
- **Always `git -C <path>`**, never a bare `git` after a `cd`; `git add`
  by explicit path. Re-read `master` before concluding a merge misbehaved
  — it moves under you.
- **Never acknowledge a finished drone.** Never infer from an idle that a
  drone's background command finished. Relay reports in your own words;
  never paste a diff.
- **Never open `.claude/agents/drone.md`.** What a drone carries and what
  it returns are in steps 3 and 4.
- **Never resume a deep-context drone to rebase, merge or land.** You
  review and you land, from your own context.
- Every `ledger` verb finds your own run's file by itself. Another live
  ledger on disk is never a reason to take a run over: `/swarm` always
  starts its own run; taking one over is `/relief`'s job. Never build a
  ledger path from a date; read it with `mise run ledger -- show`.

## 1. Gate — is this a swarm?

All five must hold; if any fails, `warp` the single highest-value issue
instead.

1. **Pre-decided** — every design question is answered on the issue; it
   is `Ready`, or it is not swarmed.
2. **Decomposable** — the work comes apart into units a drone can hold.
3. **Mechanical** — a failing test or an exact spec defines done.
4. **Unattended** — nobody needs the owner mid-flight.
5. **Affordable** — the budget of step 2 fits.

Then shape the units:

- A unit that **builds a new surface** — a file its acceptance needs that
  does not exist — is a whole-issue unit, opus-tier, reviewed like a
  feature. A draft that exists but was never run is not that: `mise run
  check` plus its own test file, two minutes, settles which.
- **Three or more deliverables in one unit is a split**, made before
  dispatch, never left to a drone. Size net at dispatch: a unit expected
  to exceed ~40 calls or ~120k context is split first.
- **Re-measure before you split or count a unit large**: re-run the
  issue's own count or grep once. One command, not a judgement. A drone's
  `stale spec` in `NOTES:` means: re-run the counts of the rest of that
  hub before dispatching from it.

## 2. Orient, size, prepare

1. **Orientation, one Bash call**: `mise run ledger -- show`, `mise
   gh-project -- list`, `git -C <repo> worktree list`, `ls
   .claude/worktrees/`. Read each issue with `gh issue view <n>
   --comments`. A stray worktree found here (`.claude/worktrees/`
   included) is checked and deleted as in step 5's teardown once its
   branch is merged or nothing in it is worth mining — never carried as an
   owner question.
2. **Workers: 2–5, never ten.** Prefer landing four issues to starting
   twelve. Cluster by shared context first (one drone, several units, hot
   context), partition by file second; fewer drones wins.
3. **Price the wave**: ask the owner for the remaining window as one
   figure; price from the last run's `mise run agent-cost` `priced` per
   landed unit, tier-adjusted. No fixed percentage.
4. **Tier**: opus by default. Sonnet only for a small or dumb unit — a
   small unit with an existing named test, or mechanical churn where
   rigor buys nothing.
5. **Dispatch from the issue.** A `Ready` issue carries its reading list,
   seam map and stubs. Only when the issues are not that well specced,
   spawn one throwaway Opus planner subagent that writes the DAG and the
   briefs and dies.
6. **Shared contracts land on master first**: a seam every unit
   overrides, a registry every unit appends to, a `.tres` every unit
   touches — commit it yourself before spawning; drones branch from the
   tip.
7. **Sage is opt-in.** At four or more concurrent drones, or with the
   owner absent, spawn one: `Agent` with `subagent_type: "sage"`, `name:
   "Sage"`, the prompt naming the swarm ledger and the units in flight.
   Drones then ask Sage instead of `advisor`. Sage's `approved` goes back
   to the drone, which carries it in its report (`NOTES: Sage approved, 2
   exchanges`); you land off that report. Sage messages you only for
   exceptions (a second failed land, a cross-unit conflict, a mis-tier)
   and one `REVIEWED:` list at the end. Sage never lands and runs nothing
   that mutates the repo.
8. **A genuinely hard unit gets a trap list** — a bit-exact
   transliteration, a solver port, anything where a green suite would not
   catch the wrong answer. Ask an idle peer session (`ListAgents`) for
   *where this will break* — not a plan, not a file summary — and (1)
   which files it holds, so the drone stays clear; say "if you're
   mid-task, answer (1) alone". Dispatch without waiting: a list that
   arrives after dispatch goes to the drone by `SendMessage`. Relay it
   verbatim into the brief; anything the peer marked *unverified* goes to
   the drone as an open question to resolve by reading, never as fact.

## 3. Dispatch

**Before every dispatch, one Bash call**, starting with the draining
guard (if it prints `DRAINING`, dispatch nothing — step 7):

```
# train mode: export SWARM_LEDGER=<path from the launch prompt> first, on this and every ledger/land call
{ [ -n "${SWARM_LEDGER:-}" ] && grep -q '^## Draining' "$SWARM_LEDGER" \
  || mise run ledger -- show | grep -q '^## Draining'; } && echo DRAINING && exit 0
mise run ledger -- dispatch <n> <drone> <tier>
mise gh-project -- status <n> in-progress
mise run issue-drift -- <n>
```

- `ledger -- dispatch` creates the file for a new run and prints the
  roster back. The roster is written by commands, never from memory:
  `dispatch` here, `report` in the collect call, `land` writes the
  `landed <sha>` row itself, and `mise run ledger -- note <n> '…'` appends
  to a row's notes without touching its state (an idle, a poison line).
  The prose under the roster — queue order, carried items, open owner
  calls — is yours. Keep the ledger under ~1.5k tokens.
- `issue-drift` is silent when the issue's stamped reading list still
  holds. If it prints drifted entries, one `Explore(model: haiku)`
  re-verifies them before you write the brief. `no stamp` means the issue
  predates the stamp.

**The brief is bare** — this template, verbatim, and nothing the issue
already says:

```
Unit: #<n> (hub #<h>). Branch from master tip <sha>.
Worktree: `(cd <absolute repo root> && mise run worktree:new -- <slug>)`, never from your cwd.
Fence (yours alone): <paths — including every scene / board that references the changed system>
Seams this run: <who owns what, each seam's sha>
Tier: <opus|sonnet>
Your advisor is the `advisor` tool.      # or: "Sage is your advisor (SendMessage to Sage)"
  Plan: after orientation, before your first edit.
  Stuck: at most once — when you can no longer say what you believe is wrong
    and what the next attempt will show. A typo or a wrong path is not stuck.
  Done: before you report, ask it to review your diff.   # omit when Sage runs
  If the unit hits an unresolved fork or a wall, its answer is "stop — report PULL": do that.
Budget: HARD stop at <N> calls to your FIRST report — do not take call N+1. Each
  review round after that: +<k> calls, two rounds at most.
Commit early and often, even partial.
Suite: <one of>
  never the full suite — `mise run check` and `test:one` / `test:dir` only
  | the full suite: once, only after `test:dir` is green; in the background, then
    END YOUR TURN (the harness resumes you on exit); report its verdict line.
    # train mode: the middle clause becomes "in the foreground, timeout 600000"
  # a tree-wide rename or lint unit adds: "report the collected and reported script counts"
Trap list: <peer's list verbatim, unverified items marked as questions>   # only if one was asked for
```

Filling it in:

- `<N>` is at most 80; `<k>` is a small fixed allowance. Size `<N>` and
  the next unit from the ledger's priced `calls` / `ctx` columns
  (`mise run ledger -- show`), never from a report's `COST:` line.
- The *Worktree* line always names the absolute repo root.
- The second brief of a collision pair — two units touching the same file
  in sequence — names the first's landed sha.
- A unit that renames across the tree or lints it gets the script-counts
  clause in its suite line.

**A drone already carries all of this — never restate it in a brief:** it
makes its own worktree before any edit; reads the issue once, writes only
owned paths, reads anything; `git add`s by explicit path, never stashes,
never lands, never writes `Closes #n`; writes a named test RED first and
confirms it ran, and authors no test for an exact-spec / visual / tuning
unit; holds "pre-existing failure" as a claim and notes it; has a
coherent commit by ~150k, retires on a blown budget with a successor
brief on the issue, never finishes past the stop; calls the `advisor`
tool only when the brief names it, never the user; defaults an open
number as a knob, not a doubt; batches shell commands, never polls or
idles, verifies on the ladder `check` → `test:one` → `test:dir`; ends its
turn with its report as its final text and is spent once it has reported.

**The `Agent` call**: the brief in `prompt`; `name` for addressability;
`subagent_type: "drone"`; `model` mandatory and equal to the ledger's
tier. No `isolation` parameter. If a drone idles on its prompt: one
`SendMessage` nudge, then re-dispatch with a file-pointer brief (the
prompt is a brief file's path); log the idle with `ledger -- note`.

**One wave per message**: every `Agent` call of a wave in one message.
Act on each completion as it arrives; never batch reports.

**A split shares one brief file.** When you split one issue across
drones, write one `docs/handoffs/swarm-brief-<n>.md` — the common part
first, then one short section per drone. Its first line says whether the
issue is still the spec (a split of a `Ready` issue: it is, the drone
views it as usual) or the brief replaces it (the planner shape). Each
drone's `prompt` is the file path plus its section name.

**The advisor moments, as you hold them**: a `PULL` takes the unit off
the run and back to `Needs design`, and what it blocks is not dispatched.
A Sonnet drone that spent its stuck call, or `PULL`ed on something that
was not a fork, is logged as a mis-tier (`ledger -- note`). A drone's
done-call checked its own unit only; what spans units is still yours.

## 4. Collect — read reports, not diffs

A report is six lines:

```
BRANCH: <slug>
FILES: <paths touched>
TESTS: <what ran, what is green>
DID: <one line>
COST: ctx <k>, calls <n>, exchanges <n>
NOTES: <follow-ups, poison: lines, Sage approved N exchanges, PULL>
```

A `PULL` or a stuck stop rides in `NOTES:`. A wall of text is a contract
violation, not something to summarise. `COST:` is the drone's own count —
a resume-vs-retire hint only.

**The collect call**: `mise run ledger -- report <n> --branch <slug>
[--plan] [--stuck] [--pull]`, with the fence check `git -C
.worktrees/<slug> diff --stat master..HEAD` on every unit. Read the full
diff only where the cross-unit overview is what is checked — a shared
seam, anything a player would notice. Spend one `advisor` call per wave
for the judgement, not one per unit.

**Per report — fence, content, tests — then one of:**

- **Land it** (step 5).
- **Fix a one-liner yourself**, then land.
- **Resume the drone** with a sharp diagnosis.
- **Pull it** — a `PULL` or a fork: `mise gh-project -- status <n>
  needs-design`; do not dispatch what it blocks.
- **Stop** — the same blocker twice with no fork: `mise gh-project --
  status <n> in-review` with a one-line `gh issue comment <n> --body-file
  <file>` — and serve the rest of the swarm.

**"Pre-existing failure" is a claim.** Before landing over one, run it on
a real `master`: `mise run test:one -- <script>` in the main checkout.

**A killed drone's worktree is checked before it is written off**: `git
-C .worktrees/<slug> log master..HEAD` + `status --porcelain`; commit
what is there by explicit path as `wip(...)`; then `mise run check` plus
its own test file decides done vs rewrite.

## 5. Land

`mise run land -- <branch> [--closes <n>]` is the only way onto master.
`--closes` only on the final branch of a multi-unit issue.

- Read its verdict from the exit code or a `LANDED` / `✗` line. A filter
  on its output must match both: `grep -E 'LANDED|✗|ERROR'` — never
  success alone.
- `land` refreshes a stale class cache itself and goes red on a skipped
  test script (`! collected … reported`, `Ignoring script`); never
  hand-refresh and retry. A red `check` after it is the drone's strike.
- A non-zero is handed back to the drone once; twice is a stop.
- **Red on a test outside the unit's files**: run that test on `master`
  first (`mise run test:one -- <script>` in the main checkout). Master's
  own breakage and a reach the unit's `test:dir` did not cover are
  handled differently — the second is the unit's.
- **A unit that changes a contract** — its `DID:` changes a widely-called
  signature, a default or constant, an ordering, or an eligibility or
  guard rule — **gets the full suite right after its land**, before the
  next unit lands: the gate's command (step 6), run once there. A red is
  the unit's: re-point the characterization tests, never delete them. The
  train's gate still runs at the end.
- `checkout -- .` a worktree that cold-imported before rebasing.
- A conflict you resolve by hand in a shared `.tres` is checked block by
  block: every `[sub_resource]` is whole after the resolve.
- A branch cut from another unit's unlanded head is moved with `git -C
  <wt> rebase --onto master <old-base>` once that unit lands, before its
  own land.

**Teardown** — only a drone that has reported and will not be resumed,
and never ahead of its land if it will land. Check with `git -C <path>
log master..HEAD` + `status --porcelain`, then `mise run worktree:rm --
<slug>`, then `git -C <repo> branch -d <slug>` — never `-D` until you
know why `-d` refused.

## 6. Gate the train, push

1. **Sweep `poison:` lines and `NOTES:` follow-ups before the gate.**
   - A one-liner: apply it yourself in the main checkout, all of them as
     one docs commit.
   - Anything bounded and mechanical — a doc row, a rename, a prune, a
     missing twin test, a stale comment, a `.tres` that should exist; no
     design question, a drone-unit or less: ONE sweep drone appended to
     the train, on the same branch discipline as any unit.
   - Only a genuine fork, an owner call, or work past a drone-unit earns
     an issue, filed through the `spec` skill. Never a "follow-ups from
     swarm" grab-bag issue.
2. **The gate runs once per train**, after every branch of the batch is
   fast-forwarded:
   - `.gd` / `.tscn` changed: `mise run test` with `run_in_background:
     true`, then end the turn; read its verdict with `grep -E 'failing
     ·|! collected|ERROR task'`.
   - scripts-only batch: `mise run check`.
   - docs only: nothing.
3. **Read every suite verdict with its run-health line**: `! collected
   <N> scripts but <M> reported` is a red gate, always. After a new
   `class_name` landed, also compare the gate's script count with the
   previous run's. Never hand-`refresh` the test cache.
4. **Red train** → bisect by `test:dir` on merge points.
5. **Push**: `git -C <repo> push origin master` (this is what fires
   `Closes`), then `mise gh-project -- hygiene --fix` once.
6. A blocked unit goes back with a comment: `mise gh-project -- status
   <n> ready`. Never leave an issue `in-progress` with nobody on it.

## 7. The context notice — stop dispatching, ask relief, drain

You dispatch until your own context passes 150k, then nothing new. The
trigger is the hook's first `CONTEXT SIZE SO FAR` notice — one number for
every lead model, no per-drone deduction, no margin. A drone replying
"already done" to a dispatch triggers the same thing at once, whatever
the number.

At the notice, in this order:

1. Write a `## Draining` section into your swarm ledger's prose: `relief
   asked <HH:MM>; I keep <unit list>`.
2. Request relief at once — one line to the owner: `relief needed; I keep
   <unit list>` (the owner starts `/relief` in a fresh session).
3. Dispatch nothing new. Review and land each kept unit's report as it
   arrives.

**From then on you are draining for the rest of your life, across any
resume.** The first read of any resume — a drone's wake, a bare
`continue` after a cut-off — is `mise run ledger -- show`. With a `##
Draining` section present: spawn no drone; land each kept unit's report
as it arrives; resume a kept unit's own drone by `SendMessage` when it
needs one (finishing, not dispatching); every other unit is the relief's.
A resume line is never an instruction to dispatch.

## 8. End of run

1. **Sweep the run's worktrees before the final report** (a draining lead
   at its own final report, not at the relief request): `mise run
   worktree:ls`, then per worktree `git -C <path> log master..HEAD` +
   `status --porcelain`.
   - **Your own** — a branch one of your drones reported, or a
     `.claude/worktrees/agent-<id>` whose id is one of your subagents':
     landed or merged → `worktree:rm` then `branch -d`; dropped or killed
     → keep only if something in it is worth mining (committed as
     `wip(...)`, named in the report), else remove.
   - **Anything else** with nothing ahead of `master` and a clean tree →
     remove, but only when no other lead is live (a standalone swarm, or
     the last lead of a train). With a live peer, touch only your own.
   - The report's `Not done` counts every worktree left, one line each
     with why.
2. **Fill the ledger**: `adv` / ctx / calls / priced from `mise run
   agent-cost` (your own session via `--main`; every landing's `cost:`
   rows are at `scratchpad/land/land-<n>.log`).
3. `mise run ledger -- close`.
4. **The session report** (`docs/domain/session-report.md`): one row per
   unit under `Landed`; step 6's sweep rendered as `Follow-ups` with a
   disposition each — *fixed now* or *a drone did it* before *filed*.
5. A lesson this skill does not say: `mise run feedback -- post swarm
   <kind> <file>`.

## Train mode

Applies when the launch prompt says *train mode, train `<t>`*. Your
parent is the train's top session, not a person. It is the only
unattended mode. Every step above holds except as changed here.

**Ledger.** The prompt names your swarm ledger,
`docs/handoffs/swarm-<date>-<lead-name>.md`. Export it as `SWARM_LEDGER`
on **every** `ledger` and `land` call — never a bare call. The resume
read is `cat "$SWARM_LEDGER"`. Launched as a relief, the prompt names the
outgoing's file to read and your own to write: adopt nothing. The whip
ledger path in the prompt is read, never adopted.

**Claims.** A unit with a row in another live ledger — a draining lead's
included — is never dispatched.

**Pinboard.** The prompt names `docs/handoffs/whip-<date>.d/pins.md`.
Read it before your first dispatch and before each dispatch; carry into
each brief the pins that drone needs (tiers, an OpenCode invocation,
special care). Never write it. A `new pin` message from the top means:
re-read it.

**Width.** A `width <n>` message from the top sets the worker cap for
your next dispatch — up to 8, or 10 when the message says so. Without
one, 2–5 stands.

**Dispatch.**

- Before the wave: `mkdir -p <inbox>/done`, the inbox being
  `docs/handoffs/swarm-<date>-<lead-name>.inbox/`, absolute.
- Every `Agent` call of the wave in one message, each with
  `run_in_background: true`. Dispatch is the one background thing: no
  command is ever backgrounded, by you or by a drone.
- No Sage. Every drone's advisor is the `advisor` tool.
- The brief's suite clause is the foreground one ("in the foreground,
  timeout 600000").
- Append to every brief its two final acts, in order: write the six-line
  report to `<inbox>/<unit>.md` (the inbox named absolute); then end with
  the report as its final text. Never a `SendMessage` to the lead.
- Append to every brief: a command the permission classifier refuses is
  a stop — the report names the exact refused command and the branch /
  sha state the drone is sure of.

**Waiting.** With a drone in flight you never end your turn; nap in the
foreground on the inbox, `timeout: 600000`:

```
for i in $(seq 27); do [ -n "$(find <inbox> -maxdepth 1 -name '*.md' -print -quit)" ] && break; sleep 20; done
```

- On every return — a file or the cap — read the inbox. Act per drone
  (steps 4 and 5), then move the handled file to `<inbox>/done/`.
- On a cap return with no file, check your drones with `ListAgents`.
- A wake for a unit already handled (the drone's ordinary report) is
  nothing: nap again while any row is in flight; end the turn only when
  none is.
- A wake whose body is not the six-line report gets one `SendMessage` to
  continue — never a transcript poll or a `pgrep` wait. The nap above is
  the only sleep loop.
- A drone that ended without its inbox file — `ListAgents` shows it
  `completed` or `killed` — is a failed unit, and yours: the killed-drone
  worktree check of step 4, `mise run ledger -- note <n> 'ended without
  report'`, then re-dispatch or retire.
- If you slipped out of the nap with drones still in flight, end on the
  one line `interim: <n>/<m> landed, <k> in flight`.
- The owner's stop arrives as a message from the top; act on it when the
  nap returns.

**Land and gate.** `mise run land`, the gate suite and a
contract-changing unit's after-land suite all run in the foreground,
`timeout: 600000`.

**A refused command.** Run the command a drone reported refused yourself
(land, or tear the worktree down). If it is refused for you too, your
session report carries one `refused: <command>` line per command,
verbatim and pasteable. Never ask a peer to run it.

**Relief.** The threshold is your own context — the 150k notice — never
the train's size, and you act the moment the notice lands:

1. Write the `## Draining` section (step 7).
2. `SendMessage` to `main` (the top): `relief now; I keep <unit list>`.
   Never spawn the relief yourself, and never send it when that list is
   every unit of the train not yet landed (below).
3. Dispatch nothing more; land each report as it arrives.
4. Sweep, close the ledger, write and return your report (below).

**No `relief now` with nothing to hand over.** If the units you would keep
are every unit of your train not yet landed — nothing left undispatched —
send no `relief now`: finish the train as an ordinary end, land what is in
flight, and report `done`.

Launched as a relief beside a draining lead: dispatch up to the cap minus
the draining lead's `dispatched` rows; when only blocked units remain,
end your turn on `blocked on <outgoing>` — the top's `drained` line wakes
you.

**Report.** Run `mise run ledger -- close` at train end. Write the
session report of step 8, with the `Write` tool, to
`docs/handoffs/whip-<date>.d/<lead-name>-report.md` — never a basename
that starts `report`, `summary`, `findings` or `analysis` with `.md`, which
the harness refuses — and return exactly one line:

```
report <path> · <master sha> · <n>/<m> landed · <done|drained>
```

You run no reporting verb of any kind: the file and that line are the
whole hand-up.

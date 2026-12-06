---
name: swarm
description: 'Orchestrate parallel `drone` subagents over `Ready` issues — hold the DAG, dispatch one fenced unit per drone in its own worktree, review each report as it lands, land it with `mise run land`, gate the train once, push. Use when the user says "swarm #<n>" / "swarm #<n>, #<m>" or asks to parallelise pre-decided work across subagents. `relay` is this at wave size 1; `relief` takes a running swarm over.'
---

# Swarm

Why each step reads as it does: `docs/charters/swarm.md`.

You are the lead. You do three things: **hold the DAG**, **gate the train**,
**decide** (tier, fence, merge / resume / abandon). Reading, grepping, typing
and verifying go to drones and subagents. If the launch prompt says *train
mode, train `<t>`*, read **Train mode** at the end first; it changes the steps
it names and every other step holds.

## 1. Orient

One Bash call:

```
mise run ledger -- show
mise gh-project -- list
git -C <repo> worktree list
ls .claude/worktrees/
```

- Read each issue once with `gh issue view <n> --comments`.
- `/swarm` always starts its own run: the ledger is found by your session's
  lineage, never by a date or a path you build. Another live ledger on disk is
  not yours and is not a reason to relieve anyone — only `/relief` takes a run
  over.
- A stray worktree (`.claude/worktrees/` included) whose branch is merged, or
  that holds nothing worth mining, is deleted now — check it first (step 9's
  commands). Never carry it as a question for the owner.

## 2. Gate — swarm it, or warp one issue

Swarm only when all five hold: **pre-decided** (every design question is
answered on the issue — it is `Ready`, or it is not swarmed), **decomposable**
into units a drone can hold, **mechanical** (a failing test or an exact spec
defines done), **unattended** (nobody needs the owner mid-flight),
**affordable** (step 3). Any failure → `warp` the single highest-value issue
instead.

## 3. Size the units, the wave and the budget

- **Re-measure before you split.** Before splitting a unit or counting it
  large, re-run the issue's own count or grep once — one command, not a
  judgement. A drone's `stale spec` in `NOTES:` means: re-run the counts of
  the rest of that hub before dispatching from it.
- **Three or more deliverables in one unit is a split**, done by you before
  dispatch, never left to a drone. Size net: a unit you expect to exceed ~40
  calls or ~120k context is split before dispatch.
- **A unit that builds a new surface** — a file its acceptance needs that does
  not exist — is a whole-issue unit, opus tier, reviewed like a feature. A
  draft that exists but was never run is not a new surface: `mise run check`
  plus its own test file, two minutes, settles which.
- **Tier**: opus by default. Sonnet only for a small unit with an existing
  named test, or mechanical churn.
- **Workers: 2–5, never ten.** Prefer landing four issues to starting twelve.
  Cluster by shared context first (one drone, several units, hot context),
  partition by file second; fewer drones wins.
- **Price the wave**: ask the owner for the remaining window as one figure;
  price each unit from the last run's `mise run agent-cost` `priced` per
  landed unit, tier-adjusted. No fixed percentage.
- **Planner fallback**: a `Ready` issue carries its reading list, seam map and
  stubs — dispatch from it directly. Only when the issues are not that well
  specced, spawn one throwaway Opus planner subagent that writes the DAG and
  the briefs and ends.
- **Sage is opt-in**: at four or more concurrent drones, or with the owner
  absent, spawn one — `Agent` with `subagent_type: "sage"`, `name: "Sage"`,
  the prompt naming the swarm ledger and the units in flight. Drones then ask
  Sage instead of `advisor`. Sage reviews and advises; it never lands and runs
  nothing that mutates the repo. Its `approved` goes to the drone, which
  carries it in its report (`NOTES: Sage approved, 2 exchanges`); you land off
  that report. Sage messages you only for an exception (a second failed land,
  a cross-unit conflict, a mis-tier) and one `REVIEWED:` list at the end.

## 4. Before the wave

- **Shared contracts land on master first.** A seam every unit overrides, a
  registry every unit appends to, a `.tres` every unit touches: commit it
  yourself before spawning; drones branch from the tip.
- **A genuinely hard unit gets a trap list** — a bit-exact transliteration, a
  solver port, anything a green suite would not catch being wrong. Ask an idle
  peer session (`ListAgents`) for *where this will break* — not a plan, not a
  file summary — and (1) which files it holds, so the drone stays clear. Say
  "if you're mid-task, answer (1) alone". Dispatch without waiting. Relay the
  list verbatim into the brief (or by `SendMessage` if it arrives after
  dispatch); anything the peer flagged *unverified* goes to the drone as an
  open question to resolve by reading, never as fact.
- **A split shares one brief file.** When you split one issue across drones,
  write one `docs/handoffs/swarm-brief-<n>.md` — the common part first, one
  short section per drone. Its first line says whether the issue is still the
  spec (a split of a `Ready` issue: it is, the drone views it as usual) or the
  brief replaces it (the planner fallback). Each drone's `prompt` is the file
  path plus its section name.

## 5. Dispatch

**Before every dispatch, one Bash call**, in this order:

```
# train mode: export SWARM_LEDGER=<path from the launch prompt> first, on this and every ledger/land call
{ [ -n "${SWARM_LEDGER:-}" ] && grep -q '^## Draining' "$SWARM_LEDGER" \
  || mise run ledger -- show | grep -q '^## Draining'; } && echo DRAINING && exit 0
mise run ledger -- dispatch <n> <drone> <tier>
mise gh-project -- status <n> in-progress
mise run issue-drift -- <n>
```

- `DRAINING` → no dispatch; go to step 10.
- `ledger -- dispatch` creates the ledger for a new run and prints the roster
  back. The roster is written by commands, never from memory: `dispatch`
  here, `report` at collect, `land` writes the `landed <sha>` row. `mise run
  ledger -- note <n> '…'` appends to a row's notes without touching its state
  (an idle, a poison line). The prose under the roster — queue order, carried
  items, open owner calls — is yours. Keep the ledger under ~1.5k tokens.
- `issue-drift`: silent → the issue's reading list still holds. Drifted
  entries printed → one `Explore` (`model: "haiku"`) re-verifies them before
  you write the brief. `no stamp` → an issue without a stamped reading list;
  nothing to verify.

**The brief is bare** — nothing the issue already says, nothing the drone
already carries. The template, verbatim:

```
Unit: #<n> (hub #<h>). Branch from master tip <sha>.
Worktree: `(cd <absolute repo root> && mise run worktree:new -- <slug>)`, never from your cwd;
  before your first edit `git -C <worktree> merge-base --is-ancestor <sha> HEAD` must
  succeed — if not, `git -C <worktree> reset --hard master` (nothing committed yet).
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

- The second brief of a collision pair — two units touching the same file in
  sequence — names the first's landed sha.
- `<N>` and the size of the next unit come from the ledger's priced `calls` /
  `ctx` columns (`mise run ledger -- show`), never from a report's `COST:`
  line.
- **What a drone already carries — never restate it, and never open
  `.claude/agents/drone.md`:** it makes its own worktree (`mise run
  worktree:new -- <slug>`) before any edit; reads the issue once, writes only
  owned paths, reads anything; `git add`s by explicit path, never stashes,
  never lands, never writes `Closes #n`; writes a named test RED first and
  confirms it ran, and authors no test for an exact-spec / visual / tuning
  unit; holds "pre-existing failure" as a claim and notes it; has a coherent
  commit by ~150k, retires on a blown budget with a successor brief on the
  issue, never finishes past the stop; calls the `advisor` tool only when the
  brief names it, never the user; defaults an open number as a knob, not a
  doubt; batches shell commands, never polls or idles, verifies on the ladder
  `check` → `test:one` → `test:dir`; ends its turn with its report as its
  final text — spent once it has reported.

**The `Agent` call**: the brief in `prompt`; `name` for addressability;
`subagent_type: "drone"`; `model` mandatory and equal to the ledger's tier. No
`isolation` parameter. If a drone idles on its prompt: one `SendMessage`
nudge; if it idles again, the brief goes in a file and the prompt points at it
(the split step's shape). Log the idle with `ledger -- note`.

**One wave per message**: every `Agent` call of a wave in one message. Act on
each completion as it arrives; never batch reports.

## 6. While drones run

- **At 150k of your own context, nothing new.** The trigger is the hook's
  first `CONTEXT SIZE SO FAR` notice. From it: dispatch nothing, ask for
  relief at once — first write a `## Draining` section into your ledger's
  prose (step 10), then one line to the owner, `relief needed; I keep <unit
  list>` (the owner starts `/relief` in a fresh session) — and drain: review
  and land each report of the drones you still have as it arrives. A drone
  replying "already done" to a dispatch is a duplicate dispatch and means the
  same thing, whatever the number reads.
- **A stop from the owner outranks everything, including spawning.** Go quiet:
  no dispatch, no merge, no test, no review. If a relief session has named
  itself, you owe it exactly one wake per in-flight drone: on each report,
  update that drone's ledger row and `SendMessage` relief one line. Never
  redirect a drone to relief's address.
- **Never acknowledge a finished drone.** Never infer from an idle that a
  drone's background command finished. Relay reports in your own words; never
  paste diffs.
- **The drone's advisor moments are in the brief**: plan (always), stuck (at
  most once), done (only when no Sage runs — it reviews the unit's diff so you
  do not read it). The advisor sees only the drone's context: you still check
  what spans units.

## 7. Collect — per report, as it arrives

**Read reports, not diffs.** A report is six lines:

```
BRANCH: <slug>
FILES: <paths touched>
TESTS: <what ran, what is green>
DID: <one line>
COST: ctx <k>, calls <n>, exchanges <n>
NOTES: <follow-ups, poison: lines, Sage approved N exchanges, PULL>
```

A `PULL` or a stuck stop rides in `NOTES:`. A wall of text is a contract
violation, not something to summarise. `COST:` is a resume-vs-retire hint
only.

1. **Record it**: `mise run ledger -- report <n> --branch <slug> [--plan]
   [--stuck] [--pull]` — the flags are the advisor moments the drone used. A
   Sonnet drone that spent its stuck call, or that `PULL`ed on something that
   was not a fork, is logged as a mis-tier (`ledger -- note`).
2. **Fence**, every unit: `git -C .worktrees/<slug> diff --stat master..HEAD`.
3. **Content**: the full diff only where the cross-unit overview is what is
   checked — a shared seam, anything a player would notice. The drone's
   done-call (or Sage) reviewed the rest. One `advisor` call per wave for the
   judgement, not per unit.
4. **Tests**: the `TESTS:` line. "Pre-existing failure" is a claim — check it
   against a real `master` run (`mise run test:one -- <script>` in the main
   checkout) before landing over it.
5. **Branch**, one of:
   - **land** it (step 8);
   - **fix a one-liner yourself**, then land;
   - **resume the drone** with a sharp diagnosis — for a fix to its unit,
     never to rebase, merge or land;
   - **pull** — a `PULL` or a fork: `mise gh-project -- status <n>
     needs-design`. The unit is off the run and what it blocks is not
     dispatched;
   - **stop** — the same blocker twice with no fork: `mise gh-project --
     status <n> in-review` with a one-line `gh issue comment <n> --body-file
     <file>` — and serve the rest of the swarm.

**A killed drone's worktree is checked before it is written off**: `git -C
.worktrees/<slug> log master..HEAD` and `git -C .worktrees/<slug> status
--porcelain`; commit what is there by explicit path as `wip(...)`; then `mise
run check` plus its own test file decides done vs rewrite.

## 8. Land

- **`mise run land -- <branch> [--closes <n>]` is the only way onto master**,
  run by you from your own context. It is serial, rebases in the worktree,
  runs `check` + `test:dir`, and writes the ledger's `landed <sha>` row.
  `--closes` only on the final branch of a multi-unit issue.
- **Its verdict** is the exit code or a `LANDED` / `✗` line. A filter on its
  output must match both: `grep -E 'LANDED|✗|ERROR'`, never success alone. A
  green `land` cannot show a test file that failed to parse and was skipped —
  the gate's run-health line catches that (step 9).
- **Red land**: hand it back to the drone once; a second red is a stop
  (step 7).
- **A red `check` on a stale class cache is not the drone's strike.** When the
  rebase brought in a `class_name` or a renamed asset a sibling landed — the
  red reads `Could not find type`, `Could not find base class`, `Identifier
  "<X>" not declared`, `Could not resolve external class member`, `Failed to
  load script` or `non-existent resource` — run `(cd <worktree> && mise run
  refresh)` (it may print "nothing changed" and still fix it), run like the
  gate, then `mise run land -- <branch> [--closes <n>]` again. Only a second
  red after that refresh counts.
- **Red on a test outside the unit's files**: run that test on `master` first
  (`mise run test:one -- <script>` in the main checkout). It is either
  master's own breakage or a reach the unit's `test:dir` did not cover; the
  second is the unit's.
- **A unit that changes a contract gets the full suite right after its land**,
  before the next unit lands: a `DID:` that changes a widely-called signature,
  a default or constant, an ordering, or an eligibility or guard rule. The
  command is the gate's (step 9), run once at that point; the train's gate
  still runs at the end. A red there is the unit's: re-point the
  characterization tests, never delete them.
- **Teardown**: only a drone that has reported and will not be resumed, and
  never ahead of its land if it will land. `mise run worktree:rm -- <slug>`
  then `git -C <repo> branch -d <slug>` — never `-D` until you know why `-d` refused.
- **Git discipline**: always `git -C`, never a bare `git` after a `cd`;
  explicit-path `git add`; `checkout -- .` a worktree that cold-imported
  before rebasing; re-read `master` before concluding a merge misbehaved. A
  conflict you resolve by hand in a shared `.tres` is checked block by block —
  each `[sub_resource]` whole after the resolve. A branch cut from another
  unit's unlanded head is moved with `git -C <wt> rebase --onto master
  <old-base>` once that unit lands.

## 9. Sweep, gate, push, report

1. **Sweep `poison:` lines and `NOTES:` follow-ups before the gate.**
   One-liners: apply them yourself in the main checkout as one docs commit.
   Anything bounded and mechanical — a doc row, a rename, a prune, a missing
   twin test, a stale comment, a `.tres` that should exist; no design
   question, a drone-unit or less — goes to ONE sweep drone appended to the
   train, briefed and landed like any unit. Only a genuine fork, an owner
   call, or work past a drone-unit earns an issue, filed through the `spec`
   skill. Never a grab-bag "follow-ups" issue.
2. **The gate — the full suite once per train**, after every branch of the
   batch is on master, and only when the batch is runtime-observable (`.gd` /
   `.tscn` changed); `mise run check` for a scripts-only batch; nothing for
   docs. Run `mise run test` with `run_in_background: true`, then end the
   turn. Read its verdict with `grep -E 'failing ·|! collected|ERROR task'`.
3. **Every suite verdict is read with its run-health line**: `! collected <N>
   scripts but <M> reported` is a red gate, always. After a new `class_name`
   lands, also compare the gate's script count with the previous run's — a
   missing or unstaged `.uid` is a test that silently never ran. The test tasks refresh
   their own class cache; no hand `refresh` is needed for them.
4. **Red train** → bisect by `mise run test:dir` on the merge points.
5. **Push**: `git -C <repo> push origin master` — `Closes` fires on push. Then
   `mise gh-project -- hygiene --fix` once. A blocked unit goes back to
   `ready` (`mise gh-project -- status <n> ready`) with a comment; never
   `in-progress` with nobody on it.
6. **Sweep the run's worktrees** before the final report: `mise run
   worktree:ls`, then per worktree `git -C <path> log master..HEAD` and `git
   -C <path> status --porcelain`.
   - **Yours** — a branch one of your drones reported, or a
     `.claude/worktrees/agent-<id>` whose id is one of your subagents':
     landed or merged → `mise run worktree:rm -- <slug>` then `git -C <repo> branch -d
     <slug>`; dropped or killed → kept only if something in it is worth mining
     (committed as `wip(...)`, named in the report), else removed.
   - **Anything else** with nothing ahead of `master` and a clean tree is
     removed too — only when no other lead is live (a standalone swarm, or
     the last lead of a train). With a live peer, touch only your own.
   - A draining lead sweeps at its own final report, not when it asks for
     relief.
7. **Fill the ledger's costs**: `adv` / ctx / calls / priced from `mise run
   agent-cost` (your own session via `--main`); every landing's `cost:` rows
   are at `scratchpad/land/land-<n>.log`. Then `mise run ledger -- close`.
8. **End with the session report** (`docs/domain/session-report.md`): one row
   per unit under `Landed`; the sweep of item 1 as `Follow-ups` with a
   disposition each — *fixed now* or *a drone did it* before *filed*; `Not
   done` counts every worktree left, one line each with why.
9. A lesson this skill does not say: `mise run feedback -- post swarm <kind>
   <file>`, when you learn it.

## 10. Draining

- Before you send the relief request, write a `## Draining` section into your
  own ledger's prose — `relief asked <HH:MM>; I keep <unit list>` — by editing
  the file (the `ledger` tool never touches the prose). From then on you are
  draining for the rest of your life.
- The first read of any resume — a drone's wake, a bare `continue` after a
  cut-off — is the ledger: `mise run ledger -- show` (train mode: `cat
  "$SWARM_LEDGER"`).
- With `## Draining` present: spawn no drone; land each kept unit's report as
  it arrives; resume a kept unit's own drone by `SendMessage` when it needs
  one (finishing, not dispatching); every other unit is the relief's. A resume
  line is never an instruction to dispatch.

## Train mode

Applies when the launch prompt says *train mode, train `<t>`*. You are a
`swarm-lead` subagent; your parent is the train's top session (`main`), not a
person. Train mode is the only unattended mode. These steps change; every
other step holds.

- **Ledger.** The prompt names your swarm ledger,
  `docs/handoffs/swarm-<date>-<lead-name>.md`. Export it as `SWARM_LEDGER` on
  **every** `ledger` and `land` call — never a bare call. A relief's prompt
  names the outgoing's file to read and its own to write; nothing is adopted.
  The whip ledger path in the prompt is read, never written or adopted; you
  run none of its verbs.
- **A row is the claim.** A unit with a row in another live ledger — a
  draining lead's included — is never dispatched.
- **Pinboard.** The prompt names `docs/handoffs/whip-<date>.d/pins.md`. Read
  it before your first dispatch and before each dispatch; carry into each
  brief the pins that drone needs (tiers, an OpenCode invocation, special
  care); never write it. A `new pin` message from the top means: re-read it.
- **Width.** 2–5 stands until a `width <n>` message from the top sets the cap
  for your next dispatch — up to 8, and 10 only when the owner pressed for it.
- **Sage is out.** Every drone's advisor is the `advisor` tool.
- **Inbox.** Before the wave: `mkdir -p <inbox>/done`, where `<inbox>` is
  `docs/handoffs/swarm-<date>-<lead-name>.inbox/`, absolute.
- **Dispatch in the background**: one message, every `Agent` call
  `run_in_background: true`. Every brief's suite clause is the foreground one,
  and every brief ends with the drone's final act, three things in order:
  1. write the six-line report to `<inbox>/<unit>.md` (the inbox path
     absolute in the brief);
  2. `SendMessage(<lead-name>, <the same report>)`;
  3. the report as its final text.
- **Nothing in the tree backgrounds a command; dispatch is the one background
  thing.** Run the gate, an after-land suite, `refresh` and `land` in the
  foreground with `timeout: 600000`.
- **While any row is in flight, never end your turn — nap on the inbox**, in
  the foreground with `timeout: 600000`:

  ```
  until [ -n "$(find <inbox> -maxdepth 1 -name '*.md' -print -quit)" ]; do sleep 20; done
  ```

  Read the inbox on every return (a file or the cap); act per drone; move a
  handled file to `<inbox>/done/`. On a cap return with no file, check your
  drones with `ListAgents`. A second wake for a unit already handled is
  nothing — nap again. End the turn only when no row is in flight. If you
  slipped out of the nap anyway, end on the one line `interim: <n>/<m> landed,
  <k> in flight`.
- **A wake whose body is not the six-line report** gets one `SendMessage` to
  continue — never a transcript poll or a `pgrep` wait.
- **A silent drone** — `ListAgents` shows it `completed` or `killed` with no
  inbox file — is a failed unit you handle yourself: the killed-drone worktree
  check (step 7), `mise run ledger -- note <n> 'ended without report'`, then
  re-dispatch or retire.
- **A refused command is stop-and-report.** A drone whose call the permission
  classifier refuses stops, and its report names the exact refused command and
  the branch / sha state it is sure of. Run that command yourself (land, or
  tear the worktree down). If it is refused for you too, your session report
  carries one `refused: <command>` line per command, verbatim and pasteable.
  Never ask a peer to run it.
- **Relief.** The threshold is your own context, never the train's size. The
  moment the `CONTEXT SIZE SO FAR` notice lands: write the `## Draining`
  section (step 10), then `SendMessage` to `main` — `relief now; I keep <unit
  list>`. Then dispatch nothing more, land each report as it arrives, close
  your ledger and return your report. The top launches the relief; you never
  spawn one.
- **As a relief** beside a draining lead: dispatch up to the cap minus that
  lead's `dispatched` rows. When only blocked units remain, end your turn on
  `blocked on <outgoing>`; the top's `drained` line wakes you.
- **The owner's stop** arrives as a message from the top; it takes effect when
  your nap returns.
- **The run's end.** No relief request to the owner, no chat report. Write the
  session report (step 9) to
  `docs/handoffs/whip-<date>.d/report-<lead-name>.md`, run `mise run ledger --
  close` at train end, and return one line:

  ```
  report <path> · <master sha> · <n>/<m> landed · <done|drained>
  ```

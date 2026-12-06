# Swarm — charter

The design behind `.claude/skills/swarm/SKILL.md`. The skill is derived from
this; change the wish here, then re-derive the file. See
[README](README.md) for the protocol. Sibling charters: [drone](drone.md)
(the leaf), [swarmify](swarmify.md) (the gate that feeds this).

## What swarm is for

Swarm is the **orchestration** skill: one session holds the DAG of `Ready`
issues, dispatches each unit to a `drone` in its own worktree, reviews what
comes back, lands it, gates the train, pushes. `relay` is this at wave size 1
and `relief` is the fresh session that takes a swarm over — both keep their
own skills and point here for the laws. The skill is a Claude Code skill;
the opencode column it once carried described a harness this repo has no
config for and is gone.

The three things the orchestrator alone can do — and the only things it
should spend its context on — are: **hold the DAG**, **gate the train**,
**decide** (tier, fence, merge/resume/abandon). Reading, grepping, typing and
verifying are all delegated downward.

## The cost model

Two contexts compound. The **lead's**: every downstream turn (review, land,
next dispatch, reply) re-sends a context that has kept growing, so the last
5% of a swarm costs more than the first 50% and low-at-launch is what buys
the room to land the last unit. The **drones'**: covered by the drone
charter — the lever there is the integral Σ(context × turns), and the
biggest input to it is how much orientation the *issue* already carries,
which is swarmify's job, not the brief's.

The lead's cost per unit is a count of **wakes** — every drone stop wakes
its spawner whatever it wrote — times the context at each wake. With the
lead reviewing and landing, a clean unit is **two wakes** (the report, the
land). That is the shape chosen here, over the one that made a persistent
Fable land: the mechanical step is not where a Fable earns its seat, and its
context compounded across every drone's questions. The drone-side
arithmetic decides the advisor cap: one `advisor` call at context *c*
costs ≈ 5*c* sonnet units; Sage costs ≈ 20–25k Fable per unit ≈ 100–125k
sonnet units, mostly cache reads. So `advisor` beats Sage on price only
at small context — the plan call, which is why it is the default. The
done-call (no Sage) is dearer in tokens than the lead reading a diff; what
it buys is the lead's context, the run's scarce resource: every page the
lead reads is re-read at every later wake and brings its 150k line closer.

Everything is measured after the fact by `mise run agent-cost` (`priced`
column, sonnet units) and logged per unit in the ledger — the lead's own
session included, via `--main` (2026-09-30: a swarm lead and a concurrent
main session each blamed the other for the window; the subagents alone
measured 18.1M priced against a main session's ~1–3M, and until `--main`
existed only one side could be measured); the tier heuristic
and the per-unit budget are tuned from those rows, never from memory. The
rows so far say the tier default is opus, not sonnet: on medium units a
Sonnet drone integrates 3–4× the context (Σctx) of an Opus drone doing
comparable work, in 2–3× the calls, and lands at the same or higher
`priced` — the per-call discount is eaten by call count. Sonnet wins only
on **small or dumb units** — a small unit with an existing named test, or
mechanical churn where rigor buys nothing (owner, 2026-09-30: "Opus is more
rigorous, more effective, but loses at dumb mechanical churn").

A rate-limit-window percentage is a **snapshot unit**, never a comparable
one: the window's size moves with Anthropic's promotions ("more Claude Code
limits during …"), so an identical token cost reads as a different % on a
different week. The corpus keeps its dated %-rows as history only. The
comparable unit is `mise run agent-cost`'s `priced` column (sonnet units)
logged per landed unit in the ledger — every landing's `cost:` rows are on
disk at `scratchpad/land/land-<n>.log` (#920), so filling the ledger is a
`cat`/`grep` away, not a re-derivation.

## Laws

**Gate**

1. **Pre-decided, decomposable, mechanical, unattended, affordable.** Every
   design question is answered on the issue (it is `Ready`, or it is not
   swarmed); the work comes apart into units a drone can hold; a failing
   test or exact spec defines done; nobody needs the owner mid-flight; the
   budget (law 6) fits. Any failure → `warp` the single highest-value issue
   instead.
2. **A unit that builds a new surface — a file its acceptance needs that does
   not exist — is a whole-issue unit, opus-tier, reviewed like a feature.**
   A draft that exists but was never run is *not* that: `mise run check` plus
   its own test file, two minutes, settles which.
3. **Three or more deliverables in one unit is a split**, done before
   dispatch, never left to a drone. Sizing is swarmify's job (owner,
   2026-09-30: "load balancing sounds like a swarmify job indeed" — since
   2026-10-11 spec's law 16, which sizes every child before `Ready`); the lead keeps a **size net** at
   dispatch: a unit expected to exceed ~40 calls or ~120k context is split
   before dispatch. The net's numbers are the 09-30 lead's proposal adopted
   as a tentative default, not an owner call: ~40 expected calls is half the
   80-call hard stop of law 12 and ~120k leaves room under the ~150k that
   spec's law 16 sizes a child to finish in; a unit that already
   *looks* like it needs the whole budget will blow it.

**Sizing and the lead's budget**

37. **A unit's size is re-measured before it is split.** Before the lead
    splits a unit or counts it large, it re-runs the issue's own count or
    grep once — the issue's estimate was written against an older `master`
    and may be stale (a planned split of "~101 sites" was 26; Ready issues
    had already landed). A drone's `stale spec` in `NOTES:` is the signal to
    re-run the counts of the rest of the same hub before dispatching from
    it. One command, not a judgement.
4. **Workers: 2–5, never ten.** Prefer landing four issues to starting
   twelve. Cluster by shared context first (one drone, several units, hot
   context), partition by file second; fewer drones wins. **Train mode**
   is the one exception: a `width <n>` message from the top
   ([swarm-train](swarm-train.md) law 31 — the top projects the usage
   windows and widens only into a surplus) sets the cap for the lead's
   next dispatch, up to 8, and 10 only when the owner pressed for it;
   without one, 2–5 stands (owner, 2026-12-06: *"up to 8 except maybe 10
   even if user really presses"*).
5. **Per-unit cost is the ledger's number.** Ask the owner for the remaining
   window as one figure; price the wave from the last run's `agent-cost`
   `priced` per landed unit, tier-adjusted. No fixed percentage.
6. **A lead dispatches until its own context passes 150k, then nothing
   new.** The trigger is the hook's first `CONTEXT SIZE SO FAR` notice,
   which fires at 150k — one number for every lead model, no per-drone
   deduction, no margin below it. Owner, 2026-10-17: _"leads don't do
   *that* much, they should just stop adding new ones when over 150k."_
   At the notice the lead dispatches nothing new,
   requests relief at once (the request lines are under *Exact
   strings*), and drains the drones it still has — reviews and lands each
   report as it arrives. Duplicate dispatch — a drone replying "already
   done" — overrides the number: the lead is past its useful context now.
7. **A stop from the owner outranks everything, including spawning.** The
   response is to go quiet — no dispatch, no merge, no test, no review —
   and, if a relief session has named itself, to owe it exactly one wake
   per in-flight drone: on each report, update that drone's ledger row and
   `SendMessage` relief one line. Drones are never redirected to relief's
   address: their reports reach the outgoing regardless, so its wake is the
   relay and a redirect only adds an address every drone must learn.

**Roles**

8. **The drone's advisor is the `advisor` tool** (Fable — two tiers above a
   Sonnet drone, one above the Opus lead), named in the brief with three
   moments. **Plan**: after orientation, before the first edit — the
   drone's context is smallest there, so it is the cheapest call and the one
   that saves the most. **Stuck**, at most once — a state, not a count: the
   drone can no longer state what it believes is wrong and what the next
   attempt will show, and is throwing things at the wall; tripping over a
   typo or a wrong path is not stuck. **Done**, only when no Sage runs: the
   advisor reviews the diff instead of the lead reading it. A call costs
   ~5× the drone's context in sonnet units, which is why the plan call is
   the default and the other two are conditional. A Sonnet that spent its
   stuck call, or `PULL`ed on something that was not a fork, is logged as a
   mis-tier. Its answer is one message:
   the straight route, or "stop — report `PULL`" when the unit hits an
   unresolved fork or a wall; a `PULL` takes the unit off the run and back
   to `Needs design`, and what it blocks is not dispatched. The advisor sees
   only the drone's context, so the done-call checks the unit and the lead
   still checks what spans units. `agent-cost` prices each advisor call and adds it to
   `priced`, so the Sage-vs-advisor comparison is on one axis.
9. **The lead reviews and lands.** `git -C .worktrees/<slug> diff --stat
   master..HEAD` for the fence on every unit;
   the full diff only where the cross-unit overview is what's checked (a
   shared seam, anything a player would notice) — a drone's done-call
   reviewed the rest, cheaper than bloating the lead's context; one
   `advisor` call per wave for the judgement, not per unit; `mise run land`
   from the lead's own cheap context. Never resume a deep-context drone to
   rebase, merge or land.
10. **Sage is opt-in, and never lands.** At four or more concurrent drones,
    or an absent owner, spawn one `sage` agent (`Agent` with
    `subagent_type: "sage"`, `name: "Sage"`; its standing brief is the
    agent file, the prompt names the swarm ledger and the units in flight)
    as reviewer and advisor; drones then ask
    Sage instead of `advisor`. **`approved` goes back to the drone**, which
    carries it in its report (`NOTES: Sage approved, 2 exchanges`), and the
    lead lands off that report — N wakes, unchanged. Sage messages the lead
    only for exceptions (a second failed land, a cross-unit conflict, a
    mis-tier) and one `REVIEWED:` list at the end. Sage runs nothing that
    mutates the repo.
11. **The planner fork is a fallback, not a shape.** A `Ready` issue already
    carries its reading list, seam map and stubs; a Sonnet lead can dispatch
    from it directly. A throwaway Opus planner subagent is for the run where
    the issues are not that well specced — then it writes the DAG and briefs
    and dies, and the fix for next time is a better swarmify pass.

**Dispatch**

12. **The brief is bare.** Issue number(s) and hub; owned paths (the fence,
    *including* scenes and boards that reference the changed system); seams
    this run (who owns what, the seam's sha); tier; "your advisor is the
    `advisor` tool" (or Sage); a turn/time budget as a HARD stop that
    budgets the *first report* ("do not take call N+1"), with a small fixed
    allowance per review round and a two-round cap — one number for the
    whole unit is never honoured once a reviewer asks for changes, and no
    drone counts its own calls anyway; "commit early and often, even
    partial" as its own
    line; the three suite clauses if a full suite is allowed at all — *once,
    only after `test:dir` is green; in the background, then END YOUR TURN
    (the harness resumes you on exit); report its verdict line* — else
    "never the full suite" (train mode swaps the middle clause for the
    foreground run, law 32). The second brief of a collision pair — two
    units touching the same file in sequence — names the first's landed
    sha. The *Worktree* line (law 38) names the absolute repo root.
    Nothing the issue already says, nothing the
    drone already carries — and **the skill itself holds the digest of
    what a drone carries plus the report shape it returns, so the lead
    never opens `.claude/agents/drone.md`** (owner, 2026-09-27: "if you
    needed to read the drone contract that's a failure of the `swarm`
    skill"). The digest mirrors a file the lead will now never read: a
    change to the drone agent re-derives it. It is, exactly: a `drone`
    makes its own worktree (`mise run worktree:new -- <slug>`) before any
    edit, so no `isolation` parameter; reads the issue once, writes only
    owned paths, reads anything; `git add`s by explicit path, never
    stashes, never lands, never writes `Closes #n`; writes a named test RED
    first and confirms it ran, and authors no test for an exact-spec /
    visual / tuning unit; holds "pre-existing failure" as a claim and notes
    it; has a coherent commit by ~150k, retires on a blown budget with a
    successor brief on the issue, never finishes past the stop; calls the
    `advisor` tool only when the brief names it, never the user; defaults
    an open number as a knob, not a doubt; batches shell commands, never
    polls or idles, verifies on the ladder `check` → `test:one` →
    `test:dir`; ends its turn with its report as its final text — spent
    once it has reported.
13. **Brief in `prompt`; `name` for addressability; `subagent_type: "drone"`;
    `model` mandatory and equal to the ledger's tier.** No `isolation`
    parameter — the drone makes its own `mise` worktree. If a drone idles on
    its prompt, one `SendMessage` nudge, then the file-pointer brief is the
    fallback shape; log the idle in the ledger.
14. **Before every dispatch, in one Bash call: the ledger row, the kanban
    claim, and `mise run issue-drift -- <n>`.** The ledger (`docs/handoffs/
    swarm-<date>-<HHMM>.md`, gitignored, ≤1.5k tokens, read with `mise run
    ledger -- show` — never a path built from a date) is the at-most-once record
    and the relief briefing, and **its roster is written by commands, never
    by the lead remembering**. Its handle is the lead-session lineage in its
    header, never the date or an mtime: every `ledger` verb resolves to the
    file whose lineage holds the caller's session, so `/swarm` always starts
    its own run and another live ledger on disk is never a relief trigger —
    **the verb decides relief** (`/relief` runs `ledger -- adopt`, which
    appends to the lineage), and the run ends with `ledger -- close`, which
    archives it: `mise run ledger -- dispatch <n> <drone>
    <tier>` in the dispatch call (creates the file for a new run, prints the
    roster back so the read is free), `mise run ledger -- report <n>
    --branch <slug> [--plan] [--stuck] [--pull]` in the collect call, and
    `mise run land -- <branch> --closes <n>` writes the `landed <sha>` row itself;
    `ledger -- note <n> '…'` appends to a row's notes without touching its
    state (an idle, a poison line), since relief classifies units off the
    state column. The roster carries per unit the three advisor moments of law 8 as PLAN /
    STUCK / PULL columns plus `adv` / ctx / calls / priced from
    `agent-cost`; the prose under it (queue order, carried items, open
    owner calls) stays the lead's. The 09-30 run kept no ledger until the
    owner asked and then rebuilt it from transcripts: the skill's dispatch
    step only *read* the file (`cat … 2>/dev/null`, which also hid that it
    was missing) and "rewrite in place" was a prose bullet. Not a clerk
    teammate: the failure was remembering, not writing — a clerk still needs
    the lead to remember, and each of its replies wakes the lead. `mise
    gh-project -- status <n> in-progress` claims the issue; `issue-drift`
    is silent when the issue's stamped reading list still holds, prints
    the drifted entries otherwise (then one `Explore(model: haiku)`
    re-verifies them before the brief is written), and says `no stamp` on a
    pre-charter issue. Orientation is one Bash call before any of it:
    `mise run ledger -- show`, `mise gh-project -- list`, `git -C <repo>
    worktree list`, `ls .claude/worktrees/`.
15. **Shared contracts land on master first.** A seam every unit overrides,
    a registry every unit appends to, a `.tres` every unit touches — the
    lead commits it before spawning; drones branch from the tip.
16. **One wave per message.** All `Agent` calls for a wave in one message;
    act on each completion as it arrives, never batch reports.

33. **A split shares one brief file.** When the lead splits one issue
    across drones, it writes one `docs/handoffs/swarm-brief-<n>.md`
    (gitignored) with the common part first and one short section per
    drone; each drone's `prompt` is the file path plus its section name, and
    the file's first line says whether the issue is still the spec (a split
    of a `Ready` issue: it is — the drone views it as usual) or the brief
    replaces it (the planner shape of law 11). Owner, 2026-09-30: "lead
    could split and write shared prompts -- 1 output consumed by >1 could be
    targeted at different parts while most is the same". It saves the lead's
    output tokens and keeps the parts consistent; the drones' read cost is
    unchanged.

38. **A drone runs `worktree:new` from the repo root.** `mise run
    worktree:new` itself creates under the main checkout's `.worktrees/`
    and branches from `master` whatever its cwd, but it runs the copy of
    the task in the checkout it is invoked from: a bridge worktree cut
    before that fix runs its own stale copy — branching from its HEAD,
    nesting under itself — until it is rebased. So the brief's *Worktree*
    line still names the absolute repo root to run it from; nothing else
    is the drone's to check. **Why:** 2026-11-12, three of six drones
    nested their worktrees under the bridge, one branched a day behind
    `master`, one got a doubled `wt-wt-` prefix; the tool fixed all three
    2026-12-06, and the ancestor check and reset this law carried until
    then are retired.

39. **Train mode: no `relief now` with nothing to hand over.** At the
    context notice a train-mode lead whose kept units would be every unit
    of its train not yet landed — nothing left undispatched — sends no
    `relief now`: it finishes its train as law 32's ordinary end, lands
    what is in flight, and reports `done`. A relief exists to take units
    over (swarm-train law 33, whose steward answers `none` to a relief
    that would take nothing). **Why:** run of 2026-12-06, lead-a asked for
    relief keeping the last of eleven units; the relief loaded ~42k,
    blocked on it, and woke to 0 units.

31. **Retired 2026-10-12: whip relay mode** (#1578; ADR 0056,
    `docs/adr/0056-overnight-runs-are-one-session-over-a-subagent-tree.md`). It swapped the lead's three
    human-facing moments for three whip verbs under a `--bg` relay; the
    relay transport is removed and train mode (law 32) is the only
    unattended mode. The number stays so the laws still diff.

32. **Train mode is a report-address swap too.** When the launch prompt
    says *train mode, train `<t>`* (see [swarm-train](swarm-train.md), laws
    4, 12, 13), the lead is a `swarm-lead` subagent whose parent is the
    train's top session, not a person, and four things change (owner,
    2026-10-10). Drones go out
    **in the background** — law 16's one message, every `Agent` call
    `run_in_background: true` — and every brief's final acts are two, in
    order: the six-line report written to `<inbox>/<unit>.md` (the lead's
    inbox directory, `docs/handoffs/swarm-<date>-<lead-name>.inbox/`, named
    absolute in the brief), then the report as text — never a
    `SendMessage` to the lead (swarm-train law 4: a background subagent
    never receives its own background children's reports by itself, the
    inbox file is the lead's wake, and drones skipped a `SendMessage` act
    as a duplicate of the handback), so the lead acts per drone and a
    wake for a unit already handled (the drone's ordinary report) is
    nothing — nap again while any row is in flight, end the turn only
    when none is. **No whip verbs**: the top carries the
    transport, so the lead reports by **writing** this charter's session
    report to `docs/handoffs/whip-<date>.d/<lead-name>-report.md` (with
    the `Write` tool; the name leads with the lead's own because the
    harness refuses a subagent's `Write` of any basename matching
    `^(REPORT|SUMMARY|FINDINGS|ANALYSIS).*\.md$` — swarm-train law 32) and
    **returning** one line, `report <path> · <master sha> · <n>/<m> landed
    · <done|drained>` (swarm-train law 32: the top never reads a report;
    a steward does), asks for relief the moment the context
    notice lands by `SendMessage` to the top — `relief now; I keep <unit
    list>` — then dispatches nothing more, lands each report as it arrives,
    closes its ledger and returns its report (the top launches the relief —
    one the lead spawned would be its own child and die with it,
    [relief](relief.md) law 6; a relief dispatches beside the draining
    lead up to the cap minus its `dispatched` rows, and when only blocked
    units remain ends its turn on `blocked on <outgoing>` until the top's
    `drained` line wakes it — swarm-train law 10; with drones in flight it
    never ends its turn but naps in the foreground on its inbox directory,
    `for i in $(seq 27); do [ -n "$(find <inbox> -maxdepth 1 -name '*.md' -print -quit)" ] && break; sleep 20; done`
    with `timeout: 600000` — its cap is the loop's own nine-minute
    bound, since a loop that reaches the harness's 600 s limit is
    auto-backgrounded, a backgrounded command the tree forbids — reads the inbox on every return (file or cap),
    moves a handled file to `<inbox>/done/`, and on a cap return with no
    file checks its drones by `ListAgents` — swarm-train law 23; only a
    lead that slipped out of its nap ends on the one line `interim: <n>/<m>
    landed, <k> in flight` — swarm-train law 22),
    and runs `mise run ledger -- close` at train end. **Sage is out**
    for the tryout (tentative — the pass's call, swarm-train law 13): its `APPROVED` line goes to `main`, which in a tree is
    the top, and a sibling resume is unprobed; drones' advisor is the
    `advisor` tool. The owner's stop arrives as a message from the top and
    drains when the lead's nap returns, nine minutes at most. A tree's leads all share the top's session id
    (probed, 2026-10-10), so the ledger tool's session lookup is never
    consulted in a tree: the lead's prompt names its swarm ledger,
    `docs/handoffs/swarm-<date>-<lead-name>.md` (swarm-train law 20), and
    the lead exports it as `SWARM_LEDGER` on **every** `ledger` and `land`
    call — a bare call would land in whichever lead's file is newest. A
    relief's prompt names the dead outgoing's file to read and the relief's
    own to write (swarm-train law 10); nothing is `adopt`ed, and the whip ledger path in the prompt
    is read, never adopted. A row before dispatch is the claim (law 14,
    swarm-train law 21): a unit with a row in another live ledger — a
    draining lead's included — is never dispatched. **Nothing in the tree
    backgrounds a command; dispatch is the one background thing**
    (swarm-train law 16, run #1540): a subagent's turn end is its report,
    so the lead runs the gate suite and `land` in the foreground (~1 min,
    `timeout` 600000) and every brief's suite policy is the foreground one
    — a drone that backgrounded a baseline ended its turn early, its lead
    polled the transcript, and a lead that reported with a suite wait still
    running re-notified the top half an hour later. A wake whose body is
    not the six-line report gets one `SendMessage` to continue, never a
    transcript poll or `pgrep` wait (the inbox nap of swarm-train law 23
    is the one sanctioned sleep loop); a drone that ends
    without its inbox file is silent: one `ListAgents` shows it `completed`
    or `killed` with no inbox file, and the lead treats it as a failed unit
    itself — law 24's worktree check, `mise run ledger -- note <n> 'ended
    without report'`, then re-dispatch or retire — the top's stall tick is
    only the second net. The lead makes the inbox before the wave: `mkdir
    -p <inbox>/done` (absolute path).
    **The relief threshold is the lead's own context** — law 6's 150k —
    never the train's size (swarm-train law 15: a
    lead's limit is its context, not its train); what train mode changes is
    the moment, the notice itself rather than the next boundary. Three
    more train-mode duties (swarm-train laws 25, 28, 31, 2026-12-06):
    **a refused command is stop-and-report** — a drone whose call the
    permission classifier refuses stops, and its report names the exact
    refused command and the branch/sha state it is sure of; the lead runs
    that command itself (lands or tears the worktree down), and if it is
    refused too, its session report carries one `refused: <command>` line
    per command, verbatim and pasteable — never a peer asked to run it
    (three runs, 2026-10-14/16, left a fix and eight worktrees stranded).
    **The pinboard** — the launch prompt names
    `docs/handoffs/whip-<date>.d/pins.md`; the lead reads it before its
    first dispatch and before each dispatch, carries into each brief the
    pins a drone needs (tiers, an OpenCode invocation, special care), never
    writes it, and treats a `new pin` message from the top as "re-read
    it". **Width** — a `width <n>` message from the top sets law 4's cap at
    the next dispatch. Every other law holds.

34. **A draining lead knows it is draining, across any resume.** Before it
    sends `relief now; I keep <unit list>` (law 32), the lead writes a
    `## Draining` section into its own swarm ledger's prose — `relief asked
    <HH:MM>; I keep <unit list>` — so the state is on disk before the
    message that makes it true (the `ledger` tool never touches the prose).
    From then on it is draining for the rest of its life. The check has two
    homes: it is the **first thing law 14's pre-dispatch Bash call does**
    (the draining guard under *Exact strings* → no dispatch), and the
    first read of any resume — a drone's wake, the top's bare `continue`
    after a cut-off — is the ledger. With a `## Draining` section present
    the lead spawns no drone, lands each kept
    unit's report as it arrives, resumes a kept unit's own drone by
    `SendMessage` when that drone needs one (finishing, not dispatching),
    and treats every other unit as the relief's. A resume line is never
    read as an instruction to dispatch; `continue` is enough (owner,
    2026-10-16: "`continue` should be enough, a draining lead should *know
    what it is doing which is draining*"). **Why:** the drain was a
    decision held only in context; a session-limit cut-off and a bare
    `continue` lost it, and the resumed lead dispatched four units the
    relief already held rows for — two duplicate branches deleted, a relief
    drone duplicating landed work. The fix is the lead's, not the top's
    message ([swarm-train](swarm-train.md) points here).

**Collect and land**

17. **Read reports, not diffs.** A report is six lines, the drone agent's
    own shape, which the skill quotes exactly so the lead never opens the
    agent (law 12): `BRANCH: <slug>` · `FILES: <paths touched>` · `TESTS:
    <what ran, what is green>` · `DID: <one line>` · `COST: ctx <k>, calls
    <n>, exchanges <n>` · `NOTES: <follow-ups, poison: lines, Sage approved
    N exchanges, PULL>`. `COST:` (ctx, calls, exchanges) is the drone's own count, so the lead can judge resume vs retire without waiting for `agent-cost` (owner, 2026-09-17: "drone must report ctx size or tool call count if known in report. Helps judge"); a wall of text is a
    drone-contract violation, not something to summarise. `COST:` runs 2–3×
    under the priced count (three drones, 2026-11-12: ~41 / ~63 / ~57
    self-reported against 133 / 120 / 118 priced), so it is a resume-vs-retire
    hint only: sizing the next unit and setting a brief's HARD stop read the
    ledger's priced `calls` / `ctx` columns (`ledger -- show`), never the
    report's line.
18. **Per report: fence, content, tests — then branch.** Land it; fix a
    one-liner yourself then land; resume the drone with a sharp diagnosis;
    pull it — a `PULL` or a fork, back to `Needs design` per law 8 (`mise
    gh-project -- status <n> needs-design`; owner,
    2026-09-30); or stop — the same blocker twice with no fork, `mise
    gh-project -- status <n> in-review` with a one-line `gh issue comment
    <n> --body-file <file>` — and serve the rest of the swarm.
19. **"Pre-existing failure" is a claim.** Check against a real `master` run
    (`mise run test:one -- <script>` in the main checkout) before landing
    over it. The same check runs when the lead's own `land` goes red on a
    test outside the unit's files: run that test on `master` first — it is
    either master's own breakage (an earlier land, a host quirk) or a
    reach the unit's `test:dir` did not cover, and the two are handled
    differently (law 36).
20. **`mise run land -- <branch> [--closes <n>]` is the only way onto
    master.** Serial by `flock`; rebases in the worktree; `check` +
    `test:dir`; `--closes` only on the final branch of a multi-unit issue.
    A non-zero is handed back to the drone once; twice is a stop. Its
    verdict is the exit code or a `LANDED` / `✗` line — a filter on its
    output must match both (`grep -E 'LANDED|✗|ERROR'`), never success
    alone. `land` itself refreshes the worktree's class cache after its
    rebase when the rebase brought in a `class_name` the cache lacks, a
    moved asset, a re-keyed `.uid` or a newly imported asset, and its test
    step is red when it prints `! collected … reported` or `Ignoring
    script` — so a stale-cache red and a parse-skipped test file both stop
    at the unit's own land, and a red `check` after that refresh is the
    drone's strike like any other. **Why:** repeated stale-cache reds and a parse-skipped test file passed by a green land
    (2026-10-19 … 2026-11-22) were mechanised into `land` 2026-12-06; the
    hand-`refresh`-and-re-land retry this law carried until then is
    retired.
21. **The full suite runs once per train** (plus law 36's after-land run
    for a contract-changing unit), after every branch of the batch
    is fast-forwarded, and only when the batch is runtime-observable
    (`.gd`/`.tscn` changed) — `check` for a scripts-only batch, nothing for
    docs. Red train → bisect by `test:dir` on merge points.
22. **Every suite verdict is read with its run-health line**: `! collected
    <N> scripts but <M> reported` is a red gate, always — a test file that
    failed to parse is a test that silently never ran, and `check` does not
    see it. **After a new `class_name` lands, also compare the gate's
    script count with the previous run's**: a missing or unstaged `.uid`
    is a test that silently never ran, and no cache predicate sees it. A unit that renames across the tree or lints it gets that line
    asked for in its brief's suite clause (*report the collected and
    reported script counts*), since a rename is what makes a local collide
    with a member. The test cache needs no hand `refresh`: `mise run test*`
    and `land` (law 20) refresh it themselves on `class_name` drift.
36. **A unit that changes a contract gets the full suite right after its
    land**, before the next unit lands: a report whose `DID:` changes a
    widely-called signature, a default or constant, an ordering, or an
    eligibility or guard rule. `land`'s `test:dir` covers only the touched
    directories, and the tests such a change breaks live elsewhere — found
    later, they surface under the next unit's land as its failure. The
    suite is the gate's command (law 21; foreground in train mode), run
    once at that point; the train's gate still runs at the end. A red there
    is the unit's: re-point the characterization tests, don't delete them.
    **Why:** two trains (2026-10-17, 2026-11-05) landed a signature change
    and a new guard green on `test:dir`; three and one tests outside broke,
    one a silent parse skip, and two more units landed on top before the
    train gate found them.
23. **`Closes` fires on push** (`git -C <repo> push origin master`). Then
    `mise gh-project -- hygiene --fix` once,
    which derives every hub. A blocked unit goes back to `ready` (`mise
    gh-project -- status <n> ready`) with a
    comment; never `in-progress` with nobody on it.
24. **A killed drone's worktree is checked before it is written off**: `git
    -C .worktrees/<slug> log master..HEAD` + `status --porcelain`; commit
    what is there by explicit path as `wip(...)`; the two-minute
    discriminator of law 2 decides done vs rewrite.

**Teardown and hygiene**

25. **Tear down only a drone that has reported and will not be resumed,
    and never ahead of its land if it will land**; `worktree:rm` then
    `branch -d` (never `-D` until you know why `-d` refused). A branch
    whose worktree is gone lands from a cold detached tree that is red on
    every class. A stray worktree found at orientation (`.claude/worktrees/`
    included) is deleted, not carried as an owner question, once its branch
    is merged or nothing in it is worth mining — owner, 2026-10-01:
    "worktrees if merged or nothing of value left to mine from -> always
    delete".
26. **Always `git -C`**, never a bare `git` after a `cd`; explicit-path
    `git add`; `checkout -- .` a worktree that cold-imported before
    rebasing; re-read `master` before concluding a merge misbehaved — it
    moves under you. A conflict the lead resolves by hand in a shared
    `.tres` (a serial lane's pool) is checked block by block: each
    `[sub_resource]` is whole after the resolve, since a hunk whose
    trailing lines are common context drops them from one side when ours
    and theirs are concatenated. A branch cut from another unit's unlanded
    head is moved with `git -C <wt> rebase --onto master <old-base>` once
    that unit lands, or `land` replays the other unit's commits and
    conflicts.
35. **The lead sweeps its run's worktrees before its final report.**
    `mise run worktree:ls`, then per worktree the law 24 check (`log
    master..HEAD` + `status --porcelain`). **Its own** — a branch one of
    its drones reported, or a `.claude/worktrees/agent-<id>` whose id is
    one of its subagents' — landed or merged → `worktree:rm` then `branch
    -d` (law 25); dropped or killed → kept only if something in it is worth
    mining (committed `wip(...)`, named in the report), else removed.
    **Anything else** with nothing ahead of `master` and a clean tree is
    removed too, but only by a lead with no other lead live — the last lead
    of a train, or a standalone swarm: a fresh drone of a live relief or
    sibling looks exactly like that, so a lead with a live peer touches
    only its own. The report's `Not done` counts every worktree left, one
    line each with why. A draining lead sweeps at its own final report, not
    at `relief now`: the notice is the moment its context is scarcest. One
    cut off before its report never sweeps; its relief's orientation is the
    sweep (relief law 1, law 25's stray). **Why:** run 2026-10-16 ended DONE
    19/21 with 8 worktrees open, all still there the next morning; law 25
    covered a reported drone and a stray found at orientation, and nothing
    named who sweeps the run's own — the next run's orientation paid for
    it, or nobody. Six of the eight were harness `agent-*` worktrees whose
    branch names match no ledger row, hence the second clause.
27. **Never acknowledge a finished drone**; never infer from an idle that a
    drone's background command finished; relay reports in your own words,
    never paste diffs.

28. **The lead sweeps `poison:` lines and NOTES follow-ups before the gate,
    and the board is the last resort, not the first.** One-liners it applies
    itself in the main checkout as one docs commit. Anything bounded and
    mechanical — a doc row, a rename, a prune, a missing twin test, a stale
    comment, a `.tres` that should exist: no design question, a drone-unit
    or less — goes to ONE sweep drone appended to the train, on the same
    branch discipline as any unit. Only a genuine fork, an owner call, or
    work past a drone-unit earns an issue, filed through the `spec` skill
    (2026-10-11: one format for every filer; since 2026-10-14 the filing
    stays in `Intake` for the owner, its fork written as a menu). Never a "follow-ups
    from swarm <date>" grab-bag issue: each line in one is a unit the lead
    declined to dispatch. **Why:** on 2026-10-08 the owner found 100+
    `Needs design`/`Backlog` issues filed by swarm leads, a large share of
    them "also do <this obvious small thing>" — filing is cheap for the lead
    and the owner pays it back in triage, which is the one thing a swarm
    exists to spare them. Revisit if a sweep drone blows its budget twice in
    a row — that is the sign the bar drifted up, not that filing is right.

29. **A genuinely hard unit gets a trap list before its drone starts.** For a
    bit-exact transliteration, a solver port, anything where a green suite
    would not catch the wrong answer: ask an idle peer session (`ListAgents`)
    for *where this will break* — not a plan, not a file summary — and (1)
    which files it holds so the drone stays clear. Say "if you're mid-task,
    answer (1) alone". Dispatch without waiting (a list that arrives after
    dispatch goes to the drone by `SendMessage`); the drone reads for its first
    stretch, so a list arriving minutes later still lands before code. Relay
    it verbatim into the brief; anything the peer flagged as *unverified* goes
    to the drone as an open question to resolve by reading, never as fact.

30. **The run ends with the session report** (`docs/domain/session-report.md`).
    First the ledger's `adv` / ctx / calls / priced are filled from `mise run
    agent-cost` (the lead's own session via `--main`; every landing's `cost:`
    rows are at `scratchpad/land/land-<n>.log`), then `mise run ledger --
    close`; the report has one row per unit under `Landed`, and the `NOTES:` sweep of law 28
    rendered as `Follow-ups` with a disposition each — *fixed now* or *a
    drone did it* before *filed*, because small optional work filed "for
    later" is what grew `Needs design` past 80 issues. Same shape for relay
    and relief; whip's renderer emits the same vocabulary as a file. A
    lesson the skill does not say is posted where it is learned: `mise run
    feedback -- post swarm <kind> <file>` ([README](README.md)).

## Exact strings the skill states

The laws cite these by name; the skill carries each verbatim.

- **Issue read** (law 14's orientation): `gh issue view <n> --comments`.
- **Draining guard** — the first lines of law 14's pre-dispatch Bash call
  (law 34), standalone and train mode alike:

  ```
  # train mode: export SWARM_LEDGER=<path from the launch prompt> first, on this and every ledger/land call
  { [ -n "${SWARM_LEDGER:-}" ] && grep -q '^## Draining' "$SWARM_LEDGER" \
    || mise run ledger -- show | grep -q '^## Draining'; } && echo DRAINING && exit 0
  ```

  The resume read (law 34) is `mise run ledger -- show`, in train mode
  `cat "$SWARM_LEDGER"`.
- **Standalone relief request** (law 6): one line to the owner, `relief
  needed; I keep <unit list>` — the owner starts `/relief` in a fresh
  session. Train mode's is law 32's `relief now; I keep <unit list>`,
  by `SendMessage` to `main` (the top) — never when that list is every
  unit of the train not yet landed (law 39).
- **The bare brief** (law 12) — the template, verbatim:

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

  Train mode appends law 32's two final acts after it.
- **Report shape tail** (law 17): six lines; a `PULL` or a stuck stop
  rides in `NOTES:`.
- **The gate** (law 21, and law 36's after-land suite): `mise run test`
  with `run_in_background: true`, then end the turn (train mode:
  foreground, `timeout: 600000`); its verdict read with `grep -E 'failing
  ·|! collected|ERROR task'`.
- **Worktrees** (laws 25, 35): list with `mise run worktree:ls`; check
  each with `git -C <path> log master..HEAD` + `status --porcelain`
  before removing it (a stray too); remove with `mise run worktree:rm --
  <slug>` then `git -C <repo> branch -d <slug>`.

## Frontmatter

`name: swarm`; `description`: *Orchestrate parallel `drone` subagents over
`Ready` issues — hold the DAG, dispatch one fenced unit per drone in its own
worktree, review each report as it lands, land it with `mise run land`, gate
the train once, push. Use when the user says "swarm #<n>" / "swarm #<n>,
#<m>" or asks to parallelise pre-decided work across subagents. `relay` is
this at wave size 1; `relief` takes a running swarm over.*

## Incident corpus

| Date | Where | What happened | Law |
|---|---|---|---|
| 2026-07-30 | field | a named teammate returned "will receive instructions via mailbox" and idled; later runs measured 5/5 and 7/7 idles on the placeholder-prompt shape, 2/2 starts on a file-pointer brief | 13 |
| 2026-08-03 | two runs | one issue ≈ 10–20% of a rate-limit window; shedding six mid-flight drones cost ~10% alone; a run that succeeded came in at ~12%/unit with the formula predicting 1.4× that | 5 |
| 2026-09-17 | #918 swarmify | one stale-text report across the 2026-09-16 swarm's 11 issues; owner shrank the aggregated fix-drone proposal to a token + a lead sweep ("40 lines in drone description for that would be like 38 too many") | 28 |
| 2026-08-05 | settings | `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` confirmed set; checking it mid-session tells you nothing actionable | 13 |
| 2026-08-26 | 5/5 workers | after the mailbox brief, each did one action (the worktree) then idled; one nudge drove whole jobs | 13 |
| 2026-08-27 | a second unit | new panel + new read path + display rule clustered as a drone's second unit ran to ~400k uncommitted and was halted; siblings cost a third | 2 |
| 2026-08-27 | #621 draft | deferred twice as unverified new surface; was substantially complete, one fixture bug — "a commit message is a claim, not evidence" | 2, 24 |
| 2026-08-27 | #627 | a drone's new test `.uid` generated but never staged; green everywhere, one script short; caught only by comparing counts | 22 |
| 2026-08-27 | stop compliance | owner "stop taking turns" at 253k; lead spawned a worker 48 s later and another at ~300k, which ran 260 turns to 319k | 7 |
| 2026-08-28 | owner | "orchestrator holds all the cards, if they merge in 10 commits… then merge all then test once" — the train; 11 suites in one night before it | 21 |
| 2026-08-28 | ledger | 20 commits of scaffolding before `swarm-*.md` was gitignored | 14 |
| 2026-09-08 | brief | two of three suite clauses present; the worker polled ~a dozen times; the lead polled its own gate ~12 times the same day | 12 |
| 2026-09-10 | spend limit | two drones killed in one minute; one had committed nothing and was saved by the lead committing its tree by hand | 12, 24 |
| 2026-09-10 | idle | a lead read a drone's idle as "the test run drained" and nudged it wrong; the godot process was alive | 27 |
| 2026-09-11 | Sage trial | 6 drones, 4 reviews, 5 real findings, one laundered owner quote caught, one 26-minute stall behind a sibling's audit; lead at ~180k reading every diff anyway | 9, 10 |
| 2026-09-13 | wave 2 | no `model` param passed; both opus-tiered units ran as sonnet | 13 |
| 2026-09-14 | postmortem | three of four Sonnet overruns were spec gaps (bundled unit, undeclared scene seams, an interaction hidden behind an adjective) — the origin of the swarmify charter; ≥3 deliverables → split; 80-call budget worded as a HARD stop; second brief of a collision pair names the first's landed sha | 3, 12 |
| 2026-09-14 | addendum | Sage cost ~20–25k Fable per landed unit plus ~30k per successor; owner: "i think Sage does consume a lot compared to `advisor` tool" | 8, 10 |
| 2026-09-15 | smoke | a haiku `drone` with `name` set started on its `prompt` — no idle, 5 calls / 32 s — and saw CLAUDE.md; the idle lore is stale for the typed drone (n=1) | 13 |
| 2026-09-15 | owner | "letting [Sage] do mechanical stuff (merging) instead of just answering implementation questions or rating implementations / acceptance also sounds like a bad idea. it's there mostly to 'be smart' … a drone failing to get a test green should better just ask 1 question instead of making 20 frantic tool calls … that's an advisor who should bring back the calm … or tell them straight: stop trying, retire" | 8, 9, 10 |
| 2026-09-16 | 9 units | Sonnet on medium units: kb 108 calls / Σctx 9.4M / 1.59M priced for 263 lines vs place (opus) 50 calls / 3.9M / 1.61M for a new system; migrate (opus) 1343 lines at 0.23M per 100 lines, the cheapest row; all three 80-call overruns were review-round loops after the first report (108/95/113) | 3, 6, 12 |
| 2026-09-16 | Sage | stalled 28 min: its background Explores' completions notified the lead, not Sage; audits run inline in Sage's own turn | 10 |
| 2026-09-17 | owner | every drone turn-end wakes the lead, so "the only way to avoid [idle wakes] is to let the drone's final turn be a back report to main … the drone is done anyway. If sage disapproves they will report back (or file a new drone), if OK consider it retired or spent" — drones no longer wait for a verdict; `APPROVED <sha>` goes to the lead, findings to the drone; a clean unit is two lead wakes (fence, land). The prior run had ~15 non-actionable lead wakes and 2–3 "waiting for Sage" drone turns per unit at peak context | 10, 13 |
| 2026-09-15 | owner | thresholds "depend on the model … and how much is in flight, if 5 drones working expect 5× the turns taken to settle each, then 150k might already be a lot" → the ceiling formula; sizing "worker cap + ledger Σctx, drop the %-window table"; "the swarm mayve mentioned an issue planner throwaway Opus but our new swarmify skill would (i hope) make that largely obsolete" | 5, 6, 11 |
| 2026-09-09 | #813 | A read-only peer produced 15 numbered traps in one turn; the drone named four it would have gotten wrong, including a sorted-`std::map` banking that was silently wrong only when one edge takes load from two pushed vertices in one substep. | 29 |
| 2026-09-19 | week of 09-14 | per-issue cost fell to ~5.5% of a window (owner, 2026-09-21: "due to updated swarmify mostly (better specs, map and seams provided, a lot less research needed to be done by implementer drones the first 40 tool calls etc)"); ledger 2026-09-19 corroborates: owner window 9% at start → 32% after 5 landed units (≈4.6%/issue). A snapshot, not a trend line — the window size moves with promotions, so compare `priced`, not % | 5 |
| 2026-09-27 | lead | the skill said "read `.claude/agents/drone.md` once"; the lead spent ~2.5k tokens on the full contract (start steps, economy, retiring, Sage flow) to learn what not to put in a brief — owner: "if you needed to read the drone contract that's a failure of the `swarm` skill" | 12 |
| 2026-09-19 | `f9` → `b6` | an Opus lead relieved at its 200k ceiling; the one in-flight drone was drained by redirecting it to the relief session's address — the last handover of that shape; the relief charter replaced the redirect with one outgoing wake per drone (ledger row + one-line ping), since the report reaches the outgoing regardless | 7 |
| 2026-09-27 | 10 units | 10 opus-tier units (two hubs, 3 waves, 4 drones resumed across waves for hot context, 1 Sage, 0 rejects, 16 review exchanges) landed + train-gated in ~40 min wall; owner: "43% of limit used" — a snapshot unit (law 5 text above), ≈4%/unit against 2026-08-03's ~12%/unit; lead finished at ~160k by delegating every sweep | 5, 6 |
| 2026-09-28 | #1179 tier experiment | owner: "try the experiment, ask it to let advisor have a pass when done"; Sonnet on #1179 (new channel + 7 re-pointed tests) vs #1178 (opus, comparable): 123 calls (90 cap) / Σctx 18.4M / 2.48M priced / 48 min vs 45 / 4.2M / 1.74M / 12 min — landed clean, ~40% dearer; overrun blamed on recovering from an early write to the main checkout | 6, 12 |
| 2026-09-29 | 3 sonnet + 2 opus | priced per 100 changed lines: opus 0.19M (#1190) / 0.20M (#1196), sonnet 0.37M (#1191) / 0.70M (#1082); both medium Sonnet units left stale characterization tests the lead re-pointed in the train; the 2-line #1107 leftovers unit at 125k was the only clean Sonnet win → owner, 2026-09-30: Sonnet for "small units or dumb units" | 6 |
| 2026-09-30 | ledger | the lead kept no ledger until the owner asked, then rebuilt it from transcripts; the dispatch step's Bash call only `cat`-ed the file and "rewrite in place" was prose → `mise run ledger` + `land` write the roster | 14 |
| 2026-09-30 | #1222 | ≥4 deliverables dispatched as one opus unit against law 3: 4.21M priced (23% of the run), did not land in its drone's budget; the relief lead finished it by hand → sizing moved to swarmify (law 27 there) with the lead's size net here | 3 |
| 2026-09-30 | lead cost | the swarm lead and a concurrent Fable session each blamed the other for the window; `agent-cost` could only see subagents (18.1M priced) — `--main` prices a main transcript | cost model |
| 2026-09-30 | owner | advisor law redrawn: "we shouldn't underestimate the power of the Advisor tool … so long Sonnet gets the plan right at the right time (and doesn't try 100 failed attempts first) that should help a lot"; a loop is not a count — the target is "i'm throwing things at a wall now", where drones "should raise their finger and be like 'help pls sensei, shed some light'"; with no Sage "a final advisor call might still be cheaper than bloating lead's context; though lead may have more of an overview"; an advisor answering a fork says stop and flag the lead, and the issue is "pulled from the swarm, sent back to the drawing board; possibly issues it blocks removed too" | 8, 9 |
| 2026-10-08 | 9 units | the lead filtered every `land` with `grep -E 'LANDED\|FAIL\|rror\|board'`; a red `test:dir` prints `✗ … is red` and `[land] ERROR`, neither matched, so the #1490 land failed silently — caught only because `LANDED` was missing | 20 |
| 2026-10-03 | whip #1363 | both in-flight drones stopped writing at 06:02; no stop wake reached lead-a, which sat "waiting on d1355a and d1362" until the owner found it at 11:13. A waiting lead has no turn to look at disk, so the sensor is the top's (whip law 30, swarm-train law 9); why no wake arrived is open | 24 |
| 2026-10-16 | train-mode lead, session 153e4757 | draining lead cut off by a session-limit 429, resumed by the top's bare `continue`, dispatched four units the relief already held rows for; two duplicate branches deleted, one relief drone duplicated landed work | 34 |
| 2026-10-17 | owner | a lead at 106k with 4 drones in flight asked for relief under the old ceiling(model) − 15k × in-flight, relief 50k below; owner: "leads don't do *that* much, they should just stop adding new ones when over 150k. this one here flagged for relief nowhere near" → one 150k line, no deduction, no margin | 6, 32 |
| 2026-10-16 | run end, ledger | DONE 19/21 with "8 worktree(s) still open"; six `.claude/worktrees/agent-*` and two `.worktrees/wt-*` still listed the next morning | 35 |
| 2026-10-17 | train b | a signature + ordering change landed green on `test:dir`; three tests outside broke (one a silent parse skip), found by the train gate after two more lands | 36 |
| 2026-10-17 | three runs | splits sized from a stale issue estimate: "~101 sites" was 26, a spec's grep proof was half-landed, five of seven Ready issues had already landed | 37 |
| 2026-10-19 → 2026-11-19 | six runs | `land`'s `check` red on a stale worktree class cache after a sibling's new `class_name` or renamed asset (RollPass, StackTerm, FoldReducer ×4, HitQueue, TerrainSettle — 84 errors, EdgeGoOff ×2); `refresh` in the worktree then a re-land went green every time | 20 |
| 2026-10-20 | serial addon lane | hand-resolved 3-way `.tres` hunks whose trailing lines were common context lost them from one side | 26 |
| 2026-10-20 | lead | `worktree:rm` succeeded, `branch -d` refused, `land` fell back to a cold detached tree, red on every class | 25 |
| 2026-10-21, 2026-11-22 | two trains | a test file with a parse error passed `check` and `land`'s `test:dir`; only the gate's `! collected … reported` line (841 vs 842; 918 vs 917) exposed it | 20, 22 |
| 2026-11-05 | train c | a new guard broke an integration fixture outside the land's `test:dir`, surfacing as the next unit's failure; a host gamepad broke camera tests on master for two lands | 19, 36 |
| 2026-11-12 | relief-a-2 | drones inherited the bridge worktree cwd: three nested worktrees, one branched a day behind `master`, a `wt-wt-` prefix | 38 |
| 2026-11-12 | relief-a-2 | drone `COST:` lines ran 2–3× under priced (41/133, 63/120, 57/118) | 17 |
| 2026-11-19 | train | a docs/look branch cut from an unlanded core's head replayed the core's commits on land | 26 |
| 2026-10-08 | owner | 100+ parked issues filed by leads under the "not a one-liner → issue" bar → follow-ups ride one sweep drone, filing is the last resort | 28 |

## What the skill must not contain

- Any row above, any issue number, any date, the opencode column, the
  harness table, the Claude Code `<details>` block on harness worktrees
  (`isolation: "worktree"` is not used).
- The wake arithmetic, the window-percentage table, the worker-cost table.
- Any whip verb or the retired relay: a lead in train mode runs none (law
  32); the ledger's verbs are [swarm-train](swarm-train.md)'s.
- The drone's standing rules themselves (they are in the agent; the skill
  carries only the digest of what a brief must not restate and the six-line
  report shape), `warp`'s rebase discipline (`land` mechanises it), or
  always-on rules.

## Foreign laws

- [swarm-train](swarm-train.md) law 4 — train-mode drones go out in the
  background and end on two acts, the inbox file then the report as text;
  law 32 puts them in every brief.
- [swarm-train](swarm-train.md) law 10 — a relief reads the outgoing's
  ledger and inbox by name, writes its own, and waits on `drained`; law
  32 carries the lead's side.
- [swarm-train](swarm-train.md) law 12 — the lead is `swarm` in train
  mode; law 32 is that mode.
- [swarm-train](swarm-train.md) law 13 — Sage is out of train mode; law
  32 gives drones the `advisor` tool.
- [swarm-train](swarm-train.md) law 15 — the lead's limit is its
  context; law 32 asks relief at law 6's notice.
- [swarm-train](swarm-train.md) law 16 — nothing in the tree backgrounds
  a command; law 32 runs gate and `land` in the foreground and briefs the
  foreground suite.
- [swarm-train](swarm-train.md) law 20 — the lead's ledger is keyed by
  its name; law 32 exports it as `SWARM_LEDGER` on every call.
- [swarm-train](swarm-train.md) law 21 — a row before dispatch is the
  claim; law 32 never dispatches a unit another live ledger holds.
- [swarm-train](swarm-train.md) law 22 — a lead that slipped out of its
  nap ends on the one `interim:` line.
- [swarm-train](swarm-train.md) law 23 — the lead naps in the foreground
  on its inbox with the bounded loop, reads it on every return, checks
  its drones on a cap return.
- [swarm-train](swarm-train.md) law 25 — a refused command is
  stop-and-report; law 32 carries the drone's and lead's half.
- [swarm-train](swarm-train.md) law 28 — law 32 reads the pinboard before
  each dispatch and carries a drone's pins into its brief.
- [swarm-train](swarm-train.md) law 31 — a `width <n>` message sets law
  4's cap at the next dispatch.
- [swarm-train](swarm-train.md) law 32 — the lead writes its report to
  `whip-<date>.d/<lead-name>-report.md` and returns one line; never a
  subagent file whose basename starts `report`/`summary`/`findings`/
  `analysis` with `.md`.
- [swarm-train](swarm-train.md) law 33 — law 39 sends no `relief now`
  that would hand over nothing; the steward's `none` is the backstop.

- [relief](relief.md) law 6 — a subagent dies with its parent, so law 32
  leaves a train's relief to the top, asked by `relief now`.

## Open follow-ups

- **`/compact` with drones in flight** (owner, 2026-09-15): if a lead can
  compact itself and still receive its drones' completion notifications,
  `relief` shrinks to the ran-out-of-tokens case. Untested; try once,
  deliberately, with one drone in flight.
- **`advisor` caching** (owner, 2026-09-15, "[source: claude.ai docs]"):
  with remote caching on, ~3 calls per drone may be cheaper than 2 uncached.
  Verify via the `claude-api` skill before it becomes a law.
- **Idle count per dispatch** on the first sonnet/opus swarm under law 13;
  if it stays zero, drop the nudge/file-pointer fallback from the skill.
- `.claude/agents/sage.md` was patched for law 10 (reviewer only, never
  lands) and deserves its own charter.
- **A drone that dies with no wake** (whip #1363, 2026-10-03): two drones
  stopped at once and their spawner never heard. Probe whether a drone killed
  by a spent window or a crash delivers its stop to the lead at all; if it
  never does, every waiting lead depends on an outside sensor, and the
  charter should say so as a law.
- **The inbox nap's `sleep`** (law 32, swarm-train law 23): the harness's
  Bash tool says foreground `sleep` is blocked. Probed 2026-10-17 from a
  subagent in bypass mode: an `until …; do sleep 20; done` loop ran (and a
  bare `sleep 5` in the swarm-train pass the same day). The full 600 s cap
  was reached 2026-12-05 and auto-backgrounded the loop, hence the bounded
  nine-minute loop. Unprobed: a lead in another permission mode. Revisit when a lead's nap returns a block instead of a
  file or the cap — then the nap moves to `Monitor`, a redesign through
  swarm-train's charter.

- **`land` and `worktree:new` mechanised three laws' workarounds**
  (ac5398a6, 239add15, 2026-12-06): `land` refreshes a stale class cache
  after its rebase and fails a test step that skipped a script, and
  `worktree:new` cuts from `master` under the main checkout's
  `.worktrees/` from any cwd. Law 20's stale-cache retry is retired, law
  22 keeps only the gate's and the cross-run counts, law 38 shrinks to
  running the task from the repo root. Revisit law 38 when no bridge
  worktree older than ac5398a6 can still be live: then the *Worktree*
  line may drop its `cd`.

## Fold digest — board `swarm — skill feedback board`

- 2026-10-03 · `gotcha` lead idle 5 h on dead drones → rejected as a lead-side disk check (a waiting lead has no turn); corpus row (law 24); the no-wake question → open follow-up
- 2026-10-08 · `autopsy` 100+ parked issues → law 28 (a517124); corpus row
- 2026-10-16 · `autopsy` draining lead dispatched after a cut-off-and-`continue` → law 34 (a `## Draining` ledger section written before `relief now`, read before any dispatch); corpus row
- 2026-10-17 · `friction` 8 worktrees open at run end → law 35 (the lead sweeps its own rows' worktrees before its final report; the report counts what is left); corpus row
- 2026-10-17 · `law-candidate` signature/ordering change broke tests outside `test:dir` → law 36 (full suite right after a contract-changing unit's land); corpus row
- 2026-10-17 · `friction` splits sized from stale estimates → law 37 (re-run the issue's count before a split; `stale spec` re-sizes the hub); corpus row
- 2026-10-19 · `gotcha` land red after renamed asset / new class_name → law 20 (refresh the rebased worktree, re-land, not the drone's strike); `land` fix → open follow-up
- 2026-10-20 · `gotcha` stale class cache ×3 + hand-resolved `.tres` hunks → law 20; law 26 (check each `[sub_resource]` whole); corpus rows
- 2026-10-20 · `gotcha` class_name red + native `.so` + cold detached tree → law 20; native half rejected (`land` now rebuilds the solver when native/ moved and copies `native/bin`); cold tree → law 25 (never tear down ahead of the land)
- 2026-10-21 · `gotcha` parse error past `check`, caught by script counts → law 22 (every verdict's `! collected` line is red; rename/lint briefs ask for the counts)
- 2026-11-05 · `gotcha` land red on an unrelated test → law 19 (run it on master first); law 36; corpus row
- 2026-11-08 · `gotcha` FoldReducer ×4 stale cache → law 20; corpus row
- 2026-11-11 · `friction` HitQueue stale cache → law 20
- 2026-11-11 · `gotcha` TerrainSettle stale cache (84 errors) → law 20; corpus row
- 2026-11-12 · `gotcha` drones inherit the bridge cwd → law 38 + the brief's *Worktree* line; `worktree:new` fix → open follow-up
- 2026-11-12 · `friction` COST lines 2–3× under priced → law 17 (size and cap from the ledger); the skipped `SendMessage` final act → moved to swarm-train's board (its law 4)
- 2026-11-12 · `gotcha` `worktree:new` branches from the caller's HEAD → law 38; tool fix → open follow-up
- 2026-11-19 · `gotcha` EdgeGoOff stale cache + stacked branch replay → law 20; law 26 (`rebase --onto master <old-base>`)
- 2026-11-22 · `friction` land passed a parse-error test file → law 22 (the gate's `! collected` line is red; a green `land` cannot show it, law 20); `land` fix → open follow-up; the dead `SendMessage` act → moved to swarm-train's board
- 2026-12-05 · `friction` drones never send act (2); nap loop auto-backgrounded at 600 s → moved to swarm-train's board (laws 4, 23 own the final acts and the nap)

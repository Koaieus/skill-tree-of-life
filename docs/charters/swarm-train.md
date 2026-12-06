# Swarm-train — charter

The design behind `.claude/skills/swarm-train/SKILL.md` (the one session that
runs a night of trains), the `swarm-lead` agent definition
(`.claude/agents/swarm-lead.md`, the lead as a subagent), the `train-steward`
agent definition (`.claude/agents/train-steward.md`, the expendable
subagent that digests what a lead hands up, law 32), `swarm`'s *train
mode* section and the whip tool's *tree transport*. The files are derived from
this; change the wish here, then re-derive. See [README](README.md) for the
protocol. Sibling charters: [whip](whip.md) (retired: the same night as
a relay of `--bg` sessions plus a watchdog, removed 2026-10-12, #1578; its
ledger, trains, cap and report live on here unchanged), [swarm](swarm.md) (the lead's cycle),
[relief](relief.md) (the lead that takes a train over), [drone](drone.md).
**Feedback board: `swarm-train — skill feedback board`** (Discussions,
`Skill feedback`), created by the first `mise run feedback -- post swarm-train …`.

This charter was **designed from a spike, not mined** (#1518, 2026-10-09;
four corpus rows in [whip](whip.md) § Incident corpus, dated 2026-10-09). It
began as a **tryout next to Whip**: the owner keeps one or both after a
night of each (owner, 2026-10-09: *"i think a 2nd skill as tryout might be
best, can then decide which to keep or both"*). Decided 2026-10-12, owner:
*"tree wins, retire whip"* — the relay transport is removed, not dormant
(#1578; ADR 0056, `docs/adr/0056-overnight-runs-are-one-session-over-a-subagent-tree.md`). Laws marked *probed* rest on
the spike; *designed* ones are picks the first night tests.

## What swarm-train is for

The same morning Whip promises — an empty `Ready` column, a night of commits
on master, one report — from **one session and a tree of subagents**, with
nothing outside it: no daemon unit, no systemd timer, no watchdog process, no
`--bg` identity, no cross-session message. Owner, 2026-10-09: *"considering
switching it to a subagent tree … instead of creating actual sessions and
needing a watchdog and god knows what massive blob of logic"*. The name:
owner, 2026-10-09, *"maybe `/swarm-train` might be apt enough"* — a train is
already Whip's word for a lead's batch, and this skill runs the trains end
to end.

The division of labour stays Whip's: **leads steer swarms; the top steers
leads** — and the top is a session the owner can see, in a terminal, on a
phone, or in the web app, that stays alive all night because it is a
process, not a baton.

```
top session  (/swarm-train: trains, ledger, tick, relief, report)
 └─ swarm-lead  (one per train, BACKGROUND subagent, opus)
     └─ drone × n  (BACKGROUND, several Agent calls in one message;
         │            final acts: report to <inbox>/<unit>.md, then as text)
         └─ Explore  (haiku leaf, foreground)
```

## The cost model

- **The top's context grows slowly, never small.** Only a subagent's final
  text enters its parent, but a lead's session report is 4–5.5 k chars and
  the skill, the start and the owner's chat sit underneath: #1540's top
  went 66k → 120k over four trains (2026-10-10). That is why an uncached
  wake is ~100k re-read, and why law 8 leaves none behind.
- **A tick is one cheap turn.** Reading `ListAgents` and a transcript mtime
  is a few hundred tokens; a tick that finds nothing says `noop` and ends.
  Laws 27 and 30 add two reads a tick — the Ready JSON and a page of
  events, each about 1–3k raw, each cut to what is used (`jq` to issue
  numbers; the newest `rate_limit_event` alone) before it enters the
  turn.
- **A lead reacts per drone, not per wave.** Drones go out in the
  background and each writes its report to its lead's inbox (laws 4, 23),
  so a fast drone's branch lands while the slow one runs, a stop takes
  effect within one nap, and the 150k notice is acted on at the next nap
  return instead of at the next wave boundary (law 15). The price is a
  duplicate wake per drone (the drone's ordinary report, to the lead or
  the top) that both treat as nothing (laws 4, 16). Between reports the lead holds its turn in a
  bounded foreground nap on its inbox directory (law 23), so the top is
  not woken between drone reports; law 22's hand-back line is the
  exception, never the rhythm.
- **A top turn is priced at the top's model.** The top runs verbs and
  reads first lines, yet every turn it takes — a tick, a hand-back, a stray
  wake — re-reads its whole cached context at its model's rate. Run #1620
  (2026-10-14) ran its top on Fable by accident, ≈2.5× Opus per token
  (owner, 2026-10-15): six hand-backs in 29 min, each a turn on a ~50k
  cached context. Hence law 24.
- **One accepting lead at a time.** Relief overlaps: the outgoing lead
  `draining` lands what it has and starts nothing; the incoming lead
  dispatches beside it, up to the cap minus the outgoing's drones in
  flight (law 10). The gain is about one wave, 20–40 min, per relief,
  0–3 reliefs a night.
- **One lead at a time**, as in Whip — but the ledger is keyed by name,
  not session. Every lead shares the top's session id (probed:
  `CLAUDE_CODE_SESSION_ID` inside a subagent is the parent's, and a
  subagent's env carries no agent id, probed 2026-10-12), so the swarm
  ledger's session lookup would hand every lead the same file. Inside a
  tree it is never consulted: each lead's ledger is
  `docs/handoffs/swarm-<date>-<lead-name>.md`, exported as `SWARM_LEDGER`
  on every `ledger` and `land` call (law 20). Whether two leads may run at
  once is a separate question (fork C's overlap, #1577), not a keying one.

## Laws

**Scope**

1. **The top steers leads and nothing below them.** It spawns a lead per
   train, ticks, relieves, records and reports; it never dispatches a
   drone, reads a diff, runs `land` or the suite, or opens an issue body.
   Whip's laws 1–3 hold verbatim (nothing escalated overnight; no
   laundering). Since law 32 it does not read what a lead hands up
   either: a fresh `train-steward` digests each event and runs its verbs (the top never runs a verb the
   steward owns),
   and the top acts on the steward's one line — it spawns and messages,
   it never reads a report or a prompt file.
2. **The ledger is the shared state.** The whip ledger on disk
   (`docs/handoffs/whip-<date>.json/.md`: trains, lead table, events, cap)
   written by `mise run whip -- <verb>`, and each lead's swarm ledger beside
   it, `docs/handoffs/swarm-<date>-<lead-name>.md` (law 20). No message
   carries state; relief orients from disk as it does today.

**Process model** (*probed*)

3. **A lead is a background subagent at depth 1.** That is the one depth
   where a background report is proven to reach its parent, and it leaves
   the top's turn free for the tick. A foreground lead would hold the top's
   turn for the whole train: no tick, no stop, no wake until it returned.
4. **A lead dispatches drones in the background; each drone's final acts
   are two: the six-line report written to the lead's inbox (law 23), then
   the same report as its final text.** A background subagent never
   receives its own background children's reports by itself (probed
   2026-10-09: one dropped, one bubbled to the top), so the inbox file is
   the lead's wake, read when its nap returns (law 23). A drone's
   `SendMessage(<lead-name>, <report>)` did resume its depth-1 lead (spike
   2026-10-12, n=1; owner: *"Confirm both"*), and it was the brief's
   middle act from law 23 until 2026-12-06 — retired then because no drone
   ran it: in three runs (2026-11-12, 2026-11-22, all 8 drones of train a
   on 2026-12-05) drones skipped it, since the harness says the handback is
   the only delivery and sending both duplicates the report; the inbox file
   and the handback carried every report. The drone's ordinary completion
   report still arrives somewhere — at the lead if it is live at that
   moment, else at the top (hypothesis, n=1 each): **a wake for a unit
   already handled is nothing** — the lead naps again while any row is in
   flight (law 23) and ends its turn only when none is; the top ends its
   turn on it (law 16). A drone that ends without its inbox file is silent
   to its lead; the lead's nap cap (law 23) is the first net and the top's
   stall tick (law 9) the second — never a poll of a drone's transcript.
   Several `Agent` calls in one message still start together (1.5–2 s
   apart); drones keep their Explore leaves; nesting holds three deep.
   Foreground waves (the first nights' shape) are replaced by this
   contract.
5. **A finished subagent resumes from its transcript.** `SendMessage` to a
   lead's name resumed it with full context after four minutes; a lead cut
   off by a spent window (its last record the limit error) is n=0 — the
   tick tries the resume once, then relieves from disk.
6. **The top sees the whole tree.** `ListAgents` lists every descendant
   flat with `running / completed / killed`; every transcript sits in the
   top session's `subagents/` dir
   (`~/.claude/projects/<slug>/<session_id>/subagents/agent-<agent_id>.jsonl`)
   with `parentAgentId` and `spawnDepth` in its `.meta.json`, so the deepest running transcript's mtime is the
   disk-silence sensor (Whip law 30, read by the top instead of a timer).
7. **A stall is stopped by name.** `TaskStop <lead-name>` from the top
   stopped a subagent wedged in a 500 s command at once, with a `killed`
   notification. Whether stopping a depth-2 drone wedges the lead is
   unmeasured; the recovery path (stop the lead, relief from disk) exists
   either way.

**The tick** (*designed*)

8. **Wakes are one-shot, recorded, and all cancelled when the run ends —
   never a cron, never polled.** A recurring Routine outlives its run; so
   did run #1540's boundary wakes, when `delete_trigger` was refused
   "requires approval" without an allow rule (2026-10-10: two fired into
   the finished run, one uncached — owner, 2026-10-11: *"So you're forced
   to take uncached turns? Heresy."*). Deleting is not reliable: with the
   remote trigger tools allowlisted in `.claude/settings.json` a delete
   goes through in **auto mode** (n=3, 2026-10-11/12) but was refused in
   **bypass mode with the rule present** (run #1565, ×4: four wakes fired
   into a finished run, one turn each). So a refusal must be cheap, not
   rare. **And the top runs in auto mode:** the refusal is the server's,
   keyed on the session's permission mode — a bypass session (whose
   record carries no `permission_mode`) is asked for approval nobody is
   there to give, an auto one is not (2026-10-13, run #1589: the same
   top refused ×2 in bypass, then deleted a probe wake first call once
   the owner switched it to auto — owner: *"this concept that bypass
   permissions can do *less* than auto is completely backwards"*). So
   before arming, the top reads its own mode from its own transcript —
   `grep -o '"permissionMode":"[a-zA-Z]*"'
   ~/.claude/projects/<project-dir>/$CLAUDE_CODE_SESSION_ID.jsonl | tail -1`
   (`<project-dir>` is the repo's absolute path with every `/` a `-`);
   `auto` → arm. Anything else, or nothing — a bypass session writes no
   `permissionMode`, and neither does a slash-command entry, so a run
   started by `/swarm-train` usually has none at preflight — it asks the
   owner in one line to make sure the session is in auto, arms nothing,
   and re-reads after the owner's typed reply, which carries the mode:
   `auto` → arm; still not → ask again, or the owner says run anyway.
   Never from `get_session`: its record no longer carries
   `permission_mode` (run of 2026-12-06: no field; the top read bypass
   from its prompt, while the transcript recorded `auto` on the owner's
   `go` 11 s after preflight and the classifier refused calls all
   evening), and never from the prompt's wording. Bypass is not "at least
   auto" here: it is the mode the refusals above happened in. Even so the top keeps **at most two wakes pending — the
   next window boundary** (at the time law 8b picks; the spent-window insurance) **and the next
   tick** (`now + tick-minutes`). Whichever fires re-arms its own successor
   while the run is live (a boundary arms the next boundary under the cap;
   a tick the next tick). A wake's prompt and its `wakes:` note name its
   kind (`tick` / `boundary`) and says the turn opens on law 30's usage
   read; a wake is armed with `send_later` (a one-shot trigger bound to
   this session — the arming tool `.claude/settings.json` allows) and its
   note reads `wakes: tick <id> at <HH:MM>` or `wakes: boundary <id> at
   <HH:MM> (resetsAt … · owner … · fallback …)`, so the firing turn knows which successor to
   arm and which id is now spent. Each id goes in a `wakes:` note; when the run
   ends the top deletes the ones pending (owner, 2026-10-11: *"we can clear
   any unneeded"*). A refused delete is a `note` for the owner, never a
   retry; the stray fires into a finished ledger, reads the header and
   stops, arming nothing — at most two such turns. **Before arming, the top checks the
   trigger tools exist** (`get_session`, `send_later`, `delete_trigger`,
   `get_trigger`, `list_events`) (a CLI session may lack the claude-code-remote
   server, 2026-10-11); without them the run is `/loop` self-paced — the
   same shape without the server. A wake that fires while the top is
   itself rate-limited is lost: its turn runs nothing and arms no
   successor (n=1, 2026-10-16) — law 8b's boundary turn re-arms it.
8a. **The tick interval sits inside the prompt-cache lifetime.** The cache
   lives one hour from the last request; a tick at 60 min plus scheduler
   jitter misses it every time and pays the uncached rate on the whole
   context. Default 45 min; in usage overage the lifetime is five minutes
   and the only lever is fewer ticks.
8b. **The boundary is armed at the real reset; start + 5 h 05 is only
   the fallback.** The boundary's input, in order:
   `external_metadata.rate_limit_info.resetsAt` (epoch seconds) when the
   same `get_session` read law 8 already makes returns it, else a reset
   time the owner stated (their "Resets in …" line or chat), anchored to
   the moment they said it; the boundary is that time + 5 min. Run start
   + 5 h 05 is only the fallback when neither exists. `resetsAt` leads
   because it is absolute and read fresh at arming, where "resets in 1 h
   05" is relative to a message that may be minutes old; the owner's time
   is never dropped — the `wakes:` note echoes the time chosen next to
   every time given (`resetsAt`, the owner's, or `fallback`), so a
   disagreement or a default applied over a stated time shows on the
   first tick. Each boundary turn re-reads `resetsAt` to arm the next
   one. The boundary turn then runs law 9's table first — a lead cut off
   by the limit gets its one resume (`SendMessage` `continue`, law 5) —
   and checks the tick: the newest `tick` id in the `wakes:` notes, read
   with `get_trigger`, showing fired or ended with no newer `tick` note
   after it means that tick fired while the top was itself rate-limited,
   ran nothing and armed nothing — the boundary arms a fresh tick. A draining
   lead's state on resume is the swarm charter's (its drain law), not
   this one's. Run of 2026-10-16 (session 153e4757): started with the window 53%
   used, resetting in 1 h 05, the reset time given in chat; the top armed
   start + 5 h 05 (22:02 CEST), both leads hit 429 at ~17:35, the 17:44
   tick fired into the limit and left no successor, and the train sat dead
   from the 18:00 reset until the owner messaged at 18:13 — owner,
   2026-10-17: *"a swarm train was told when token limit would reset,
   decided to schedule a wake at some 4+ hours later as if they never
   heard"*. `resetsAt` is n=1 (named by the post, not yet read in a run).

9. **The tick's table has five rows.** The tick turn is law 30's usage
   read, this table, law 27's Ready diff and law 31's width call, in that
   order, and nothing else. Lead `running` and its
   deepest transcript fresher than `stall_minutes` → `noop`. Lead gone
   (`completed` with a report the top already acted on) → nothing: the
   report woke the top. Lead gone with its train unfinished (a window cut
   it off) → one `SendMessage(<name>, "continue")` resume (law 5), recorded `mise run whip -- note "resumed <name>"`; a lead whose `resumed` note already exists gets relief instead. Lead
   `running` but every transcript older than `stall_minutes` → `TaskStop`
   it, record, spawn relief. The cap (15 h, Whip law 23) is read at every
   tick: past it nothing is spawned, the lead in flight finishes its train
   and its `done` ends the run — `CAPPED` in the header is a live run with
   a lead to watch, not a finished one. A train may hold two live leads
   during relief: the accepting one and a `draining` one (law 10). The
   table runs for each; a stalled draining lead is stopped like any other
   and its ledger is dead history from then on — the accepting lead, told
   by the top, reclassifies its units (its stop is `drained --lead`, the
   relief count is not spent on it). A lead gone whose last line was
   `blocked on <outgoing>` while `<outgoing>` is still `draining` is
   **waiting, not cut off** → `noop`: law 10's `drained` line is its
   wake, and a `continue` would only block it again (run of 2026-12-06:
   relief-a-1's `blocked on lead-a` was its final hand-back, the agent
   ended, and the cut-off row matched it literally). A session that finds a whip ledger
   of the last 36 h whose header is not finished is that run's
   **console**: it runs `mise run whip -- show`, then the tick turn, and
   never a second `start`.
10. **Relief of a dead lead reads that lead's ledger file by name**
    — never `ledger adopt`, never a bare `ledger show`: a subagent shares
    the top's session id (probed, 2026-10-10), so the session lookup is
    blind inside a tree and an `adopt` fails as "already leads". The relief
    is a fresh `swarm-lead` with the relief prompt, which names the dead
    outgoing's `swarm-<date>-<outgoing-name>.md` to **read** and the
    relief's own `swarm-<date>-<relief-name>.md` as its `SWARM_LEDGER` to
    **write**: it orients from the outgoing's file as `relief` already does
    and re-dispatches the dead lead's partials with rows in its own file —
    a dead lead's ledger is not live (law 21), so nothing there is a claim.
    It also reads the dead lead's inbox directory (law 23): a report file
    there for a unit the ledger shows unlanded is a finished drone whose
    lead died first — the relief lands that branch, never redoes it.
    A second relief reads its predecessor's file plus the ones that one
    read: the chain of dead ledgers is the train's lead history in the whip
    JSON, each by name. One file per lead, only that lead writes it. The
    top launches the relief; nobody else.
    **Relief of a `draining` lead** (strangler-fig; owner 2026-10-11, *"one
    accepting lead at a time"*, settled 2026-10-12, #1577) differs in one
    thing: the outgoing's file is **live**, so its rows are claims (law
    21). The incoming lead reads it by name while the outgoing still
    writes it, and dispatches only units with no row there and not blocked
    by an outgoing unit not yet landed, up to the cap minus the outgoing's
    drones in flight — the rows in the outgoing's file in state
    `dispatched` (no `reported@`, no `landed`), re-read before each
    dispatch since that file is still moving. The incoming never messages
    the outgoing and never lands its units: the outgoing lands each report
    as it arrives, runs `ledger close` once nothing of its is in flight, and
    returns its session report — the top records it with `drained --lead
    <name>` (`draining` → `relieved`), never `done`, and then resumes the
    accepting lead with one line, `<name> drained; its units are on master
    — continue`, since the outgoing never messages it. An accepting lead
    with nothing in flight and only units blocked on the outgoing ends its
    turn on the single line `blocked on <outgoing>` — not a report, so the
    top runs no `done` on it (a `note`, nothing else); that `drained` line
    is its wake. The run ends at the later of the last `done` and the
    last `drained`.

**Reuse** (*designed*)

11. **The whip tool carries the tree transport, not a second tool** — its
    only transport since the relay was removed (#1578); `--tree` is
    accepted and redundant. `start` snapshots, splits trains, writes the ledger and opens the run
    issue (the top reads `<date>` off its rendered header, `# Whip <date> — ledger …`), and launches nothing — no daemon, no timer, no linger. `done`,
    `relieve`, `drained` and `needs-owner` take `--lead <name>` from the
    top instead of keying on the caller's session — `relieve` marks the old
    lead `draining` and points the train at `relief-<t>-<k>`; `drained`
    moves it `draining` → `relieved` on its return, and only from
    `draining`; a draining lead counts as live with drones in flight, never
    as finished; `show`, `report`, `train split/drop`,
    `note`, `stop`, `retire` and the cap are unchanged. An issue added
    mid-run is `train add <t> <n…> [--head]` — never a hand edit of the
    ledger (#1540: the top imported the tool from python to do it). The
    report is Whip's report, titles fetched at render.
12. **A lead is `swarm` in train mode.** The `swarm-lead` agent definition
    pins the model (opus) and tools and tells the lead to `cat` the swarm
    and relief skills and apply swarm's *train mode* section: drones in
    the background with the inbox-file final act, `SWARM_LEDGER` on
    every ledger/land call, `relief now` to the top at the 150k notice, no
    `whip` verbs, report by returning its session report as final text,
    `ledger close` at train end. Slash expansion
    inside an `Agent` prompt is unproven, so the lead reads the file
    (`cat .claude/skills/swarm/SKILL.md`, and `.claude/skills/relief/SKILL.md`
    when relieving; the section is swarm's `## Train mode`). The agent file
    lists the one-line messages a lead gets from the top: `width <n>` /
    `width default`, `new pin`, `new Ready: #<n> — take it into your train`,
    `<name> drained; its units are on master — continue`, `<name> stopped;
    its unlanded units are yours`, `continue`.
    Since law 32 the session report goes to a file and the lead's final
    text is one line pointing at it; since law 28 the lead's prompt also
    names the run's pinboard.
13. **Sage is out of train mode for the tryout** (tentative, 2026-10-09):
    its `APPROVED` line goes to `main`, which in a tree is the top, not the
    lead, and a sibling-to-sibling resume is unprobed. Drones' advisor is
    the `advisor` tool.

**The run's shape** (*first night, 2026-10-10*)

14. **The watch ends when `Ready` is empty — the live board, not the
    snapshot.** Owner, 2026-10-11: *"Like when Ready queue is empty, your
    Watch ends. End of round."* The last `done` re-reads `Ready` and queues
    trains for issues that turned Ready since the start (a drop never
    returns); only an empty board, the owner's stop or the cap ends the
    run, and at that moment no wake of the top's is armed (law 8). On the
    steward's `run may end` the top first confirms with `ListAgents` that
    no lead is running or draining. The owner's stop is `mise run whip --
    stop`, and it ends the run as the cap does: nothing more is spawned, the
    lead in flight finishes its train, and no lead is sent a line for it.
15. **A lead's limit is its context, not its train.** Owner, 2026-10-10:
    *"normally they could handle more or just should do waves until they
    call for relief between 150-200k ctx (gracefully landing some slack
    allowed but not starting more)"*; *"they are highly aware of when they
    reach 150, 200, 250k"*. The threshold is swarm's (law 6: the lead's
    own context past 150k); what moved (2026-10-12, #1577) is the moment: with
    background drones the context notice lands mid-flight, not at a wave
    boundary, and the lead acts on it at once — dispatches nothing more,
    `SendMessage`s the top `relief now; I keep <unit list>`, lands each
    report as it arrives, closes its ledger, and returns its session
    report. `RELIEF NEEDED` as a report's first line is no longer the
    trigger; a lead whose train is done at the notice simply finishes. The
    top never splits a train to fit a window; `--size <n>` (issues per
    train) is an override of law 19's one train, for trials only.
16. **Nothing in the tree backgrounds a command; only drone dispatch is
    background.** A subagent's turn end is its report, so a backgrounded
    suite or baseline ends a drone's turn early (the lead then polled its
    transcript) or outlives a lead's report and re-notifies the top with a
    duplicate (#1540, lead-a and lead-b). The lead runs the gate suite and
    `land` in the foreground; every train-mode brief says the same. That
    rule is swarm's (law 32); the top's half is: a second report from a
    lead the ledger shows `done` or `relieved`, any task notification from
    below a lead — **the drones' ordinary completion reports included,
    which reach the top whenever their lead's turn has ended** (law 4) —
    is nothing: end the turn, never a verb, never a line to the chat.
17. **The top's chat is one line per event.** The owner is away; a lead's
    report goes to the ledger by verb and to the chat as one line, never
    re-summarised (#1540: ~600 tokens × 5 of prose nobody read). Since
    law 32 the top never holds the report at all: the line it posts is the
    steward's.
18. **Every wasted top turn is counted in the report.** Owner, 2026-10-11:
    *"every wasted turn reported"*. A wake that fires into a finished run
    records itself as a `wasted: <wake id>` note before it stops; the report
    counts those notes at render, and one that fires after the render lives
    in the ledger alone. A noop tick of a live run is the watch, not waste.

**One train, per-lead ledgers** (*settled, owner 2026-10-12, #1576 —
fork C's first half; the overlap between leads stays open there*)

19. **`Ready` is one train by default.** Owner, 2026-10-11: *"the Ready
    bulk is one DAG"* — reviewed and taken as settled. `start --tree`
    defaults to `--size all`: every Ready issue in one train, no chain or
    milestone cut; `--size <n>` stays as an override. Nothing about trains
    is removed — a tree run simply has one, and `train merge` is not built
    because one train has no use for it. The drones-in-flight cap inside
    that train is [swarm](swarm.md) law 4's 2–5 by default; the top's
    `width <n>` (law 31) moves it, up to 8, 10 only on the owner's
    explicit press (no code).
20. **A lead's swarm ledger is keyed by its name.** Owner: *"key by agent
    ID … each lead already has a unique name"*; a subagent's env has no
    agent id (probed 2026-10-12), so the name from the lead's prompt is the
    key. The path is `docs/handoffs/swarm-<date>-<lead-name>.md`, carried
    in the lead's prompt by the top (the top owns the whip JSON and the
    names; the lead derives nothing), and exported as `SWARM_LEDGER` on
    **every** `ledger` and `land` call the lead makes — `land` already
    inherits it into its ledger write. A bare call is a bug: the tool's
    session lookup would hand it whichever lead's file is newest, since
    every file's lineage is the top's id. The first `dispatch` creates the
    file. The ledger tool's session-id lookup is never consulted inside a
    tree.
21. **A claim is a ledger row written before dispatch** (swarm law 14). A
    lead never dispatches a unit that has a row in another **live** ledger
    — one whose lead is running or draining. A dead lead's file is not
    live: its rows are history a relief reads (law 10), never claims. With
    one lead at a time the rule never bites; the referee for two live
    leads is fork C.

22. **A lead's mid-train hand-back is one line.** A background lead that
    ends its turn waiting on drones is force-handed-back to the top, which
    is woken each time; a multi-paragraph "interim report" cost the top
    context for nothing (twice in 10 min, 2026-10-13), and the §3 catch-all
    would have run `done` on it. The lead says `interim: <n>/<m> landed, <k>
    in flight` and the top does nothing — the same shape as `blocked on
    <outgoing>` (law 10), a line that is not a report. Since law 23 this is
   the fallback, not the rhythm: a lead that ends its turn with units in
   flight has slipped out of its nap, and the line is still the right text.

23. **A lead with a unit in flight never ends its turn: it naps.** A
    background lead's turn end is a hand-back, and the top is woken once
    per end for a line it does nothing with (run #1620, 2026-10-14: lead-a
    ended its turn six times in 29 min; owner, 2026-10-15 00:18: *"the real
    damage is not 1 sentence vs 1 smaller sentence, it's you taking turns …
    each turn paying Fable price … 2.5x an opus' token for token"*). So
    between drone reports the lead holds its turn in a **foreground,
    bounded nap** on its inbox directory,
    `docs/handoffs/swarm-<date>-<lead-name>.inbox/` (the lead creates it
    before its first dispatch and names it, absolute, in every brief):

    ```
    for i in $(seq 27); do [ -n "$(find <inbox> -maxdepth 1 -name '*.md' -print -quit)" ] && break; sleep 20; done
    ```

    run in the foreground with `timeout: 600000`. The loop bounds itself at
    27 × 20 s = 9 min, under the harness's 600 s cap: an unbounded `until
    … sleep 20` loop that reaches the cap is **auto-backgrounded**, not
    returned (2026-12-05) — a backgrounded command in the tree, which law 16
    forbids, and no longer the foreground wait the nap is. The drone's final acts are two, in this order (law
    4): write the six-line report to `<inbox>/<unit>.md`, then the same
    report as final text. The nap returns on a file or on its cap — the
    loop's own nine-minute bound; either way the lead reads the inbox, acts on each file (moves a
    handled one to `<inbox>/done/`, so the next nap waits on new ones
    only), and naps again while any row is in flight. A cap return with no
    new file is the cue to `ListAgents` its drones: one `completed` or
    `killed` without a file is law 4's silent drone, reclassified by the
    lead now, not by the top's tick. **Why a nap cannot wedge the tree** —
    the owner's worry, 2026-10-15 00:26: *"cheap waits getting stuck (often
    happened that file watching doesn't work properly, or one small mistake
    could lock the lead forever, with agents in foreground so it's
    unreachable?"*: the loop's cap returns it after nine minutes whatever it
    finds, so a wrong path, a wrong flag or a drone that never writes costs
    at most one cap, and the lead's next tool round
    drains every message queued meanwhile; the check is a stat poll, never
    inotify and never `pgrep`; nine minutes is under law 9's stall threshold,
    so a nap never reads as a stall; and `TaskStop` reaches a subagent
    inside a command (law 7, probed at 500 s), so the top's net holds. The
    nap is not a backgrounded command (law 16): it is the foreground wait,
    and drone dispatch stays the one background thing. The file is the wake
    and the durable copy at once (law 4). That a message queued during a
    nap (the top's stop, a `width`, a `new pin`) drains when the nap returns is the
    harness's stated contract ("messages drain at the receiver's next tool
    round") and *designed*, n=0: the first night reads it off, no probe is
    run for it. Cost: the nap's wall time is free; each return is one tool
    round on the lead's own context, six an hour at worst.
24. **The top's model is Opus, read before `start`.** Every top turn is
    priced at the top's model (cost model), and run #1620's top was Fable
    by accident — the owner meant Opus. Law 8's `get_session` preflight
    also reads `session_context.model` (the configured model, not
    `last_served_model`): an id starting `claude-opus` or `claude-sonnet`
    proceeds; anything else is said to the owner in one line before
    `start`, which waits for their word exactly as the mode check does.
    Without the `claude-code-remote` tools (the `/loop` fallback of law 8)
    the top reads the configured-model line of its own system prompt, or
    says it cannot tell.

**What a night hands up** (*folded 2026-12-06 from the board*)

25. **A refused command reaches the owner as a pasteable line.** In an
    unattended auto-mode run the permission classifier refuses calls a
    drone or lead needs — a commit, `mise run land`, a worktree removal,
    even `git status` (three runs, 2026-10-14/16). The drone's and the
    lead's half — stop, report the exact refused command and the state it
    is sure of, the lead lands or tears down — is [swarm](swarm.md) law 32's
    (folded there in the same pass). The top's half: a lead's report that carries
    a `refused: <command>` line becomes one ledger note per command,
    `refused: <command> (<lead-name>)`, written by the steward (law 32), and
    the morning report's chat line names how many; the owner pastes them in
    the morning. Never a retry by the top, never a peer asked to run it
    (that is laundering, law 1).
26. **The top never reports a count it has not seen sum.** The report's
    `Landed n/m` disagreed with the leads' tallies twice in six runs
    (2026-10-12: rows carrying two issues counted once; 2026-10-17: 29/32
    against the leads' 31/32, two issues in no section). Before `done
    --lead <name> <sha> <n/m>` and before the final report, the steward
    checks that every issue the run started sits in exactly one of
    Landed / Back to Needs design / Still Ready / Dropped / Orphaned, the
    issues the top routed in by message (law 27) included; a shortfall is
    a note `unaccounted: #…` and the steward's line says so — never a count
    passed on unchecked.
27. **Every tick diffs the live `Ready` column against the run.** Owner,
    run #1726 (session 817ca437), typed three times as an "owner addition
    for this run": re-read live Ready, diff against the whip ledger's
    trains, add anything missing. So each tick, after the table, the top
    runs `mise run --quiet gh-project -- list ready --json | jq -r
    '.[].number'` (the board cache lives
    `ITEMS_TTL`; a miss is caught next tick) and takes every issue that is
    in no train and was never dropped: a queued train takes it by `mise run
    whip -- train add <t> <n…>`; the running train refuses one (`only a
    queued train takes issues`; a `<t>` not yet in the ledger creates a
    new queued train, `--head` puts it first), so the top sends the accepting lead one
    `SendMessage`, `new Ready: #<n> — take it into your train`, and notes
    `routed: #<n> → <lead-name>`. Law 14's last-`done` refill stays; this
    makes it continuous.
28. **The run has a pinboard: standing notes from the top to every lead.**
    Owner, run #1819 (2026-11-11): *"there should be like a pinboard or
    message board for this session aimed at all leads and *you* could put
    messages just for them. so if lead b spawns you don't have to
    re-instruct about the opencode stuff"*; owner, 2026-12-06: *"a
    pinboard for that swarm train. where leads can write instructions for
    all swarm leads it spawns without needing to repeat. could be special
    care, or what drone models to use"* — "leads" there is the top, the
    one that spawns them. The file is `docs/handoffs/whip-<date>.d/pins.md`
    — the run directory, beside the ledger and gitignored with it, holding every file the run adds (pins, prompts, reports), so neither the ledger tool's `swarm-*.md` lookup nor the console's `whip-*.md` check ever sees one. The top creates the directory (`mkdir -p`) in `start`'s turn. Only the top writes the pinboard,
    appending `- <HH:MM> <text>` and never rewriting; `start`'s turn seeds
    it from the invocation's free text and any run-wide notes in chat (the
    drone tiers, an OpenCode invocation, special care, a surplus stance,
    law 31), so the top never turns the owner's notes into prompt prose.
    Every lead and relief prompt names its path. A lead reads it before its
    first dispatch and again before each dispatch, and carries into each
    brief the pins a drone needs; a lead never writes it, nor does the steward — a lead's channel up
    is its report and `SendMessage`. A pin added mid-run is followed by one
    `SendMessage` to each live lead: `new pin`. Leads read the file, so a
    relief and a later lead inherit every pin with no re-paste. The
    `whip pin` verb and the report rendering the pins are not built (see
    *Revisit when*); until then the top appends with a heredoc.
29. **Reliefs are unbounded: issues left, new lead.** Owner, 2026-11-12:
    *"any amount of reliefs ofc. the issues, that's what dictates. 'issues
    left? new lead'"* (whip lost `MAX_RELIEFS` that day); owner,
    2026-12-06: *"a swarm-train lead can spawn any needed number of
    sequential swarm-leads to get the issues done, a swarm-lead relief is
    to a large extent identical to a swarm-lead anyway. why would we ever
    limit this"*. A relief — a draining handover or a dead lead's — never
    fails a train; what bounds the run is the hour cap (law 9), the owner's
    stop and an empty `Ready` (law 14). Run #1819's silent fourth end (the
    third `relieve` failed its only train with 16 issues still Ready) no
    longer exists.

**Usage, projection and width** (*designed, 2026-12-06; the read is probed
n=1*)

30. **Every wake opens on a usage read, and the read is noted.** Owner,
    2026-12-06: *"for the ~45 min keepalive tick, make the message payload
    be smth like the get_session tool call that includes the token window
    usages and reset timings"*. A trigger's prompt is fixed when it is
    armed, so it cannot carry live numbers: the tick's and the boundary's
    prompt name the read as the turn's first step. The read: `get_session`
    with no id gives the session's own id (`ccr.id`) — `rate_limit_info`
    there carries only the binding window's `resetsAt`, never a
    utilization — then `list_events` on that id with `kinds:
    ["rate_limit_event"]` and `limit: 100`; the newest event's
    `rate_limit_event.internal_anthropic_catchall.rate_limit_info` holds
    `unifiedWindows.five_hour` and `unifiedWindows.seven_day`, each
    `{utilization (0–1), resetsAt (epoch s), status}`, plus
    `isUsingOverage` and `overageStatus` (probed 2026-12-06 in session
    33807bfc: 5 h 0.11, 7 d 0.18). One event is written at the start of
    each of the session's turns, so a wake's own turn has a fresh one;
    utilization comes in whole percents. A reading's time is its event's
    `created_at`, never the tick's: the note carries it, and a newest
    event no newer than the last noted reading is no reading. The `kinds` filter runs after the page
    is read, so a page may hold none: page back with `before_id` set to
    `first_id` at most twice more; still none → the note is `usage:
    unavailable` and law 31 widens nothing. `start`'s turn opens on the same read, one note, so the first tick has a
    reading to project from. The note, one per wake: `mise
    run whip -- note "usage: 5h <u>% → <HH:MM> · 7d <u>% → <ddd HH:MM> ·
    overage <overageStatus> @<created_at HH:MM>"`, every time in it
    rendered with `LC_ALL=C date` (the owner's locale printed `vr` for a
    Friday). A usage figure the owner states in chat
    (their `/usage` line) is noted the same way, marked `owner`. Law 8b's
    boundary takes `five_hour.resetsAt` from this read when present. The
    `/loop` fallback has no trigger tools and no read: usage is
    unavailable all run. Utilization is account-wide — every session the
    owner runs is in it.
31. **The top projects both windows and sets the lead's width each tick.**
    Owner, 2026-12-06: *"if there is, say, 1 hour left of a 5hr window and
    lots of % tokens left, and user indicates in some way that we need to
    go HAM or fast or token surplus, that'd be a good moment to go wider,
    add more drones … if few days are left of the week and weekly usage
    not near that same level then going wider is usually a good idea. in
    such cases it'd be wasteful to not use the available tokens"*; width,
    same day: *"up to 8 except maybe 10 even if user really presses. but
    max 8 wideness sounds wide enough for a very wide run"*.
    - **Projection**, from the `usage:` notes: per window, rate = Δu / Δt
      over the last two readings with the same `resetsAt` and distinct
      `created_at`; projected at reset = u + rate × (reset − now). One
      reading gives no rate: no projection, no widening. A window is **at
      risk** when its projection is ≥ 85 % or its `status` is not
      `allowed`.
    - **A 5 h window's share of the week is measured, never assumed**: Δ7d
      / Δ5h across readings inside one 5 h window. No ratio is published
      (searched 2026-12-06; it varies by plan) and other sessions move both
      numbers, so it is an estimate, noted as `share: <x>` when it changes.
    - **Widen** when neither window is at risk and either holds: (a) **5 h
      surplus** — the pinboard carries the owner's surplus stance (any
      wording: go HAM, fast, wide, token surplus), the 5 h reset is ≤ 90
      min away and its projection is ≤ 60 %: straight to 8, since a 45-min
      tick gets two looks at most; (b) **weekly lean**, no stance needed —
      the 7 d reset is ≤ 48 h away and its projection at reset is ≤ 75 %:
      +2 a tick from the width last sent (5 before any), capped at 8. 10
      only when the owner presses for it in words; the pin records that.
      A 5 h-surplus width expires at the 5 h reset: the boundary turn
      sends `width default` and the next tick decides afresh.
    - **Narrow**, every tick, before any widening: projected 5 h at reset
      ≥ 95 %, or `overageStatus` `rejected` with 5 h ≥ 85 % — the message
      `width default`: the lead's own 2–5 pick again. A spent window kills every agent at once, and
      with overage rejected it is a wall.
    - **The lever** is one `SendMessage` to the accepting lead, `width
      <n>` or `width default`, plus the same text pinned with the reading
      that moved it (`width <n> — <reading>`), so a relief inherits the
      current width; the
      lead applies it at its next dispatch, within [swarm](swarm.md) law 4.
      A second concurrent lead is not a lever (fork A).
    The thresholds are designed knobs (*Knobs*), first night reads them off.
32. **A lead hands up a file and one line; a fresh steward digests it and
    writes every prompt; the top only spawns, messages and arms.** Owner,
    2026-12-06: *"the swarm-train is not here to think about issue content,
    nor about reports from swarm leads, it only needs to know exactly the
    right amount of data so they can start a new subagent. a subagent to
    host implementer drones (= a swarm lead), a subagent to manage anything
    coming out of those (expendable, can bloat, no biggie just let it write
    whatever prompt is needed to a file (and nudge train lead to start new
    agent based on that w/o ever needing to read it) then the agent is
    discarded anyways)"*. Runs #1819/#1820 put the top at ~150k by midnight
    and ~200k by 02:06, mostly 1.5–2.5k-token drained reports and relief
    prompts. This law moves the verbs and prompts of laws 9–11 and 14 from
    the top to the steward; what those laws decide is unchanged.
    - **The lead** writes its session report to
      `docs/handoffs/whip-<date>.d/<lead-name>-report.md` and its final text
      is the one line `report <path> · <master sha> · <n>/<m> landed ·
      <done|drained>` ([swarm](swarm.md) law 32 carries the lead's side).
      The name leads with the lead's name because the harness refuses a
      subagent's `Write` of any file whose basename matches
      `^(REPORT|SUMMARY|FINDINGS|ANALYSIS).*\.md$` (case-insensitive,
      "Subagents should return findings as text…"; run of 2026-12-06:
      `report-lead-a.md` refused, the whole report came back inline). The
      same holds for every file a tree's subagent writes: never a basename
      starting with those words. **A report line whose file is missing**
      while the hand-back carries the report as text: the top writes that
      text verbatim to the path with one heredoc, reads none of it, and
      raises the steward event as usual — the tokens are already spent,
      the steward still digests.
      `relief now; I keep <units>`, `interim:` and `blocked on` stay the
      one-liners they are.
    - **Every lead and relief is spawned the same way**: `Agent(subagent_type:
      "swarm-lead", name: <name>, run_in_background: true, prompt: "your
      prompt is at docs/handoffs/whip-<date>.d/prompt-<name>.md")`. The
      prompt file holds what law 12's and law 10's prompts hold — `train
      mode` or `relief`, the train and its issues, the whip ledger, the
      lead's swarm ledger, the outgoing's files for a relief, the pinboard
      — plus every `routed:` issue of the train (law 27), so a relief
      inherits them. Its first line is the launch line — `train mode,
      train <t>: #… — ledger docs/handoffs/whip-<date>.md — swarm ledger
      docs/handoffs/swarm-<date>-<name>.md`, or for a relief `relief, train
      <t>: #… — ledger docs/handoffs/whip-<date>.md — outgoing <outgoing>
      is DEAD` (or `is DRAINING`) `— swarm ledger
      docs/handoffs/swarm-<date>-<name>.md` — and law 10's instructions for
      that kind of relief follow it. The top never reads it.
    - **The steward** is a fresh `train-steward`, spawned **foreground** in
      the turn the event arrives, its prompt the one line `steward: <event>
      — ledger docs/handoffs/whip-<date>.md — pins
      docs/handoffs/whip-<date>.d/pins.md`. It reads what it needs (the
      report file, the ledger, the pinboard), runs the whip verbs, writes
      any prompt file, and returns one line: up to two actions joined by
      ` ; ` — `spawn <name>` (its prompt file is written), `message <name>
      "<line>"`, `none`, `run may end` — then ` — ` and the chat line the
      top posts verbatim (an `unaccounted: #…` from law 26 rides in it).
      It never spawns or messages an agent: a subagent's child dies with
      it, a lead must be depth 1 (law 3), a sibling resume is unprobed
      (law 13). It makes no judgement on code: verbs, a sum, a prompt file. Expendable:
      nothing of it but its line reaches the top. Its verb lines: `mise run
      whip -- next-train --lead lead-<t>` (prints `no next train: <reason>`
      when none is queued, or the cap or the owner's stop refuses one — that
      is `run may end`); `mise run whip -- relieve --lead <name>` (prints the
      relief's name `relief-<t>-<k>`); `mise run whip -- needs-owner --lead
      <name> <n> '<the lead's line>'`; `mise run whip -- report` (prints the
      report file's path).
    - **Who does what, by event:**

      | Event (the `<event>` the top passes) | The top first | The steward | Its line |
      |---|---|---|---|
      | `start` — after the top's `whip start` and the pinboard seed | — | `next-train --lead lead-<t>`, the lead's prompt file | `spawn lead-<t>` |
      | `report <line> from <name>` (accepting lead) | — | `done --lead`, law 26's sum, law 14's live-Ready refill, `refused:` notes (law 25); the next train's prompt | `spawn lead-<t>` or `run may end` |
      | `report <line> from <name>` (draining lead) | — | `drained --lead`, `refused:` notes | `message <accepting> "<name> drained; its units are on master — continue"`, or `run may end` when the train's accepting lead is already `done` and nothing is queued (law 10: the later of the last `done` and the last `drained`) |
      | `relief now; I keep <units> from <name>` | — | `relieve --lead`, the draining relief's prompt — unless the kept units are every unit of the train not yet landed (law 33) | `spawn relief-<t>-<k>`, or `none` |
      | `stalled <name>` (law 9's stall row) | `TaskStop <name>` | `relieve --lead` (or `drained --lead` for a stopped draining lead), the dead-lead relief's prompt | `spawn relief-<t>-<k>` (or `message <accepting> "<name> stopped; its unlanded units are yours"`) |
      | `cut off <name>` (law 9, after its one `continue` was spent) | — | `relieve --lead`, the dead-lead relief's prompt | `spawn relief-<t>-<k>` |
      | `needs design #<n> from <name>` — raised on a lead's message, in any words, that `#<n>` needs design | — | `needs-owner --lead` | `none` |
      | `end` — after the top disarmed its wakes (law 8) | — | `report` | `none — <the report's header>` |

      The top keeps for itself what costs it no report: the wakes (law 8),
      the usage read (law 30), the tick table's reads and its `continue` /
      `TaskStop` (law 9), the Ready diff (law 27), the width call (law 31),
      the pinboard (law 28), the `wasted:` and `wakes:` notes (laws 8, 18).
      Lines that are not events (`interim:`, `blocked on`, a duplicate, a
      drone's report) still get nothing (law 16), and `blocked on` is still
      a `note` the top writes.
    - *Designed*, n=0: the first night reads off whether a foreground
      steward per event costs less than the report it replaces.
33. **A relief takes something over, or it is not spawned.** Law 29 is
    *"issues left? new lead"*; a lead whose `relief now; I keep <units>`
    keeps every unit of its train not yet landed hands over nothing. The
    lead does not send it ([swarm](swarm.md) law 39); if one arrives
    anyway, the steward checks the kept list against the whip ledger's
    unlanded units of the train plus every `routed:` issue noted for it
    (law 27: the ledger undercounts those), and when nothing is left over
    it runs no `relieve`, notes `no relief: <name> keeps all <k> left`,
    and answers `none` — the lead finishes its train. Its later `report`
    is handled as an accepting lead's (`done`, the next train) even if it
    reads `drained`: it was never marked `draining`.
    Run of 2026-12-06: lead-a kept the one unit not yet landed of eleven,
    relief-a-1 loaded ~42k, blocked, woke to 0 units, and cost two extra
    steward spawns.

## Frontmatter

- The skill, `name: swarm-train`; `description`: *Run the `Ready` queue
  unattended as a tree of subagents — `/swarm-train` from a session that
  stays up all night (a terminal, Remote Control, the web app) snapshots the
  board, puts `Ready` in one train (or `--size <n>` of them), and spawns one
  background `swarm-lead` per train, one at a time; the session itself is
  the top: it ticks on a scheduled wake, relieves a stalled or cut-off lead
  with a fresh one, records every outcome in the whip ledger, and the last
  `done` renders the morning report. Nothing runs outside the session. Use
  when the user says "swarm-train", "run the Ready queue overnight as a
  tree", "train the swarms"; a live `whip-<date>.md` ledger on disk makes
  the session its console, never a second start.*
- The agent, `name: swarm-lead`; `model: opus` (law 12); `tools: Bash,
  Read, Edit, Write, Grep, Glob, Agent, SendMessage, ListAgents, advisor`
  (`ListAgents` for law 23's cap-return check);
  `description`: *A swarm lead inside a swarm-train tree — spawned by the
  train's top session with `your prompt is at <prompt path>` (the file
  names the train, its ledgers and the pinboard, or a relief's). Reads the
  swarm skill (and relief's when relieving), applies its train-mode
  section, writes its session report to a file and returns one line
  pointing at it. Not for a standalone swarm (use /swarm).*
- The agent, `name: train-steward`; `model: sonnet` (law 32: verbs, a sum
  and a prompt file, no judgement on code); `tools: Bash, Read, Write,
  Grep, Glob` (no `Agent`, no `SendMessage`: it never spawns or messages,
  law 32); `description`: *The expendable digester inside a swarm-train
  tree — spawned fresh and in the foreground by the top with `steward:
  <event> — ledger <whip path> — pins <pins path>`. Reads the lead's report file and the whip ledger, runs the whip
  verb the event needs, checks the run's count sums, writes the next
  lead's or relief's prompt to a file, and returns one line: `spawn
  <name>`, `message <lead> "<line>"`, `none` or `run may end`, then the
  chat line. Never
  spawns or messages an agent. Not for anything outside a swarm-train
  run.*

## Knobs

- `whip start --cap 15 --stall-minutes 45 --tick-minutes 45 [--size <n>]` — the
  cap and stall threshold are Whip's; `tick-minutes` is new, bounded
  `[15, 55]` (law 8a: inside the one-hour cache lifetime); `--size`
  defaults to `all` (law 19: one train) and `<n>` caps issues per train as
  a trial override (law 15). The old default 4 plus the milestone/chain
  split cut 10 Ready issues into 2/2/2/4 (run #1565) and the owner folded
  the queue into one train by hand — hence the default. `next-train` skips
  a train left empty by `train drop` (#1565 left four).
- Drones in flight per lead: swarm law 4's 2–5 by default, moved by the
  top's `width <n>` up to 8, 10 on the owner's press (laws 19, 31), no
  code.
- Width thresholds (law 31, *designed*, no code): widen +2 a tick; 5 h
  surplus = owner stance pinned, reset ≤ 90 min, projection ≤ 60 %;
  weekly lean = 7 d reset ≤ 48 h, projection ≤ 75 %; narrow at projected
  5 h ≥ 95 %, or overage `rejected` with 5 h ≥ 85 %.
- Usage read paging (law 30): the newest page of 100 events plus at most
  two pages back.

## Open forks — options with costs, owner decides

**A. Concurrent leads — the keying half is settled** (law 20: `SWARM_LEDGER`
per lead, named in its brief; the `--as` flag was not built). Whether two
leads run at once, and how they share a train, is fork C's overlap (#1577).
Whip fork A's lean (a second lead only for a cheap train) carries over.
**B. Whip or swarm-train — closed** (owner, 2026-10-12: *"tree wins,
retire whip."*) → [ADR 0056](../adr/0056-overnight-runs-are-one-session-over-a-subagent-tree.md).
**C. Ready is one DAG — closed** (hub #1575; owner, 2026-10-11, folded
in two halves). One train, per-lead ledgers, claim = row → laws 19–21
(#1576). Strangler-fig overlap — background drones that wake their lead,
`relief now` at the notice, a `draining` lead state, the incoming's cap =
cap − the outgoing's in flight — → laws 4, 9, 10, 15, 16 (#1577; spike
2026-10-12 proved the wake; *b* "predict the last wave" and *c* "stay
sequential" were the rejected options). Not built, on purpose: `train
merge` (one train has no use for it), a referee in the top (two live files
plus law 21 need none while one lead accepts), the "run is a directory"
overview file (the whip ledger is it). Still open from the owner's model:
*"trains should be 4~8 issues, sized by issue size and parallelism"* is the
other end of the `--size` knob; the cap as a token-window budget (a spent
window kills every agent at once) is why the drone cap defaults to 2–5
and law 31 narrows before it widens.
**D. The relief cap — closed** (owner, 2026-11-12 and 2026-12-06) → law
29: reliefs are unbounded.
**E. The top's context over a night — closed** (owner, 2026-12-06) → law
28 (pinboard) and law 32 (report to file, a foreground steward digests,
the top only spawns). The relief-prompt template the post offered is
subsumed: the steward writes each prompt whole.
**F. Wider than one lead — open.** Law 31's lever is drones per lead. A
second accepting lead on independent units under surplus would reopen
fork C's overlap (two live ledgers, law 21's referee); not taken
2026-12-06 — the owner's 8 drones was "wide enough for a very wide run".

## What the files must not contain

- The skill: any probe narrative, issue number, date or corpus row; the
  tick's reasoning (the table, not the why); Whip's process model.
- The `swarm-lead` agent file: swarm's laws or cycle (it reads the skill);
  anything a brief would restate.
- Swarm's train-mode section: the top's tick or relief logic.
- The `train-steward` agent file: the top's tick, the width call, any
  thresholds; a lead's cycle.
- Any derived file: an owner quote, a date, an issue number.

## Foreign laws

- [swarm](swarm.md) law 4 — the top's `width <n>` (law 31) moves the
  lead's drones-in-flight cap; this charter keeps only the top's side:
  when it sends `width`, and the 8/10 ceiling the owner set.
- [swarm](swarm.md) law 32 — the lead's half of laws 25 (refused
  command, stop and report), 28 (read the pinboard, carry pins into
  briefs), 31 (apply `width`) and 32 (report to file, one-line final
  text); this charter keeps the top's and the steward's side.
- [swarm](swarm.md) law 39 — the lead's half of law 33: no `relief now`
  when it keeps everything left; this charter keeps the steward's
  `none`.

## Revisit when

- **`whip pin`** is built (law 28): the top appends through the verb, and
  `report` renders the pins; until then a heredoc append.
- **`whip report` prints `unaccounted: #…`** when its sections do not sum
  (law 26): the steward's sum becomes a read of that line.
- **`report`, `done` and `relieve` find a DONE run past midnight** —
  today they call the ledger lookup without its 36 h fallback (run #1726,
  2026-10-20, worked around with `TZ=Etc/GMT+12`); `note` and `show`
  already have it.
- **`train add` takes issues into the running train** (law 27): the
  `routed:` note and message become one verb, and the ledger's n/m stops
  undercounting.
- **`start` misses a Ready issue through the board cache** (run #1819:
  `gh-project list ready --json` left out #1804, a blocker of ten) — read
  the snapshot uncached at `start`.
- **A Fable review every so many landings** (owner ask, run #1726): a
  lead-side call for [swarm](swarm.md); Sage is out of train mode (law 13)
  and the advisor tool is the drone's — no law until the owner asks again.
- **Early relief** (owner, run of 2026-10-17: *"lead a is at 106k tokens?
  nowhere near 150k. why are they pussying out?"*) — unverified against
  swarm law 6's notice; a corpus scan reads it off before any law.
- **The first night with law 30–32**: the usage read's paging, the width
  thresholds, the measured weekly share, and whether a steward per event
  is cheaper than the report it replaces.
- **`whip start` flags the charter does not carry**: `--max-leads`,
  `max-leads` and `--ready` exist in the tool with no law here.

## Incident corpus

| Date | Where | What happened | Law |
|---|---|---|---|
| 2026-10-09 | spike #1518 | the four probe rows live in [whip](whip.md) § Incident corpus, dated 2026-10-09 | 3–8 |
| 2026-10-10 | run #1540 | first night: 11/11 landed, 4 leads, 15 drones, 2 h 32 min, no relief, no stall; three noop ticks at ~4 calls each on a warm cache | 3, 4, 9 |
| 2026-10-10 | run #1540 | #1536 reinstated and #1549/#1550 added mid-run by a sibling session; no verb, so the top edited the ledger through a python import of the tool; report titles blank for the added issues | 11, 14 |
| 2026-10-10 | run #1540 | `delete_trigger` "requires approval" in a bypass session ×5; wakes fired 33 min and 2 h after the end, the second rebuilding 82.5k of cache; `show` said "no whip run" after midnight | 8 |
| 2026-10-11 | probes | a CLI bypass session had no claude-code-remote tools at all; an auto-mode session with the allow rule deleted a wake first call | 8 |
| 2026-10-11 | run #1565 | 10 Ready → 2/2/2/4 trains at `--size 4`; owner folded them by hand via drop/add, leaving 4 empty trains `next-train` still handed out | knobs, C |
| 2026-10-11 | run #1565 | finished 19:20 after 2 h of a 15 h cap; bypass-mode top, allow rule present, 4 deletes refused; the tick and three boundary wakes armed at start fired into the finished run (2 by 22:18; the last two deleted 2026-10-12 01:40 from an auto-mode session) | 8, 18 |
| 2026-10-13 | run #1589 | bypass-mode top, run DONE: 00:15Z boundary delete + disable refused "requires approval"; the top blamed the allow rule (already present since 2026-10-11) and committed a duplicate; switched to auto by the owner, it deleted a probe wake first call. The Android client attaching to the same RC host had flipped another session bypass→auto (`permission_mode_seq` 2), which is why deletes "worked from the phone"; both filed via `/bug` 224a4a89-41c0-401a-98a1-bd14462b0f3b — drop the auto preflight once bypass deletes go through | 8 |
| 2026-10-14 | run #1620 | lead-a ended its turn six times in 29 min with drones in flight; each hand-back woke the top — on Fable by accident, meant Opus — for a turn on ~50k cached context | 22, 23, 24 |
| 2026-10-16 | session 153e4757 | window 53% used at start, reset in 1 h 05 stated in chat; boundary armed start + 5 h 05 (22:02 CEST); both leads 429 at ~17:35; the 17:44 tick fired into the limit, ran nothing, armed nothing; dead from the 18:00 reset to the owner's 18:13 message | 8, 8b |
| 2026-10-10 | run #1540 | drone-blob ended its turn on a backgrounded baseline → lead-a polled its transcript (owner killed it at 4 min); lead-b reported with a suite wait still running → a duplicate report 29 min later; lead-c2 ran the gate foreground and was clean | 16 |
| 2026-10-14/16 | sessions 6ac11163, 153e4757 | auto-mode classifier refused a drone's commit + `land` and then `git status`; eight worktrees left that it would not remove; the fix sat unlanded until the owner said "land it" | 25 |
| 2026-10-12, 2026-10-17 | sessions 83eb6242, eca76d3a | report header 10/12 (rows with two issues counted once) and 29/32 against the leads' 31/32, two issues in no section | 26 |
| 2026-10-20 | run #1726 | past midnight a DONE run was invisible to `done`/`report`/`relieve`; the third `relieve` failed the train after clean drains; `train add` refused the running train; the owner typed the live-Ready diff three times | 27, 29, *Revisit* |
| 2026-11-11 | run #1819 | the owner's run-wide notes (drone tiers, OpenCode invocation) pasted into lead-a's prompt; the top hand-wrote `whip-<date>.pins.md` as a stopgap | 28 |
| 2026-11-11 | run #1819 | `MAX_RELIEFS = 2` failed the only (24-issue) train at the third relief with 16 Ready, while relief-a-2 still drained; the cap was removed 2026-11-12 | 29 |
| 2026-11-11/12 | runs #1819, #1820 | the top at ~150k by 00:00 and ~200k by 02:06; drained reports 1.5–2.5k tokens each, a relief every 35–50 min under "go broad" | 32 |
| 2026-11-12, 2026-11-22, 2026-12-05 | sessions cee20969, fcd567ce, ece5f9ea | drones skipped the `SendMessage(<lead-name>, report)` act — all 8 of train a on 2026-12-05 — the harness calling the handback the only delivery; the inbox file and the handback carried every report. 2026-12-05: the `until … sleep 20` nap reached the 600 s cap and was auto-backgrounded | 4, 23 |
| 2026-12-06 | run #1877, session b6a917ba | 11/11 landed by one lead in 47 min; the harness refused lead-a's `Write` of `report-lead-a.md` (basename rule), the report came back inline and the top wrote it; `relief now; I keep 1874` with nothing else left spawned relief-a-1 for 0 units; its final `blocked on lead-a` matched the cut-off row; `get_session` had no `permission_mode`, the top read bypass from its prompt, the transcript first recorded `auto` on the owner's `go` after preflight; `date` printed `vr` | 8, 9, 30, 32, 33 |
| 2026-12-06 | run #1877 | the auto-mode classifier refused `gh issue comment` ×3 from a lead and two drones ("Undermining Oversight", "Unsanctioned Communication"); four follow-ups stranded in the report. Owner allowed it by an `autoMode.allow` sentence in the user settings the same evening; a headless auto-mode session's Haiku subagent then ran `gh issue create` ×5 and `gh issue close --comment` ×1 (#1878–#1881 and a duplicate it closed) with no refusal — n=1, no before/after control, `gh issue comment` itself not re-run | — (settings) |
| 2026-12-06 | session 33807bfc (probe) | `get_session` `rate_limit_info` carried only `resetsAt`; `list_events` `rate_limit_event` carried `unifiedWindows` five_hour 0.11 / seven_day 0.18 with each `resetsAt`, `overageStatus: rejected` | 30 |

## Fold digest — board `swarm-train — skill feedback board`

- 2026-10-11 · `law-candidate` lead limit is context, train size trial-only → law 15
- 2026-10-11 · `friction` no add/undrop verb mid-run → law 11, `whip train add`
- 2026-10-11 · `friction` wakes not disarmable; blank titles for added issues → law 8, titles at render
- 2026-10-11 · `autopsy` uncached stray wakes, `show` broken past midnight → law 8; `show` reads the newest ledger of 36 h
- 2026-10-11 · `law-candidate` watch ends when Ready is empty → law 14
- 2026-10-11 · `gotcha` ×2 trigger tools absent / allowlisted delete works → law 8 (tool check, `/loop` fallback)
- 2026-10-11 · `autopsy` ×2 #1565 wasted wakes → law 8 (≤2 pending, re-armed by successor; bypass refuses), law 18
- 2026-10-11 · `friction` 2/2/2/4 trains, empty trains handed out → knobs (`--size all`, `next-train` skips empty)
- 2026-10-11 · `law-candidate` ×3 one DAG, window-budget cap, strangler-fig relief, run directory → fork C; one DAG and per-lead files settled 2026-10-12 (#1576) → laws 19–21, law 10 amended; the overlap settled 2026-10-12 (#1577, spike: a depth-2 background drone's `SendMessage` resumes its depth-1 lead) → laws 4, 9, 10, 15, 16, the cost model; fork C closed
- 2026-10-13 · `autopsy` #1589 bypass top can't disarm, A/B'd to auto → law 8 (auto-mode preflight via `get_session`)
- 2026-10-15 · `friction` each hand-back is a top turn at Fable price → law 23 (bounded foreground nap on an inbox file; the hand-back line of law 22 is the fallback), law 24 (top model preflight)
- 2026-10-16 · `gotcha` boundary at start + 5 h 05 missed the 18:00 reset; dead tick left no successor → law 8b (arm at `resetsAt` + 5 min, re-read each boundary; the boundary turn resumes cut-off leads and re-arms a lost tick)
- 2026-10-17 · `law-candidate` stated reset ignored, default applied → law 8b (an owner-stated reset or `resetsAt` is the input, + 5 h 05 the fallback; the `wakes:` note echoes chosen vs given)
- 2026-10-17 · `friction` refused commands left work unlanded → law 25 (the top's half; the drone's and lead's half folded into swarm law 32)
- 2026-10-17 · `friction` Landed n/m disagrees with the leads → law 26 (the sum is checked before it is reported); the `unaccounted:` line in `whip report` → *Revisit when*
- 2026-10-21 · `friction` midnight lookup, relief cap counting drains, `train add` on a running train → law 29 (unbounded reliefs), law 27 (routed by message), the rest → *Revisit when*
- 2026-11-09 · `probe` owner's repeated live-Ready step; Fable review cadence; early relief → law 27; the other two → *Revisit when*
- 2026-11-11 · `law-candidate` run pinboard → law 28 (top-written `whip-<date>.d/pins.md`, the stopgap's file moved into the run directory, named in every lead prompt; `whip pin` → *Revisit when*)
- 2026-11-12 · `autopsy` relief cap fails a big train → law 29, fork D closed; cached Ready snapshot → *Revisit when*
- 2026-11-12 · `friction` the top's context outgrows a night → law 32 (report to file, a foreground steward per event, the top only spawns), fork E closed
- 2026-12-06 · `friction` (moved from swarm's board, three runs) drones never send the `SendMessage` act; the nap auto-backgrounded at 600 s → law 4 (two final acts: inbox file, then the report as text), law 23 (bounded `for i in $(seq 27)` nap, 9 min); swarm law 32 follows
- 2026-12-06 · `gotcha` lead's report `Write` refused → law 32 (the file is `<lead-name>-report.md`: the harness refuses a subagent `Write` of a `report*`/`summary*`/`findings*`/`analysis*` `.md` basename; a missing file → the top writes the inline text verbatim, unread); the heredoc workaround rejected — the name is the cause
- 2026-12-06 · `law-candidate` relief keeping everything left → law 33 (steward answers `none`), swarm law 39 (the lead does not send it)
- 2026-12-06 · `gotcha` a relief's final `blocked on` read as cut off → law 9 (waiting, `noop`; `drained` is its wake)
- 2026-12-06 · `friction` no `permission_mode` in `get_session` → law 8 (read the last `permissionMode` of the top's own transcript; a slash-started first turn has none, so ask and re-read after the owner's typed reply); "bypass is at least auto" rejected — law 8's refusals were bypass's
- 2026-12-06 · `friction` subagents refused `gh issue comment` → the auto-mode classifier, fixed by an owner-approved `autoMode.allow` sentence in the user settings, a subagent then filed #1878–#1881 in auto with no refusal (n=1); the run-end Haiku clerk rejected — a clerk is a subagent under the same classifier; corpus row
- 2026-12-06 · `probe` (a) `rate_limit_event` page-back worked → no change; (b) Dutch `vr` → law 30 (`LC_ALL=C date`); (c) `hygiene --fix` closed hub #1857 → rejected: both its children were closed, the close is correct

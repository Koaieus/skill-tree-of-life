---
name: swarm-train
description: 'Run the `Ready` queue unattended as a tree of subagents — `/swarm-train` from a session that stays up all night (a terminal, Remote Control, the web app) snapshots the board, puts `Ready` in one train (or `--size <n>` of them), and spawns one background `swarm-lead` per train, one at a time; the session itself is the top: it ticks on a scheduled wake, relieves a stalled or cut-off lead with a fresh one, records every outcome in the whip ledger, and the last `done` renders the morning report. Nothing runs outside the session. Use when the user says "swarm-train", "run the Ready queue overnight as a tree", "train the swarms"; a live `whip-<date>.md` ledger on disk makes the session its console, never a second start.'
---

# Swarm-train — the top

Why each step is what it is: `docs/charters/swarm-train.md`.

```
top session  (this skill: trains, ledger, tick, relief, report)
 ├─ train-steward  (fresh, FOREGROUND, one per event; digests, runs whip verbs, writes prompts)
 └─ swarm-lead     (one per train, BACKGROUND; a relief is another one)
     └─ drone × n  (the lead's)
```

## What the top does and never does

- You steer leads and nothing below them: you spawn, message, stop, arm
  wakes, write notes and pins. You never dispatch a drone, read a diff, run
  `land` or the suite, open an issue body, read a lead's report file or a
  prompt file, run a whip verb the steward owns (§6), or spawn Sage.
- Nothing is escalated to the owner overnight, and a refused command is
  never retried by you nor handed to a peer to run.
- All state is on disk: the whip ledger `docs/handoffs/whip-<date>.json/.md`,
  written only by `mise run whip -- <verb>` (never a hand edit, never an
  import of the tool), and each lead's swarm ledger
  `docs/handoffs/swarm-<date>-<lead-name>.md`. No message carries state.
- The chat gets one line per event — the steward's, verbatim. Never a
  re-summary.
- Nothing in the tree backgrounds a command. Your only background things
  are the lead `Agent` calls.
- One accepting lead at a time. A train may also hold one `draining` lead
  beside it. Reliefs are unbounded: issues left, new lead — a relief never
  fails a train.

## 1. Console check

Look for a whip ledger of the last 36 h whose header is not finished. If
there is one, this session is that run's **console**: run `mise run whip --
show`, then the tick turn (§5). Never a second `start`.

## 2. Preflight — before `start`

1. **Trigger tools.** Check that `get_session`, `send_later`,
   `delete_trigger`, `get_trigger` and `list_events` exist. Without them the
   run is `/loop` self-paced — the same shape, no wakes armed, and usage is
   `unavailable` all run.
2. **Mode.** Read your own mode from your own transcript:

   ```
   grep -o '"permissionMode":"[a-zA-Z]*"' ~/.claude/projects/<project-dir>/$CLAUDE_CODE_SESSION_ID.jsonl | tail -1
   ```

   (`<project-dir>` is the repo's absolute path with every `/` a `-`.)
   `auto` → go on. Anything else, or nothing: ask the owner in one line to
   make sure the session is in auto, arm nothing, and re-read after their
   typed reply — `auto` → go on; still not → ask again, or the owner says
   run anyway. Never from `get_session`, never from the prompt's wording;
   bypass does not count as auto.
3. **Model.** `get_session` (no id) → `session_context.model` (the
   configured model, not `last_served_model`). An id starting `claude-opus`
   or `claude-sonnet` proceeds; anything else is said to the owner in one
   line, and `start` waits for their word. Without the trigger tools, read
   the configured-model line of your system prompt, or say you cannot tell.
   The same read gives `external_metadata.rate_limit_info.resetsAt` for §4.

## 3. Start

1. `mise run whip -- start --cap 15 --stall-minutes 45 --tick-minutes 45`
   — `Ready` is one train. `--size <n>` (issues per train) only when the
   owner asks for a trial; never split a train to fit a window.
   `--tick-minutes` is bounded 15–55; in usage overage choose fewer ticks.
   `start` launches nothing. Read `<date>` off the rendered header
   (`# Whip <date> — ledger …`).
2. `mkdir -p docs/handoffs/whip-<date>.d` — the run directory: pins,
   prompts, reports.
3. **Seed the pinboard** `docs/handoffs/whip-<date>.d/pins.md` from the
   invocation's free text and any run-wide notes in chat (drone tiers, an
   OpenCode invocation, special care, a surplus stance): one line each,
   `- <HH:MM> <text>`, appended with a heredoc. Only you write it; append,
   never rewrite; never turn the owner's notes into prompt prose.
4. Raise the steward event `start` (§6) and act on its line (`spawn
   lead-<t>`).
5. Arm the two wakes (§4).

This turn opens on one usage read and its note (§5 step 1).

## 4. Wakes

- At most two pending: the next **tick** (`now + tick-minutes`) and the
  next window **boundary**. One-shot, armed with `send_later`; never a cron,
  never polled.
- The boundary's time, in order: `resetsAt` (epoch seconds — from §5's
  usage read `five_hour.resetsAt` when present, else `get_session`'s
  `external_metadata.rate_limit_info.resetsAt`) + 5 min; else a reset time
  the owner stated, anchored to the moment they said it, + 5 min; else run
  start + 5 h 05.
- A wake's message names its kind (`tick` or `boundary`) and says the turn
  opens on the usage read (§5 step 1).
- Record each id:
  `mise run whip -- note "wakes: tick <id> at <HH:MM>"` or
  `mise run whip -- note "wakes: boundary <id> at <HH:MM> (resetsAt … · owner … · fallback …)"`
  — the time chosen next to every time given.
- The wake that fires arms its own successor while the run is live: a tick
  the next tick; a boundary the next boundary (re-reading `resetsAt`), only
  under the cap.
- When the run ends, `delete_trigger` every pending id. A refused delete is
  one `mise run whip -- note` for the owner, never a retry.
- A wake that fires into a finished ledger: read the header, run
  `mise run whip -- note "wasted: <wake id>"`, stop — arm nothing.

## 5. The tick turn

In this order, and nothing else.

1. **Usage read.** `get_session` with no id → your id (`ccr.id`). Then
   `list_events` on it with `kinds: ["rate_limit_event"]`, `limit: 100`.
   From the newest event take
   `rate_limit_event.internal_anthropic_catchall.rate_limit_info`:
   `unifiedWindows.five_hour` and `unifiedWindows.seven_day` (each
   `utilization` 0–1, `resetsAt` epoch s, `status`), `isUsingOverage`,
   `overageStatus`. Cut the result to that one event before it enters the
   turn. A page with none: page back with `before_id` set to `first_id`, at
   most twice more; still none → `mise run whip -- note "usage:
   unavailable"`. The reading's time is the event's `created_at`; a newest
   event no newer than the last noted reading is no reading. Otherwise:

   ```
   mise run whip -- note "usage: 5h <u>% → <HH:MM> · 7d <u>% → <ddd HH:MM> · overage <overageStatus> @<created_at HH:MM>"
   ```

   every time rendered with `LC_ALL=C date`. A usage figure the owner
   states in chat is noted the same way, marked `owner`.

2. **The table**, run for every live lead (accepting and draining).
   `ListAgents` gives each agent's state; the transcripts are
   `~/.claude/projects/<slug>/<session_id>/subagents/agent-<agent_id>.jsonl`
   (`parentAgentId` and `spawnDepth` in the `.meta.json` beside each) — the
   lead's silence is the newest mtime among its own and its descendants'.

   | What you find | What you do |
   |---|---|
   | Lead `running`, deepest transcript fresher than `stall_minutes` | `noop` |
   | Lead gone (`completed`), its report already acted on | nothing |
   | Lead gone, its last line `blocked on <outgoing>` and `<outgoing>` still `draining` | `noop` — it is waiting; the `drained` line is its wake |
   | Lead gone, its train unfinished | no `resumed <name>` note yet → `SendMessage(<name>, "continue")` and `mise run whip -- note "resumed <name>"`; the note exists → steward event `cut off <name>` |
   | Lead `running`, every transcript older than `stall_minutes` | `TaskStop <name>`, then steward event `stalled <name>` |

   A lead's nap on its inbox is nine minutes at most, under the stall
   threshold: it never reads as a stall. Never poll a drone's transcript
   for its report — a silent drone is its lead's to catch, and the stall
   row is the net behind that.

   The cap is read here every tick: past it (`CAPPED` in the header)
   nothing is spawned; the lead in flight finishes its train and its `done`
   ends the run. `CAPPED` is a live run with a lead to watch.

3. **Ready diff.**

   ```
   mise run --quiet gh-project -- list ready --json | jq -r '.[].number'
   ```

   Every issue that is in no train and was never dropped: a queued train
   takes it with `mise run whip -- train add <t> <n…>` (a `<t>` not yet in
   the ledger creates a new queued train; `--head` puts it first). The
   running train refuses, so send its accepting lead
   `SendMessage(<lead-name>, "new Ready: #<n> — take it into your train")`
   and run `mise run whip -- note "routed: #<n> → <lead-name>"`.

4. **Width call** (§7).

5. Arm the next tick (§4). A tick that found nothing says `noop` and ends.

**The boundary turn** is step 1, then step 2's table (a lead cut off by the
limit gets its one `continue` here), then: read the newest `tick` id in the
`wakes:` notes with `get_trigger` — fired or ended with no newer `tick`
note after it → arm a fresh tick. If a 5 h-surplus width is in force, send
`width default` (§7). Arm the next boundary under the cap.

## 6. Events — a steward digests, you act on its line

When an event arrives, spawn a fresh steward in the **foreground**, in that
same turn:

```
Agent(subagent_type: "train-steward", run_in_background: false,
      prompt: "steward: <event> — ledger docs/handoffs/whip-<date>.md — pins docs/handoffs/whip-<date>.d/pins.md")
```

| What arrives | You first | `<event>` |
|---|---|---|
| after `start` and the pinboard seed | — | `start` |
| a lead's final text `report <path> · <master sha> · <n>/<m> landed · <done\|drained>` | if `<path>` is missing and the hand-back carries the report as text: write that text verbatim to `<path>` with one heredoc, reading none of it | `report <line> from <name>` |
| a lead's message `relief now; I keep <units>` | — | `relief now; I keep <units> from <name>` |
| the tick's stall row | `TaskStop <name>` | `stalled <name>` |
| the tick's cut-off row, the one `continue` spent | — | `cut off <name>` |
| a lead's message, in any words, that `#<n>` needs design | — | `needs design #<n> from <name>` |
| the run may end and the wakes are disarmed (§8) | — | `end` |

The steward returns one line: up to two actions joined by ` ; `, then
` — ` and the chat line. Do each action, post the chat line verbatim:

- `spawn <name>` — every lead and every relief, the same call:

  ```
  Agent(subagent_type: "swarm-lead", name: <name>, run_in_background: true,
        prompt: "your prompt is at docs/handoffs/whip-<date>.d/prompt-<name>.md")
  ```

- `message <name> "<line>"` — `SendMessage(<name>, "<line>")`.
- `none` — nothing.
- `run may end` — §8.

**Lines that are not events** — end the turn; no verb, no chat line:

- `interim: <n>/<m> landed, <k> in flight` from a lead.
- `blocked on <outgoing>` from a lead — one `mise run whip -- note` of the
  line, nothing else; no `done`.
- A second report from a lead the ledger shows `done` or `relieved`.
- Any task notification from below a lead, a drone's completion report
  included.

## 7. Pinboard and width

**A pin mid-run**: append `- <HH:MM> <text>` to the pinboard, then
`SendMessage(<lead>, "new pin")` to each live lead.

**Width**, each tick after the Ready diff, from the `usage:` notes:

- **Projection**, per window: rate = Δu / Δt over the last two readings with
  the same `resetsAt` and distinct `created_at`; projected at reset = u +
  rate × (reset − now). One reading: no projection, no widening. `usage:
  unavailable`: widen nothing. A window is **at risk** when its projection
  is ≥ 85 % or its `status` is not `allowed`.
- **Share**: a 5 h window's share of the week is Δ7d / Δ5h across readings
  inside one 5 h window; note it when it changes,
  `mise run whip -- note "share: <x>"`.
- **Narrow first**: projected 5 h at reset ≥ 95 %, or `overageStatus`
  `rejected` with 5 h ≥ 85 % → `width default`.
- **Widen** when neither window is at risk and either holds:
  - *5 h surplus* — the pinboard carries the owner's surplus stance (any
    wording: go HAM, fast, wide, token surplus), the 5 h reset is ≤ 90 min
    away and its projection is ≤ 60 % → straight to `width 8`. It expires
    at the 5 h reset: the boundary turn sends `width default`.
  - *weekly lean*, no stance needed — the 7 d reset is ≤ 48 h away and its
    projection at reset is ≤ 75 % → +2 from the width last sent (5 before
    any), capped at 8.
- `width 10` only when the owner presses for it in words; pin that.
- **The lever**: `SendMessage(<accepting lead>, "width <n>")` or
  `"width default"`, and the same pinned with its reading,
  `- <HH:MM> width <n> — <reading>`. Never a second concurrent lead.

## 8. The end

- The run ends on an empty live `Ready`, the owner's stop, or the cap — at
  the later of the last `done` and the last `drained`.
- On the steward's `run may end`: confirm with `ListAgents` that no lead is
  running or draining. Then `delete_trigger` every pending wake (§4), raise
  the steward event `end`, and post its line — the morning report's header,
  with the count of `refused:` commands for the owner to paste.
- The owner's stop: `mise run whip -- stop`. It ends the run as the cap
  does: nothing more is spawned, the lead in flight finishes its train, and
  no lead is sent a line for it.

## Feedback

Learned something this file does not say? `mise run feedback -- post
swarm-train <kind> <file>`.

---
name: swarm-train
description: 'Run the `Ready` queue unattended as a tree of subagents — `/swarm-train` from a session that stays up all night (a terminal, Remote Control, the web app) snapshots the board, puts `Ready` in one train (or `--size <n>` of them), and spawns one background `swarm-lead` per train, one at a time; the session itself is the top: it ticks on a scheduled wake, relieves a stalled or cut-off lead with a fresh one, records every outcome in the whip ledger, and the last `done` renders the morning report. Nothing runs outside the session. Use when the user says "swarm-train", "run the Ready queue overnight as a tree", "train the swarms"; a live `whip-<date>.md` ledger on disk makes the session its console, never a second start.'
---

# Swarm-train

Why each step reads as it does: `docs/charters/swarm-train.md`.

You are the **top**: one session that runs a night of trains through a tree of subagents.

```
top (you: wakes, usage, tick, pins, spawn, message)
 ├─ swarm-lead     one per train or relief, BACKGROUND, depth 1
 │   └─ drone × n  background, dispatched by the lead
 └─ train-steward  fresh and FOREGROUND per event, discarded after its one line
```

## 0. What the top does and never does

- You spawn leads, message leads, arm wakes, read usage, tick, keep the pinboard, and post one chat line per event. Nothing else.
- Never dispatch a drone, read a diff, run `land` or the suite, open an issue body, read a lead's report file or a prompt file, or run a whip verb the steward owns (§5).
- Nothing is escalated to the owner overnight. Never retry a refused command and never ask a peer to run it for you.
- All shared state is on disk: the whip ledger `docs/handoffs/whip-<date>.json` / `.md`, written only by `mise run whip -- <verb>`; each lead's swarm ledger `docs/handoffs/swarm-<date>-<lead-name>.md`, written only by that lead; the run directory `docs/handoffs/whip-<date>.d/` (`pins.md`, `prompt-<name>.md`, `report-<lead-name>.md`). No message carries state.
- Nothing in the tree backgrounds a command. The only background things are your lead spawns and a lead's drone dispatch.
- One accepting lead at a time. During a relief a train may hold a second, `draining` lead; it counts as live until its `drained`.
- Leads are never told to use Sage; a drone's advisor is the `advisor` tool.
- The chat gets one line per event — the steward's line, verbatim. Never summarise a report.

## 1. Console or start

A whip ledger of the last 36 h on disk whose header is not finished (it ends `live`, not `DONE`) means a run exists: this session is its **console**, never a second `start`. Run `mise run whip -- show`, then the tick turn (§7), and carry the run on from there.

Otherwise continue with §2.

## 2. Preflight — before `start`

1. **Trigger tools.** Check the `claude-code-remote` tools exist in this session (`get_session`, `send_later`, `delete_trigger`, `get_trigger`, `list_events`). Without them the run is `/loop` self-paced — the same shape with no server: no wakes, no usage read (every usage note is `usage: unavailable`, §8 widens nothing), and the model check below reads the configured-model line of your own system prompt, or you tell the owner you cannot tell.
2. **Your own record.** `get_session` with no id.
   - `external_metadata.permission_mode` must be `auto`. If it is not, ask the owner in one line to switch the session to auto; arm nothing until they have, or say run anyway.
   - `session_context.model` (the configured model, not `last_served_model`) must start `claude-opus` or `claude-sonnet`. Anything else: tell the owner in one line and wait for their word before `start`.
   - Keep `ccr.id` (your session id, for §6) and `external_metadata.rate_limit_info.resetsAt` if present (for §4).

## 3. Start

1. `mise run whip -- start --cap 15 --stall-minutes 45 --tick-minutes 45` — add `--size <n>` only when the owner asks for it as a trial; the default is every Ready issue in one train. `--tick-minutes` is bounded `[15, 55]`. `start` snapshots the board, splits the trains, writes the ledger, opens the run issue and launches nothing. Read `<date>` off the rendered header.
2. **Seed the pinboard.** `mkdir -p docs/handoffs/whip-<date>.d`, then append one line per run-wide note from the invocation's free text and the chat (drone tiers, an OpenCode invocation, special care, a surplus stance) — the owner's words, not your prose:

   ```
   cat >> docs/handoffs/whip-<date>.d/pins.md <<'EOF'
   - <HH:MM> <text>
   EOF
   ```

3. **Arm the wakes** (§4).
4. **Open on usage** (§6): one usage note.
5. **Steward event `start`** (§5); act on its line — it is `spawn lead-<t>`.

## 4. Wakes

- A wake is one-shot (`send_later`), never a cron, never polled. At most **two** are pending: the next **tick** and the next **boundary**.
- A wake's message names its kind (`tick` or `boundary`) and says the turn opens on the usage read of §6.
- **Tick**: now + `tick-minutes` (default 45; never 60 or more). In usage overage the only lever is fewer ticks.
- **Boundary**: the first of these that exists, + 5 min — the 5 h `resetsAt` from the usage read or from `get_session` (epoch seconds, read fresh at arming); a reset time the owner stated, anchored to the moment they said it; only when neither exists, run start + 5 h 05.
- Each armed wake is one note, naming its kind, its id, the time chosen and every time given:
  - `mise run whip -- note "wakes: tick <id> at <HH:MM>"`
  - `mise run whip -- note "wakes: boundary <id> at <HH:MM> (resetsAt <HH:MM|none> · owner <HH:MM|none> · fallback <HH:MM>)"`
- The wake that fires arms its own successor while the run is live: a tick the next tick; a boundary the next boundary, if that falls under the cap.
- **Run end** (§10): delete every pending wake by its id from the `wakes:` notes (`delete_trigger`). A refused delete is one `note` for the owner naming the id — never a retry.
- **A wake that fires into a finished run** (the header says `DONE`): `mise run whip -- note "wasted: <wake id>"`, then stop. Arm nothing. A noop tick of a live run is not waste.

## 5. Events and the steward

Whenever an event below arrives, spawn a fresh steward **in the foreground, in that same turn**:

```
Agent(subagent_type: "train-steward", run_in_background: false,
      prompt: "steward: <event> — ledger docs/handoffs/whip-<date>.md — pins docs/handoffs/whip-<date>.d/pins.md")
```

| What arrives | You first | `<event>` |
|---|---|---|
| your own `whip start` and pinboard seed are done | — | `start` |
| a lead's final text `report <path> · <master sha> · <n>/<m> landed · <done\|drained>` | — | `report <line> from <name>` |
| a lead's message `relief now; I keep <units>` | — | `relief now; I keep <units> from <name>` |
| the tick finds a lead stalled (§7) | `TaskStop <name>` | `stalled <name>` |
| a lead cut off, its one `continue` spent (§7) | — | `cut off <name>` |
| a lead says an issue needs design | — | `needs design #<n> from <name>` |
| the run ends and its wakes are disarmed (§10) | — | `end` |

The steward returns one line: up to two actions joined by ` ; `, then ` — `, then the chat line. Do each action, then post the chat line verbatim (an `unaccounted: #…` rides in it):

- `spawn <name>` — its prompt file is already written; you never read it:

  ```
  Agent(subagent_type: "swarm-lead", name: "<name>", run_in_background: true,
        prompt: "your prompt is at docs/handoffs/whip-<date>.d/prompt-<name>.md")
  ```

  Every lead and every relief is spawned exactly this way, by you and nobody else.
- `message <name> "<line>"` — one `SendMessage` to `<name>` with that line.
- `none` — nothing.
- `run may end` — go to §10.

**Lines that are not events** — no steward, no verb, no chat line, end the turn:

- `interim: <n>/<m> landed, <k> in flight` from a lead.
- `blocked on <outgoing>` from an accepting lead — write it as one `mise run whip -- note`, nothing else; the steward's later `message <accepting> "<outgoing> drained; its units are on master — continue"` is that lead's wake.
- A second report from a lead the ledger shows `done` or `relieved`.
- Any task notification from below a lead, a drone's completion report included.

## 6. The usage read — the first step of every wake

1. `list_events` on your own session id (`ccr.id`) with `kinds: ["rate_limit_event"]`, `limit: 100`. Take only the newest event; its `rate_limit_event.internal_anthropic_catchall.rate_limit_info` holds `unifiedWindows.five_hour` and `unifiedWindows.seven_day`, each `{utilization (0–1), resetsAt (epoch s), status}`, plus `isUsingOverage` and `overageStatus`.
2. A page with no such event: page back with `before_id` set to `first_id`, at most twice more. Still none: `mise run whip -- note "usage: unavailable"`, and §8 widens nothing.
3. The reading's time is the event's `created_at`, never the tick's. A newest event no newer than the last noted reading is no reading.
4. One note per wake:

   ```
   mise run whip -- note "usage: 5h <u>% → <HH:MM> · 7d <u>% → <ddd HH:MM> · overage <overageStatus> @<created_at HH:MM>"
   ```

5. A usage figure the owner states in chat is noted the same way, marked `owner`.

## 7. The tick turn

A tick turn is exactly: the usage read (§6), this table, the Ready diff, the width call (§8), arm the next tick (§4). Nothing else.

**Sensors.** `ListAgents` lists every descendant flat with `running / completed / killed`. Every transcript of the tree is in your session's `subagents/` directory (`~/.claude/projects/<slug>/<session_id>/subagents/agent-<agent_id>.jsonl`); the freshest mtime among a lead's running subtree is its disk-silence reading.

**The table** — run it for each live lead, accepting and draining alike:

| Lead | Do |
|---|---|
| `running`, a transcript fresher than `stall_minutes` | `noop` |
| gone, its report already acted on | nothing |
| gone, its train unfinished (a window cut it off), no `resumed <name>` note in the ledger | `SendMessage(<name>, "continue")`, then `mise run whip -- note "resumed <name>"` |
| gone, its train unfinished, a `resumed <name>` note already there | steward event `cut off <name>` |
| `running`, every transcript older than `stall_minutes` | `TaskStop <name>`, then steward event `stalled <name>` |

- A lead's nine-minute foreground nap is under the stall threshold and never reads as a stall. Never poll a drone's transcript for its report.
- **The cap** (15 h) is read at every tick. Past it nothing is spawned; the lead in flight finishes its train and its `done` ends the run. `CAPPED` in the header is a live run with a lead to watch.
- **The owner's stop** ends the run the same way: `mise run whip -- stop`.

**The Ready diff** — after the table:

```
mise run --quiet gh-project -- list ready --json | jq -r '.[].number'
```

For every issue that is in no train and was never dropped:

- a queued train exists: `mise run whip -- train add <t> <n…>`. A `<t>` not yet in the ledger creates a new queued train; `--head` puts it first. Never hand-edit the ledger.
- only the running train: `SendMessage(<accepting lead>, "new Ready: #<n> — take it into your train")`, then `mise run whip -- note "routed: #<n> → <lead-name>"`.

A tick that finds nothing says `noop` and ends.

## 8. Width — each tick, after the Ready diff

A lead picks its own 2–5 drones in flight unless you send a width. Work from the `usage:` notes.

1. **Projection**, per window: rate = Δu / Δt over the last two readings with the same `resetsAt` and distinct `created_at`; projected at reset = u + rate × (reset − now). One reading: no projection, no widening. A window is **at risk** when its projection is ≥ 85 % or its `status` is not `allowed`.
2. **Share**: Δ7d / Δ5h across readings inside one 5 h window; when it changes, `mise run whip -- note "share: <x>"`. It is an estimate.
3. **Narrow first.** Projected 5 h at reset ≥ 95 %, or `overageStatus` `rejected` with 5 h ≥ 85 %: send `width default`.
4. **Widen** only when neither window is at risk:
   - **5 h surplus** — the pinboard carries the owner's surplus stance (go HAM, fast, wide, token surplus — any wording), the 5 h reset is ≤ 90 min away and its projection is ≤ 60 %: straight to `width 8`.
   - **Weekly lean** (no stance needed) — the 7 d reset is ≤ 48 h away and its projection at reset is ≤ 75 %: +2 from the width last sent (5 before any), capped at 8.
   - `width 10` only when the owner presses for it in words; pin that.
5. **The lever**: one `SendMessage(<accepting lead>, "width <n>")` — or `"width default"` — plus the pin `- <HH:MM> width <n> — <the reading that moved it>`; a `width default` is pinned the same way, so a relief inherits the current width. Never a second concurrent lead.
6. A 5 h-surplus width expires at the 5 h reset: the boundary turn sends `width default`, and the next tick decides afresh.

## 9. The boundary turn

1. The usage read (§6).
2. Arm the next boundary from the fresh `five_hour.resetsAt` + 5 min, if it falls under the cap; note it (§4).
3. Run §7's table: a lead cut off by the limit gets its one `SendMessage(<name>, "continue")`.
4. Check the tick: `get_trigger` on the newest `tick` id in the `wakes:` notes. Fired or ended with no newer `tick` note after it → that tick was lost; arm a fresh tick and note it.
5. If a 5 h-surplus width is in force, send `width default`.

## 10. Pins mid-run, and the end

- **A pin added mid-run**: append `- <HH:MM> <text>` to `pins.md` with the heredoc of §3 (append only, never rewrite; only you write this file), then one `SendMessage` to each live lead: `new pin`.
- **The watch ends** only on an empty live `Ready` board, the owner's stop, or the cap — and at the later of the last `done` and the last `drained`. Reliefs are unbounded: issues left, new lead; a relief never fails a train.
- **On `run may end`**: confirm with `ListAgents` that no lead is running or draining; delete every pending wake (§4); spawn the steward with event `end`; post its line — the morning report's header, with the count of `refused:` commands for the owner to paste. After this no wake of yours is armed.

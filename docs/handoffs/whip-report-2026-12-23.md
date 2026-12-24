# Whip report 2026-12-23

**CAPPED at 15.0h · Landed 25/27 · 222 commits `e61b3ca..master` · back to Needs design 0 · orphaned In progress 0 · dropped 0 · still Ready 2**

## Landed
- #1899 Element pools: a cast's forged points are billed to the pools and paid at launch
- #1900 Element pools: the forge steps Lightning rung to rung, and the turn panel shows each pool
- #1901 A volley carries a reach and stacks: the plan, the wire and the bill
- #1907 A volley's reach and stacks land: the resolve, the stacks rider and the volley's shape share
- #1902 The ranged tray sets a volley's reach and stacks: two element sockets, remembered settings, the reach drawn on the target
- #1903 An arrow that carries stacks wears the element's arrow look
- #1904 The element arrows go: the Fire, Ice and Lightning ammo types, their bins and the reload that minted them
- #1894 Melee: element addons are paid from the pool
- #1895 Go-offs: a hit head carries a list of incoming parties and the go-off sums them
- #1896 Melee: a swing's reach in plan, wire, resolve and spend
- #1897 Melee tray: the reach socket and the pool readout
- #1893 The AI spends its element pools: from a tier up, the largest reach and then stacks it can afford, on the attack it chose
- #1905 Ranged: the volley cap moves from the turn to the target (two volleys a target a turn)
- #1910 The ranged tray says why a spent target cannot be shot
- #1916 Blasts: repeat go-offs at one node re-pulse one disc instead of stacking, and the arrow gallery fires a reach
- #1917 A volley's reach is marked on its target from the wind-up until the last arrow lands
- #1919 A blade that carries a reach wears the reach element's colour on its edges
- #1921 A reach's aim-time drawing reads as its element: a Fire ring in Fire's tint, and the nodes its disc takes in marked
- #1923 A swing's reach is drawn on the board before the swing: the shape around each predicted contact
- #1925 The ranged tray says what the volley's load does: the reach and stacks in words, the pools' bill, a trimmed setting, the volleys left at the target
- #1932 The melee tray's prompt names the wrong button, and the socket captions cannot be read
- #1922 The element gauges say their numbers: points banked, the next income as a band, and an income the cap will swallow
- #1924 The element gauges show what an armed attack holds back, and a bill the pool cannot pay
- #1926 The forge previews an element pick: the step a wedge would take, what it costs, and the line it would write
- #1928 A remembered load the pools cannot pay shows what was wished and what is waiting

## Back to Needs design
- none

## Still Ready
- #1909 Bench: a volley's reach at full size on the 800-node level — not reached (run ended: cap)
- #1918 The launch callout names the element points an attack spent — not reached (run ended: cap)

## Orphaned In progress
- none

## Dropped by the owner
- none

## Filed since start (2026-12-23T16:13:47Z)
- none

## Needs the owner
- 2026-12-24 01:20 needs owner #1909 (train a, relief-a-5): full-size volley resolve exceeds 250 ms budget; needs a design

## Incidents
- 17:26 relief relief-a-1 recorded for the top to spawn: top relieves lead-a
- 17:44 note: tick 17:44: lead-a draining + relief-a-1 running, transcripts fresh; master c40d
- 18:24 relief relief-a-2 recorded for the top to spawn: top relieves relief-a-1
- 18:25 note: relief-a-2: blocked on relief-a-1
- 18:30 note: tick 18:30: relief-a-1 draining (d1909, dfix1a in flight), relief-a-2 waiting on
- 18:43 relief-a-1 drained: returned, relieved
- 19:16 note: tick 19:16: relief-a-2 running (dfix1c, d1902c, dfix1d + 2 reviewers), transcrip
- 19:30 relief relief-a-3 recorded for the top to spawn: top relieves relief-a-2
- 19:31 note: relief-a-3: blocked on relief-a-2
- 19:57 relief-a-2 drained: returned, relieved
- 20:02 note: tick 20:02: relief-a-3 running (d1897b, d1904a, dsweepb + 3 reviewers), all star
- 21:51 note: resumed relief-a-3
- 21:51 note: usage (owner, 21:51): limits were reset, a full week's worth left until Friday m
- 22:04 relief relief-a-4 recorded for the top to spawn: top relieves relief-a-3
- 00:22 relief-a-3 drained: returned, relieved
- 00:23 relief relief-a-5 recorded for the top to spawn: top relieves relief-a-4
- 00:23 relief-a-4 drained: returned, relieved
- 00:24 note: top 00:24: the worker restarted after 22:52; both leads' report lines (relief-a-
- 00:50 note: tick 00:50: usage: unavailable · relief-a-5 running (dsweepd just dispatched), m
- 01:20 relief-a-5: needs owner #1909 — full-size volley resolve exceeds 250 ms budget; needs a design
- 01:20 relief-a-5 DONE 76ddddd 4/4
- 10:07 note: top 10:08: session was dormant 01:30→10:06 (5h limit cut lead-b and its drones a
- 10:25 train b: no relief (past the cap) — top relieves lead-b

## Cost (agent-cost, latest 20)
```
agent     model        turns calls  final   peak    Σctx     eff  priced   out  wall  top tools / hints
abaeaee2  sonnet-5-6       3     3    48k    48k     96k     69k     69k    1k  829m  Bash 2, Read 1
a1e7d2ca  opus-5-6        65   120   163k   253k   8.74M   2.85M   7.12M   53k  831m  Bash 78, Agent 16, Read 14, SendMessage 10
a184c607  opus-5-6        22    33   169k   169k   2.76M    898k   2.25M   26k   39m  Bash 27, Agent 2, Read 2, Write 1  #1918 wt:wt-launch-callout-bill
a7d12e3f  fable-5-2       13    22    96k    96k    931k    225k   1.12M   20k    4m  Bash 13, Read 7, Grep 1, SubagentHandback 1  #1918 wt:wt-launch-callout-bill
a4279f61  opus-5-6        23    37   184k   184k   3.16M    663k   1.66M   30k   21m  Bash 33, Agent 2, Read 1, SubagentHandback 1  #1847 wt:wt-tray-fix-and-sweep
a39c6c93  fable-5-2       16    19    96k    96k   1.11M    247k   1.24M   21k    4m  Bash 13, Read 5, SubagentHandback 1  wt:wt-tray-fix-and-sweep
a78f08bf  opus-5-6        11    15   114k   114k    922k    277k    692k   14k    9m  Bash 13, Agent 1, SubagentHandback 1  #1847 wt:wt-rider-arc-and-cast-fog
a0d2eba7  fable-5-2       14    31   109k   109k   1.07M    286k   1.43M   28k    5m  Bash 15, Read 15, SubagentHandback 1  wt:wt-rider-arc-and-cast-fog
a5f70014  fable-5-2       14    27   125k   125k   1.14M    288k   1.44M   25k    4m  Read 12, Bash 8, Grep 6, SubagentHandback 1  wt:wt-tray-fix-and-sweep
a0e1a821  fable-5-2       34    46   231k   231k   5.16M    662k   3.31M   53k    9m  Bash 29, Read 14, Write 2, SubagentHandback 1  #1922
acaed6fd  fable-5-2       37    38   173k   173k   4.70M    509k   2.54M   39k    7m  Bash 35, Write 2, SubagentHandback 1  #1921
ae46bb63  opus-5-6        11    18    94k    94k    758k    210k    525k    9k    8m  Bash 11, Read 3, Agent 2, Write 1  #1932 wt:wt-melee-prompt-captions
aed6db17  fable-5-2        7    14    58k    58k    310k     99k    494k    7k    1m  Read 7, Bash 5, Grep 1, SubagentHandback 1  wt:wt-melee-prompt-captions
ab454a39  fable-5-2       13    34   103k   103k    912k    243k   1.22M   22k    4m  Read 20, Grep 8, Bash 5, SubagentHandback 1  #1918 wt:wt-launch-callout-bill
aa6147f3  fable-5-2        7    17    77k    77k    360k    154k    771k   13k    2m  Bash 8, Read 6, Grep 1, Glob 1  wt:wt-melee-prompt-captions
a64fc819  opus-5-6        20    35   187k   187k   2.56M    762k   1.90M   26k  781m  Bash 24, Read 7, Agent 2, SendMessage 1  #1919
a8ad5570  fable-5-2       15    25   112k   112k   1.23M    270k   1.35M   24k  780m  Bash 12, Read 10, SubagentHandback 2, Grep 1  wt:wt-blade-reach-edges
a988fb61  opus-5-6        16    32   163k   163k   1.85M    714k   1.79M   39k  780m  Bash 19, Read 6, Write 4, Agent 2  #1916
ab81b18a  fable-5-2       17    25    99k    99k   1.31M    262k   1.31M   25k   12m  Bash 20, Read 4, SubagentHandback 1  #1916 wt:wt-blast-repulse
ac68bb1f  opus-5-6        17    29   187k   187k   2.33M    782k   1.95M   32k  779m  Bash 21, Read 5, Agent 2, SubagentHandback 1  #1925
TOTAL                    375   620                41.39M  10.47M  34.18M  507k
  Σctx = Σ over API calls of context at that call (the cost integral); eff = 1·input + 1.25·cache_creation + 0.1·cache_read + 5·output; priced = eff × model tier (haiku 0.5, sonnet 1, opus 2.5, fable 5, sonnet units) — a best estimate, priced per agent alone, cross-agent chatter not modelled.
```

No daemon, timer or session was ever started; nothing to tear down.

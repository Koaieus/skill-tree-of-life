# Whip report 2026-12-24

**Landed 7/8 · 41 commits `df993b9..master` · back to Needs design 0 · orphaned In progress 0 · dropped 0 · still Ready 1**

## Landed
- #1935 A volley has no reach of its own: remove the reach setting, its tray socket, the AI's reach load and `volley_shape_share`
- #1939 The gather's two stack rules, for every attack: only a hit's own landing plants its stacks, and a node that went off in this hit takes no stack back
- #1909 Bench: a full volley's stacks on the 800-node level, no reach left: resolve and replay timed, limits asserted on Charge
- #1941 HitQueue.group walks the whole queue on every call: index it so a drain's group lookups stop costing a pass each
- #1943 Tray, readout and tooltip texts say where element stacks land once only a hit's own landing plants them
- #1942 The node tooltip reads a clean node's primed threshold T: one row in the Effects panel's terrain rows
- #1862 Supersede ADR 0005: the spike pop budget is gone, a vertex pops only on a primed node

## Back to Needs design
- none

## Still Ready
- #1753 Rules-tier hygiene: 6-byte headroom blocks sandbox-host breadcrumb fix; aspect-cell-authoring.md accretion — not built, lead-a found its spec stale; rerun rules-hygiene in a full clone, then close or restate

## Orphaned In progress
- none

## Dropped by the owner
- none

## Filed since start (2026-12-24T14:47:57Z)
- none

## Needs the owner
- none

## Incidents
- 15:14 relief relief-a-1 recorded for the top to spawn: top relieves lead-a
- 15:15 note: relief-a-1: blocked on lead-a (waits for lead-a's drained line)
- 18:04 note: top 18:05: lead-a was cut off by the 5-hour limit (reset 17:10 UTC) while draini
- 18:51 relief relief-a-2 recorded for the top to spawn: top relieves relief-a-1
- 18:52 note: relief-a-2: blocked on relief-a-1 (waits for relief-a-1's drained line)
- 19:30 relief-a-1 drained: returned, relieved
- 21:06 relief-a-2 DONE 9922ca5 7/8

## Cost (agent-cost, latest 20)
```
agent     model        turns calls  final   peak    Σctx     eff  priced   out  wall  top tools / hints
a3aa5646  sonnet-5-6       4     4    39k    39k    127k     65k     65k    1k  182m  Bash 4
abe4ab52  opus-5-6        41    66   224k   224k   5.71M   2.25M   5.63M   38k  474m  Bash 46, Read 8, Agent 7, SubagentHandback 2
adee06b1  opus-5-6        13    25   145k   145k   1.42M    381k    952k   17k  465m  Bash 22, Agent 2, SubagentHandback 1  #1847
a550f723  fable-5-2       22    24    87k    87k   1.37M    213k   1.06M   18k  465m  Bash 22, Agent 1, SubagentHandback 1  wt:wt-fix-arrows
aa9b485c  sonnet-5-6       6    12   116k   116k    541k    219k    219k    6k  464m  Bash 11, SubagentHandback 1  wt:wt-fix-arrows
a52eb36a  opus-5-6        10    16   117k   117k    865k    282k    704k   14k  461m  Bash 13, Agent 2, SubagentHandback 1  #1847 wt:wt-fix-tests
a8c5c39c  fable-5-2       10    14    82k    82k    560k    187k    933k   18k  460m  Bash 13, SubagentHandback 1  wt:wt-fix-tests
aede14c8  opus-5-6        11    21   117k   117k    952k    298k    745k   16k  460m  Bash 18, Agent 2, SubagentHandback 1  #1847 wt:wt-fix-gaps
a6dd9439  fable-5-2       10    16    78k    78k    567k    153k    763k   12k  460m  Bash 10, Grep 4, Read 1, SubagentHandback 1  wt:wt-fix-gaps
a1211e73  fable-5-2       12    30   111k   111k    962k    217k   1.08M   15k  455m  Read 15, Grep 12, Bash 2, SubagentHandback 1  wt:wt-fix-arrows
a950769e  fable-5-2        6     8    69k    69k    300k    158k    792k   13k  454m  Bash 6, Grep 1, SubagentHandback 1  wt:wt-fix-tests
a576bc21  fable-5-2        6     9    53k    53k    264k     91k    456k    7k  453m  Bash 5, Read 2, Grep 1, SubagentHandback 1  wt:wt-fix-gaps
a846ba51  fable-5-2       32    35   214k   214k   4.26M    562k   2.81M   42k  439m  Bash 30, Read 2, Agent 1, Write 1  #1935
ab54a89d  haiku-5-5        3     3    59k    59k    163k    117k     59k    7k  435m  Bash 2, SubagentHandback 1
a50ac521  opus-5-6        22    28   162k   162k   2.53M   1.14M   2.86M   29k  429m  Bash 25, Agent 2, SubagentHandback 1  #1909 wt:wt-1909-volley-stacks-bench
a7dad221  fable-5-2        9    17    96k    96k    625k    225k   1.12M   18k  428m  Bash 9, Read 7, SubagentHandback 1  wt:wt-1909-volley-stacks-bench
aa7616b4  opus-5-6        17    27   148k   148k   1.79M    466k   1.17M   27k  425m  Bash 20, Agent 2, Read 2, SubagentHandback 2  #1942 wt:wt-1942-threshold-row
a6af923e  fable-5-2       11    17    96k    96k    789k    216k   1.08M   19k  419m  Bash 14, Read 1, Grep 1, SubagentHandback 1
a772fbc5  fable-5-2        9    13    78k    78k    510k    175k    875k   13k  411m  Bash 10, Read 2, SubagentHandback 1  wt:wt-1942-threshold-row
ac8d0529  opus-5-6        16    27   139k   139k   1.66M    400k    999k   17k  403m  Bash 19, Read 5, Agent 2, SubagentHandback 1  #1943 wt:wt-1943-stack-texts
TOTAL                    270   412                25.96M   7.82M  24.39M  347k
  Σctx = Σ over API calls of context at that call (the cost integral); eff = 1·input + 1.25·cache_creation + 0.1·cache_read + 5·output; priced = eff × model tier (haiku 0.5, sonnet 1, opus 2.5, fable 5, sonnet units) — a best estimate, priced per agent alone, cross-agent chatter not modelled.
```

No daemon, timer or session was ever started; nothing to tear down.

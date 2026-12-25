# Whip report 2026-12-25

**Landed 14/14 · 72 commits `29e3b4f..master` · back to Needs design 0 · orphaned In progress 0 · dropped 0 · still Ready 0**

## Landed
- #1947 Scout action: the plan, its rules and its kind on the wire
- #1948 Scout action: the seat arms it and the tray fires it
- #1949 Remove the fog-read scout shot: an ordinary volley targets visible hostile nodes only
- #1920 What a loaded arrow shows in flight: the aspect under stacks, and how many stacks ride (owner fork)
- #1929 Fork: where the element wheel opens over a tray, and what it may cover
- #1931 Fork: what the board shows for a target that has taken its volleys this turn
- #1950 Scout arrows bank at most 12
- #1951 The owner of a scouted node sees a mark, and nothing more
- #1952 AI volleys load damage arrows first and scout arrows on top
- #1957 Scroll over an element socket steps it up and down: the ranged tray, the melee tray and the cast's forge
- #1958 A swing remembers its reach, as a volley remembers its stacks
- #1959 An element banks up to 30, and the turn panel reads the bank as a number
- #1961 An element's gain shows on every visible core, in the core tooltip and on the hero card; its bank stays its holder's
- #1960 A pool finds its per-turn gain through its concept: the per-turn name convention goes

## Back to Needs design
- none

## Still Ready
- none

## Orphaned In progress
- none

## Dropped by the owner
- none

## Filed since start (2026-12-25T03:40:33Z)
- none

## Needs the owner
- #1948: little in the tray says that Scout is armed (no tab lit, the pressed Scout button is only a darker square)
- #1948: SCOUT is announced in the ranged colour and style; there is no Scout style
- #1949: a volley whose target goes dark after it was aimed stays valid and counts as a volley; the spec did not say
- #1947: a Scout arrow never sets off a primed node; the spec did not say
- #1952: scouts still count as stock for the AI's reload when the quiver also holds other arrows
- #1931: the spent marker and its volley bars are faint, close to unreadable at half zoom
- #1961: a core's rings sweep across its gain pips, the pips are specks at half zoom, and a line of 10 or more reaches a neighbour
- #1951: the look of the scouted mark (four pink brackets), and whether other camps should keep seeing the "Scouted" tooltip row
- #1920: Ice's part grows 0.044 a point, not the suggested 0.067
- #1959: a lone number leaves most of the element row empty
- open and minor: the ranged tray may re-trim a flown volley on its release frame; a scouts-only AI pays 1 action point a turn on a reload that mints nothing else; the Launch label lies under its Space chip; the hero card widens at about 21 gains

## Incidents
- 04:22 relief relief-a-1 recorded for the top to spawn: top relieves lead-a
- 04:50 relief relief-a-2 recorded for the top to spawn: top relieves relief-a-1
- 04:59 relief-a-1 drained: returned, relieved
- 05:46 relief-a-2 DONE b6e787e 14/14

## Cost (agent-cost, latest 20)
```
agent     model        turns calls  final   peak    Σctx     eff  priced   out  wall  top tools / hints
a8f824a5  sonnet-5-6       3     3    36k    36k     85k     43k     43k    1k    0m  Bash 3
a6731c4f  sonnet-5-6       4     4    34k    34k    117k     57k     57k    1k    0m  Bash 3, SubagentHandback 1
ab10afa2  opus-5-6        39    60   230k   230k   5.76M   1.55M   3.88M   38k   56m  Bash 45, Agent 11, Read 2, Write 1
a8a7b926  opus-5-6        21    35   178k   178k   2.47M    575k   1.44M   27k   15m  Bash 27, Read 5, Agent 2, SubagentHandback 1  wt:wt-fix-scout-text-1c
ae1e2a8e  fable-5-2        7     7    57k    57k    313k     79k    393k    4k    1m  Bash 6, SubagentHandback 1  wt:wt-fix-scout-text-1c
a8ce461c  fable-5-2       22    22   100k   100k   1.53M    246k   1.23M   20k    7m  Bash 19, SubagentHandback 2, SendMessage 1  wt:wt-fix-arrival-fog-1a
a66f1744  opus-5-6        17    28   195k   195k   2.27M    567k   1.42M   25k   10m  Bash 24, SubagentHandback 2, Agent 1, SendMessage 1  wt:wt-fix-arrival-fog-1a
a82a7e07  opus-5-6        14    29   176k   176k   1.69M    456k   1.14M   19k    9m  Bash 26, Agent 2, SubagentHandback 1  wt:wt-fix-melee-socket-1b
ac4e6829  fable-5-2        5     6    58k    58k    228k     85k    425k    5k    1m  Bash 5, SubagentHandback 1
ab137836  fable-5-2        6    15    78k    78k    357k    125k    625k    7k    1m  Read 7, Grep 7, SubagentHandback 1  wt:wt-fix-melee-socket-1b
af9d0e50  fable-5-2        7     7    49k    49k    277k     74k    371k    5k    1m  Bash 6, SubagentHandback 1  wt:wt-fix-scout-text-1c
a9a5b9db  fable-5-2       29    34   185k   185k   3.35M    473k   2.36M   36k   10m  Bash 23, Read 5, Agent 3, Write 2  #1947
ad317edc  sonnet-5-6      11    27   164k   164k   1.32M    367k    367k   16k    7m  Bash 26, SubagentHandback 1
ab8873ab  sonnet-5-6      10    27   161k   161k   1.22M    328k    328k   11k    7m  Bash 26, SubagentHandback 1
a88d95c6  sonnet-5-6      16    37   255k   255k   2.99M    674k    674k   17k    3m  Bash 33, Read 3, SubagentHandback 1
a1051246  opus-5-6        20    29   141k   141k   2.10M    482k   1.20M   25k   10m  Bash 22, Read 4, Agent 1, SendMessage 1  #1961 wt:wt-gain-rows-card-1961b
ab88da3a  fable-5-2       10    13    87k    87k    677k    220k   1.10M    9k    7m  Bash 5, Read 5, SubagentHandback 2, SendMessage 1  wt:wt-gain-rows-card-1961b
a5ba84bd  opus-5-6        19    28   168k   168k   2.38M    550k   1.38M   27k   10m  Bash 25, Agent 1, SendMessage 1, SubagentHandback 1  #1949 wt:wt-drop-fog-scout-1949
a55bd76e  fable-5-2       11    12    75k    75k    621k    146k    728k   11k    7m  Bash 7, SubagentHandback 2, Read 1, Agent 1  #1949 wt:wt-drop-fog-scout-1949
a26d8dc1  sonnet-5-6       7    17   161k   161k    845k    318k    318k   10k    1m  Bash 11, Read 3, Grep 2, SubagentHandback 1  wt:wt-drop-fog-scout-1949
TOTAL                    278   440                30.60M   7.42M  19.48M  315k
  Σctx = Σ over API calls of context at that call (the cost integral); eff = 1·input + 1.25·cache_creation + 0.1·cache_read + 5·output; priced = eff × model tier (haiku 0.5, sonnet 1, opus 2.5, fable 5, sonnet units) — a best estimate, priced per agent alone, cross-agent chatter not modelled.
```

No daemon, timer or session was ever started; nothing to tear down.

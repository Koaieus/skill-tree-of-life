# Element pools design pass (swarmify, cloud session of 2026-12-24 and 25): what is left

This file points. Every decision it mentions is held by the ADR, design doc
or issue named beside it, and nothing here is a decision of its own. It may
be stale or wrong: check each line against the issues and the code first.

## State

- Written against master `98295ff3c`, the merge of PR 1946. That train
  built #1935, #1939, #1909 and #1941, and all four are closed. The branch
  `claude/swarmify-element-pools` carries docs only and is PR 1956.
- **The pass's queue is settled.** The owner answered every fork on
  #1909, #1915, #1920, #1927, #1929, #1930 and #1931. His words are in a
  dated comment on each issue, and nothing on their design is open.
- What is authoritative: ADR 0105 (on master) for a volley's reach and
  for stacks; ADR 0107 for the scout shot; ADR 0108 for the element pool
  corrections (a banked element as one concept with two facets, the
  bank's cap of 30 as the only bound on one attack's load, a swing that
  remembers its reach); `docs/design/elements/pool.md` and
  `docs/design/info_gating.md` (§ The scout shot, and § Refined
  2026-12-24 for who reads a pool); then the issues. ADR 0107, ADR 0108
  and those sections are on the branch until PR 1956 merges. Before
  merging, check that master has taken neither number; if it has,
  renumber the file, its index row, the links in the design docs and the
  mentions in the issues below.
- Units filed, each with its acceptance spec:
  - from #1915, a hub now: #1947, then #1948, then #1949 (one chain);
    #1950, #1951 and #1952 beside it. #1953 is a design issue, how the AI
    uses the Scout action.
  - from #1927, a hub now: #1957, then #1958.
  - from #1930, a hub now: #1961 and #1959 side by side, then #1960
    after #1959.
  - with the spec as a comment on the issue itself: #1920, #1931, and
    #1929 after #1957.
- An independent review ran on 2026-12-25 over those specs, ADR 0108 and
  the design docs. Its fixes are in the issue texts and on the branch.
- A correction the owner was given on 2026-12-25: a bank of 30 is not
  "three throws of a top rung". The cap is the only bound on one load, so
  one attack carries up to 30 points. He picked no top on a load (ADR 0108
  decision 5; his words are on #1930 and in pool.md).

## Board work order

This session can neither read nor write the board, so every lane below is
owed. Relations it could read over REST on 2026-12-25 are marked "seen".

- Do first: merge PR 1956. The specs cite design text and ADRs that
  exist only on that branch.
- Ready, P1: #1947, #1948, #1949. Seen: parent #1915 on all three, #1948
  blocked by #1947, #1949 blocked by #1948. #1948 and #1949 ride the same
  train.
- Ready, P2: #1950, #1951, #1952. Seen: parent #1915.
- Needs design, P2: #1953, no parent.
- Ready, P2: #1957, and #1958 blocked by #1957. Seen: parent #1927 on
  both, and the blocked-by.
- Ready, P2: #1920, no parent.
- Ready, P2: #1931, no parent.
- Ready, P2: #1929, blocked by #1957. The blocked-by was not set when
  read.
- Ready, P2: #1961 and #1959, parent #1930. The parent was not set when
  read.
- Ready, P3: #1960, parent #1930, blocked by #1959. Neither was set when
  read.
- #1915, #1927 and #1930 are hubs: out of `Needs design`, status derived
  (`mise gh-project -- hygiene --fix`). #1915 still wears the `design`
  label.
- Needs design, P1: #1940. Seen: parent #1847.
- Done: #1909, #1935, #1939, #1941, closed by PR 1946.
- No milestone on any of them.
- After PR 1956 merges: `issue-drift` will flag `pool.md` and
  `info_gating.md` on #1958, #1959, #1960 and #1961, and on any spec that
  cites text that lived only on the branch. Re-stamp them.

## Open forks

In the order to take them.

1. **#1940, the resolve kernel.** Ten forks, none put to the owner beyond
   his agreement to the shape, quoted there. Coupling: #1941, which has
   landed, is #1940's fork 5(a) taken early; if that fork goes the other
   way, #1941's index is replaced with the rest of the queue.
2. **Four forks about a drawn reach, filed by another session on
   2026-12-24:** #1934, #1936, #1937, #1938. Check each against ADR 0105
   before it goes to the owner. #1935 removed the volley half of #1934 and
   #1936 (a pointer comment is on each). #1937 and #1938 were not read by
   this pass.
3. **#1953, how the AI uses the Scout action** (ADR 0107 decision 7).
4. **Floats with no issue.** pool.md § Open, "What a point yields on a
   volley and on a swing": the stacks a point plants, and whether an
   element's price follows the arrow count. Parked on #1940: a resolve
   off the main thread or sliced over frames, and a C++ extension. Parked
   by the owner on the scout shot: the relay and the flare
   (`info_gating.md` § Parked: the relay and the flare).

## Ready to dispatch

Once the lanes above are set and PR 1956 is merged:

- The scout chain #1947, #1948, #1949 in that order; #1950, #1951 and
  #1952 at any time.
- #1957 before #1958 and before #1929.
- #1959 before #1960.
- #1920, #1931 and #1961 at any time.
- Units that share files without an order between them say so in their
  specs: #1957 with #1948 (the tray's element sockets), #1931 with #1947
  (the Scout plan answers no marks).

## Live numbers

The bench rows, and what each timing covers, are in #1909's comment of
2026-12-24; the profile is in #1940. No Charge case had been measured
when the bench was specified; #1909 has landed since, so read its output
before quoting a number.

## Resume

The work runs under the `swarmify` skill, in the same cloud limits if the
session is a cloud one: issues through `gh api` REST only, no board, docs
and issue writes only, the same branch. Before acting, read the open
issues named here with their comments, and the code they cite, since
this file may be stale.

How the owner works in these sessions: he is on his phone and sees only
the question dialog. Each question stands alone, is short, can be
answered in one line, and carries its numbers inside it. He answers with
design thinking as often as with a pick, and he wants pushback (*"even
my model is up for debate 100%"*). Two words to hold to: a **hit** is one
arrow with its whole cascade, and a **landing** is one row, one node that
one hit lands on.

Stray cross-reference mentions from this pass sit on #1936 and #1937.
They are harmless and cannot be removed.

## Delete condition

Delete this file once PR 1956 is merged, the board work order above is
done and checked, and the re-stamp after the merge is done. The open
forks each have an issue of their own, bar the floats, which pool.md and
info_gating.md hold.

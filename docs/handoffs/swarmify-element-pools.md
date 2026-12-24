# Element pools design pass (swarmify, cloud session of 2026-12-24): what is left

This file points. Every decision it mentions is held by the ADR, design doc
or issue named beside it, and nothing here is a decision of its own. It may
be stale or wrong: check each line against the issues and the code first.

## State

- Written against master `22cb029f1`, the merge of PR 1944. **PR 1944 is
  merged**: ADR 0105 and the element design docs are on master. The
  branch `claude/swarmify-element-pools` was restarted from that commit
  and carries docs only, no pull request.
- What is authoritative: ADR 0105 (`docs/adr/0105-…md`) for the owner's
  calls of 2026-12-24 on a volley's reach and on stacks; ADR 0107
  (`docs/adr/0107-…md`) for his calls of the same day on the scout shot;
  `docs/design/elements/` (go-offs.md § The reach rule, pool.md,
  hit-resolution.md, casting.md) and `docs/design/info_gating.md` § The
  scout shot; then the issues. ADR 0107 and the scout section are on the
  branch only. When to merge it is the owner's call. Before merging,
  check that master has not taken ADR number 0107 (the scout ADR was
  renumbered from 0106, which master took with PR 1946);
  if it has, renumber the file, its index row, the link in
  `info_gating.md` and the mentions in the issues filed from #1915.
- Issues the pass filed or rewrote, all under hub #1847: #1935 (a volley
  loses its reach), #1939 (the gather's two stack rules, on every attack),
  #1909 (the bench: retitled, its spec is the comment of 2026-12-24),
  #1940 (design: the numeric resolve kernel), #1941 (`HitQueue.group`
  indexed), and a rows comment on #960.
- #1935 was re-cut against `df993b928`. It now undoes #1917 whole and the
  ranged halves of #1921, #1916 and #1925, which PR 1933 landed hours
  before. Its Decisions say so in plain words.
- An advisor review ran over the pass as a read-only subagent. Its fixes
  are already in #1935, #1939, #1940, the #1909 comment and ADR 0105
  decision 4.
- **Nothing on #1909's design is open.** The last question, what a shape
  or a reach lays on ground that is not primed, was answered by the owner
  on 2026-12-24: contact only stands (ADR 0105 decision 5, #1939's
  Decisions). His reasoning for limiting terrain and not aspect stacks is
  a decision driver in the same ADR.
- **Nothing on #1915's design is open.** The owner settled every fork of
  the scout shot on 2026-12-24: ADR 0107, and `docs/design/info_gating.md`
  § The scout shot. Comments on #1915 that cite § Open: the scout shot
  mean that section under its new heading. Its units are being filed by
  the session that ran the pass. When this file was written none was on
  GitHub yet, and the last comment on #1915 (14:42 UTC) still called
  reach and price open, so read the issue's latest comments for the list.
  One thing for whoever cuts the units: a Scouted stack on a node nobody
  owns already fades on the world turn (ADR 0055; ADR 0107 decision 6,
  from reading the code, not from a run), so that rule needs no unit.
- **#1920's two forks are answered.** The owner picked the issue's
  option 2 on both, 2026-12-24:
  https://github.com/Koaieus/skill-tree-of-life/issues/1920#issuecomment-8040703673.
  That comment names the acceptance spec as the next step; check the
  issue for it.
- **A train is running the pass's units.** Draft PR 1946 carries #1935,
  #1939, #1909 and #1941, with #1943, #1942 and two older docs units; its
  description says what has landed (#1941 when this file was written).
- This session can neither read nor write the board. The Ready moves it
  once listed for #1935, #1939, #1909 and #1941 are overtaken by that
  train. Still to check, for a session that has the board:
  - #1940 in Needs design, P1
  - #1915 leaves Needs design once its units are filed: a hub or closed,
    by `docs/domain/issue-workflow.md`
  - parent #1847 for #1935, #1939, #1909, #1940 and #1941
  - native blocked-by: #1939 by #1935; #1909 by #1935 and by #1939.
    On 2026-12-24 #1909 carried only the closed #1907, and #1935 and #1939
    carried none (read with
    `gh api repos/Koaieus/skill-tree-of-life/issues/<n>/dependencies/blocked_by`,
    which answers from the cloud; a write there was not tried).

## Open forks

In the order to take them.

1. **Four forks from a visual audit of the HUD, the tray and the world
   surfaces**, each written as a menu, none touched: #1927, #1929 (it has
   a comment from the other session), #1930, #1931. The fifth, #1920, is
   answered (see State).
2. **#1940, the resolve kernel.** Ten forks, none put to the owner beyond
   his agreement to the shape, quoted there. Coupling: #1941 is #1940's
   fork 5(a) taken early; if that fork goes the other way, #1941's index
   is replaced with the rest of the queue.
3. **Four forks about a drawn reach, filed by another session the same
   day:** #1934, #1936, #1937, #1938. Check each against ADR 0105 before
   it goes to the owner. #1935 removes the volley half of #1934 and #1936
   (a pointer comment is on each). #1934 fork 1 decides whether
   `ReachMark` survives, which #1935 deletes as a tentative pass pick.
   #1937 and #1938 were not read by this pass.
4. **Floats with no issue.** pool.md § Open, "What a point yields on a
   volley and on a swing": the stacks a point plants, and whether an
   element's price follows the arrow count. Parked on #1940: a resolve
   off the main thread or sliced over frames, and a C++ extension. Parked
   by the owner on the scout shot: the relay and the flare
   (`info_gating.md` § Parked: the relay and the flare). How the AI uses
   the Scout action is a design issue of its own (ADR 0107 decision 7);
   check whether it was filed with the scout units.

## Ready to dispatch

Nothing of this pass waits for a dispatch: the train on draft PR 1946
runs its units (see State). The order they were meant to hold:

- #1935 first. It renames the test file that #1939 edits
  (`test/unit/attack/test_volley_stacks.gd`).
- #1939 after #1935.
- #1909 after both. It asserts on Charge cases.
- #1941 at any time. It touches none of the files of the other three.

The scout units are not filed yet. Their order and what blocks what are
in the issues once they are.

## Live numbers

The rows, and what each timing covers, are in #1909's comment of
2026-12-24; the profile is in #1940; the measuring patch is in a folded
block in a comment on #1939 (it filtered first-ring transfers only).

- The bench's limits are pass picks, tentative: 250 ms a case on the
  likely cases, and at most 2.5 times the cost for twice the arrows
  (100 to 200). The owner's call is only that Charge cases carry the
  asserts and Fire rows are printed.
- One volley of 100 arrows with 5 stack points under the new rules, on a
  Xeon at 2.30 GHz with temporary instrumentation: resolve 461.9 ms (the
  bench, median of 3) and 533.5 ms (the profile run); replay about 612 ms
  (344 to 743 across runs, and what that figure included was not written
  down); `HitQueue.group` is 7% of the resolve and about 60% of the
  replay.
- **No Charge case has been measured.** Every number above is a Fire
  case.

## Resume

The work runs under the `swarmify` skill, in the same cloud limits if the
session is a cloud one: issues through `gh api` REST only, no board, docs
and issue writes only, the same branch. Before acting, read the open
issues named here with their comments, and the code they cite, since
this file may be stale. Read first the comments another session left on
2026-12-24 on #1929 and #1909.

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

Delete this file once the units of #1915 are filed, the four audit forks
(#1927, #1929, #1930, #1931) have each been put to the owner, and the
lanes and relations under State are checked.

# Element pools design pass (swarmify, cloud session of 2026-12-24): what is left

This file points. Every decision it mentions is held by the ADR, design doc
or issue named beside it, and nothing here is a decision of its own. It may
be stale or wrong: check each line against the issues and the code first.

## State

- Written against `659539cbd` on branch `claude/swarmify-element-pools`
  (pushed, docs only, no pull request). The branch sits on master
  `df993b928`, which is the merge of PR 1933 (the visual pass). **PR 1933
  is merged**; an earlier note that called it open is out of date.
- What is authoritative: ADR 0105 (`docs/adr/0105-…md`) for the owner's
  calls of 2026-12-24; `docs/design/elements/` (go-offs.md § The reach
  rule, pool.md, hit-resolution.md, casting.md); then the issues. The ADR
  and the docs are on the branch only. When to merge it is the owner's
  call. Before merging, check that master has not taken ADR number 0105
  (free at `df993b928`); if it has, renumber the file, its index row and
  the mentions in #1909, #1934, #1935, #1936, #1939 and #1940.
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
- The session had no board. No lane, priority or parent was set. For a
  session that has one:
  - move #1935 to Ready, P1
  - move #1939 to Ready, P1
  - move #1909 to Ready
  - move #1940 to Needs design, P1
  - move #1941 to Ready, P2
  - #1915 stays in Needs design
  - parent #1847 for #1935, #1939, #1909, #1940 and #1941
  - native blocked-by to set: #1939 by #1935; #1909 by #1935 and by #1939.
    On 2026-12-24 #1909 carried only the closed #1907, and #1935 and #1939
    carried none (read with
    `gh api repos/Koaieus/skill-tree-of-life/issues/<n>/dependencies/blocked_by`,
    which answers from the cloud; a write there was not tried).

## Open forks

In the order to take them.

1. **#1915, scout shots.** The shape is settled (owner, 2026-12-24): the
   lantern picture is the baseline, a scout shot is its own action the
   player chooses, and Scout stacks are pure vision. His words are in
   `docs/design/info_gating.md` § Open: the scout shot, and in the second
   comment of 2026-12-24 on #1915. Four questions were put to him and not
   answered, so ask them again, each standing alone: reach (sensed and
   inside a leaf's range times a scout factor, or sensed is enough; he is
   on the fence), whether it costs an action point, whether a scout arrow
   spends a leaf's shot, and whether it may be aimed at a visible node.
   Then the defaults to confirm: fading on a node nobody owns, the AI
   (fork 7), what the scouted side sees (fork 6). Then the spec, with
   #1906 folded in or as the first child. Read the review-input comment
   of 2026-12-24 on #1915 first.
2. **Five forks from a visual audit of the HUD, the tray and the world
   surfaces**, each written as a menu, none touched: #1920, #1927, #1929
   (it has a new comment from the other session), #1930, #1931.
3. **#1940, the resolve kernel.** Ten forks, none put to the owner beyond
   his agreement to the shape, quoted there. Coupling: #1941 is #1940's
   fork 5(a) taken early; if that fork goes the other way, #1941's index
   is replaced with the rest of the queue.
4. **Four forks about a drawn reach, filed by another session the same
   day:** #1934, #1936, #1937, #1938. Check each against ADR 0105 before
   it goes to the owner. #1935 removes the volley half of #1934 and #1936
   (a pointer comment is on each). #1934 fork 1 decides whether
   `ReachMark` survives, which #1935 deletes as a tentative pass pick.
   #1937 and #1938 were not read by this pass.
5. **Floats with no issue.** pool.md § Open, "What a point yields on a
   volley and on a swing": the stacks a point plants, and whether an
   element's price follows the arrow count. Parked on #1940: a resolve
   off the main thread or sliced over frames, and a C++ extension.

## Ready to dispatch

Nothing is in the Ready lane until the moves under State are made.
Meant for it, in this order:

- #1935 first. It renames the test file that #1939 edits
  (`test/unit/attack/test_volley_stacks.gd`).
- #1939 after #1935.
- #1909 after both. It asserts on Charge cases.
- #1941 at any time. It touches none of the files of the other three.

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
2026-12-24 on #1915, #1929 and #1909.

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

Delete this file once #1915's design beat has converged and its forks
are specced or filed, the five audit forks (#1920, #1927, #1929, #1930,
#1931) have each been put to the owner, and the lane moves and relations
under State are made.

# HUD widgets — per-unit contracts

Contracts for the self-contained `ui/` units that `HudRoot` composes. The shell
is `ui/hud/hud_root.gd`; the tooltip fan is `docs/domain/tooltip-fan.md`.

## GainedModifierToast (`ui/gained_modifier_toast/`)

"You just got these." When the player allocates a node, shows the node's actual
`ModSlabRow` slabs beside the Hero avatar — staggered in, held long enough to
read, then slid INTO the avatar while fading (absorption). Allocation-only by
design (loot and level-up gains are out of scope); batch-per-allocation, not
per-modifier.

**Its own layer, deliberately NOT routed through `FloaterDirector` /
`FloaterToaster`**: different dwell (much longer, meant to be READ), anchor (the
avatar, not the event position) and exit (directional absorb, not
drift-and-fade). Sharing the floater queue would force its timing model onto a
surface that exists to be slower.

**Standalone**: instantiate, set `float_anchor`, call `show_gains`. No HUD or
`AllocationSystem` wiring is baked in.

**Reuse contract.** Rows are bare `ModSlabRow` instances — this layer BINDS them
(`bind(m)`) and DRIVES their reveal (`set_progress(t)`) itself, per the "content
rows take set_progress, driven by their panel" rule (`docs/domain/tooltip-fan.md`).

**Mount** (a composer does this; the scene does not wire itself):

- Add an instance under `HudRoot` (wherever the Hero avatar lives) as a sibling
  of `HeroSigilCard`, so it draws on top.
- Set `float_anchor = hud_root.hero_sigil_card.float_anchor` — the same DI pattern
  as `scenes/game_root.gd`'s `floater_director.player_anchor`.
- Connect `AllocationSystem.allocated(node, entity, forced)` and call
  `toast.show_gains(node.modifiers)`, gated on `entity ==` the player entity (NPC
  allocations must not fire it) and `not forced` (the existing convention for
  cosmetic gain reactions: a forced spawn/procgen allocation is not a player
  choice and has nothing to "just get").

**Concurrent batches, never replace.** A rapid second allocation must NOT cut off
the stack still being read. Each `show_gains` spawns an independent batch — its
own reveal, dwell and absorb timeline — appended BELOW the rows on screen. Batches
absorb independently, in whatever order their dwell finishes; `_reflow` slides the
remaining rows up to a contiguous stack. Nothing assumes batches finish in spawn
order.

## MagicBody (`ui/hud/command_tray/bodies/magic_body.gd`)

Magic tab content: the crucible. The vessel (`%SpellButton`, the equipped spell
full-bleed at `vessel_px`, an `ArcaneCircle` turning behind it) on the left, its
`InfusionSockets` fanned on an arc hugging its bottom edge, a circuit trace from
each filled socket down then right into its own line of the always-on
`CrucibleReadout` in the middle, and Launch bottom-right. Traces are
`CrucibleTraces.route` over the laid-out rects: socket 0 sits rightmost
(`InfusionSockets.right_to_left`) and the readout lists its line topmost, so they
nest without crossing.

The readout owns its hover, wheel-preview and Shift state; the body only forwards
socket hovers and wheel-wedge hovers to it. It scrolls inside `%ReadoutScroll`, so
its Shift expansion never grows the tray.

**The shape and ride sockets** flank the aspect arc in `InfusionSockets`:
`%ShapeSocket` sits on the left and `%RideSocket` on the right, so the arc keeps
its centre under the vessel. The shape socket draws a diamond, the wand's
crystal (`InfusionSocket.crystal`). Their indices are
`InfusionChoices.SHAPE_SOCKET` (−2) and `RIDE_SOCKET` (−3). They are not in
`socket_count()` and take no aspect slot, so they work at 0 `infusion_slots`
and with every aspect socket full. Each one shows its own field,
`Infusion.shape_of` or `ride_of`. A forged element reads `points/held`, over what its pool holds. The
spell's authored default reads `innate`.

A click opens the same `AspectWheel` through `InfusionPickMode` (`MagicMode.toggle_socket`
passes the negative index through). The wheel's wedges come from
`InfusionChoices.field_entries`:
- **The offer:** every roster element. Each wedge offers what the element's
  pool holds (`ElementPool.held`) minus what the *other* socket spends on it (`Infusion.spent_on`).
- **The mark:** adds (+) or replaces (⇄), judged against the field's authored
  default (`InfusionChoices.default_of`). There is no mark against an empty
  default.
- **Refusal:** in the ride socket only, an element the spell trades at rate 0
  is greyed with "refused by <spell>". The shape socket's refusal is #1813's.
- **The next level:** a Lightning wedge or readout line names the next level
  only when the pool could bank it at its current cap (`ElementPool.cap`), so the last
  reachable level promises nothing further.
- **The clear wedge:** a cross and no number (`AspectWheelEntry.GLYPH_CLEAR`),
  there only while points are forged into the field.

The chosen wedge's text sits in the wheel's hub, over the socket it opened on.
`AspectWheel.hub_paragraph` wraps it by whole words between the side badges and
draws it on a dark plate. The whole wheel lies on an opaque disc
(`AspectWheel.backing_color`), so nothing under it shows through, and the socket
under its open wheel draws its ring and glyph and no line
(`InfusionSocket.drawn_line`). The open wheel follows its socket when the tray lays
out again (`InfusionSocket.moved`). A host that cannot take a click sets
`InfusionSocket.held_reason`, which replaces every tooltip with the reason.

A pick (`InfusionChoices.pick_element`) forges one point of an element that is
not in the socket; a pick of the one that is changes nothing. Each pick closes
the chooser (`InfusionPickMode.pick`). A scroll on the socket steps what is in
it (`InfusionSocket.stepped`, `InfusionChoices.step_element`): up to the offer,
one more point, or for a Lightning shape the next level's points (1, 3, 6, 10);
down the same way, and the last step down empties it. An empty socket, and one
showing only its innate default or a waiting wish, takes no step. An element
socket accepts every scroll over it, so the board never zooms from there. A
right-click clears the field. Hovering an element socket focuses its
ride or shape line in the readout (`CrucibleReadout.focus_of`). The element
wedges in the aspect chooser stay, shown but never pickable.

**The readout reads three kinds of line** (`ReadoutLines.Kind`). It lists the
aspects first, socketed in socket order and then innate-only, then the shape
line, then the ride line. The **ride line** is the cast's ride element, forged or
else innate. A forged ride that replaces the spell's authored one leaves no line
for the cleared one. The line names the terrain it plants, not the element:
`+ plants {heat:N} stacks on each node the cast lands on (k innate + m forged)`
(`RIDE_LINE`). Its status comes from `Infusion.status_of` (the row's `plants`,
else the element's terrain), and its exchange is the forged points'
`InfusionExchange` line. The **shape line** shows the element, its points and the
reach they buy (`ReadoutLines.shape_reach`). A Fire or Lightning shape adds nodes
around a landing, and those take no element stacks, so its line ends with
`COVERED_CLAUSE`: `+ shapes the cast with {fire} (N points): a disc reaching R
node radii out. Carries damage and aspect stacks, not the ride's`. An Ice shape
reads its cut walk, or why the spell refuses it, and has no such clause. A shape
line has no status and no exchange.
`CrucibleReadoutLine` shows its aspect badge for aspect lines only. A ride or
shape line shows no badge, because the ride-line badge (Heat or Fire) is an open
owner call.

**The tally** is `%Tally` in Controls, above Reset: `used / cap`, from
`MagicBody.tally_text(used, cap)`. Used is `Infusion.total_points()`, the
aspects' points alone (the shape and the ride sit outside the cap, ADR 0094 §6).
Cap is `MagicAttackPlan.capacity()`, the cap in force: the best eligible
caster's before a pick, the best caster reaching the target once one is
picked, the locked caster's on an aimed spell — so it shows the real cap once a
target is picked (ADR 0089). An uncapped spell (`UNCAPPED`) shows the used
count alone. The body refuses nothing at the cap; the sockets do
(`InfusionChoices`' "At <spell>'s infusion capacity (N points)" names the same
`capacity()`).

**The way back and the notice** sit in Controls between the tally and Reset.
`%BaseCapReset` ("⤓ Base cap") shows while the total is above
`plan.base_capacity()` (`MagicBody.shows_base_cap_reset`) and calls
`reset_to_base_capacity()`: one-shot, the next socket write fills against the
cap in force again. It is not `%ResetButton`, which clears the plan's
selection. `%TrimNotice` shows `MagicBody.trim_notice_text(before, after)` on
the plan's `loadout_trimmed` (a pick too low for the loadout, an aim's lock)
and hides once the plan's target, source or total moves off what it read then,
or the plan is swapped. The body follows the armed plan's signal itself:
`ArmedStack` relays `state_changed`, not `loadout_trimmed`.
`%PoolNotice` stands under it for the other trim, the element pools': "Lightning
shape 3 of 6, Fire ride 0 of 3: waiting on the pools". It is
`ReadoutLines.pool_notice_text` over the element sockets' trims
(`InfusionSockets.trims`, judged by `InfusionSocket.trim_of` against the wish the
seat last forged), re-read on every repaint of the sockets, so it latches nothing
and goes once no pool is short. The ranged tray shows the same line.

**The pip and the muted look** are on the board, not the body:
`HighlightProvider.get_node_pip` / `is_node_pip_red` / `is_node_muted` (no pip,
not muted by default), pushed by `NodeHighlightOverlay._sync_indicators` onto
`Indicator.pip` / `pip_red` / `muted`. `TargetReticle` (and `TargetGhost`, an
in-range target) draws "+N" in `%Pip` (`IndicatorPipLabel`), red and suffixed
"!" over the node's cap (the suffix survives a role tint that swallows the red),
and `TargetReticle` greys a muted pick; its sizes, colours and suffix are
exports. The role's tint multiplies the pip's colour. `MagicAttackPlan`
answers the pip; its `is_node_muted` override is not on master yet, so the
muted look is wired but never fires in game.

**The marks** take the same road: `HighlightProvider.get_node_marks` (lit in `x`,
total in `y`, ZERO = none) onto `Indicator.marks`, which `TargetReticle` draws as
small upright bars at the lower right, one per mark, the unlit ones dim. Past
`marks_limit` they become one long bar filled by the share lit
(`TargetReticle.marks_layout`). Only `RangedAttackPlan` answers them: the volleys a
seen hostile node has taken of `volleys_per_target`. `ScoutShotPlan` answers none.

**The picker floats.** Pressing the vessel toggles `SpellPickMode` on the seat's
`ArmedStack` (`MagicMode.toggle_picker`). The spell bar lives in `%PickerPanel`, a
`top_level` panel whose bottom edge sits `picker_gap_px` above the body's top edge
and which grows upward over the graph. It is outside the body's layout, so it adds
nothing to the body's combined minimum size, shown or hidden. The STACK decides
visibility — shown iff a `SpellPickMode` is on the branch — so the body keeps no
open/closed state and every close (a pick, a hotkey, a graph click, right-click, a
launch) hides it for free.

**The spell bar is bounded, not merely wide.** A `Control` is clamped UP to its
combined minimum size, so a row of N fixed 96px buttons would set this body's min
width, and the spellbook grows through loot without bound. Two load-bearing
halves: `SpellPickerBar` is an `HFlowContainer` (min width = ONE button, overflow
wraps), and rows past `MAX_VISIBLE_ROWS` live inside `%SpellScroll`. A 20-spell
book costs the same width and height as a 3-spell one that already wrapped.

`%SpellScroll` uses `ScrollContainer.SCROLL_MODE_RESERVE`, NOT `AUTO`. Under
`AUTO` the scrollbar takes its 8px only once it appears, narrowing the bar at the
moment content overflows; a narrower flow container can wrap to one MORE row, so
the row count is not a pure function of spell count. `RESERVE` keeps the gutter
whether or not the bar shows: a single-pass fixed point for 8px of permanent
width. Verified on 4.7.1: inner width 292/292 under `RESERVE` where `AUTO` gives
300/292.

## RangedBody (`ui/hud/command_tray/bodies/ranged_body.gd`)

**The stacks socket** stands right of the cards (`RosterRow/Stacks`) under its
caption: `%StacksSocket`, the volley's one element socket. A volley has no reach
of its own, so the tray holds no socket for one and `InfusionChoices.field_of`
answers null for a volley's shape socket. The socket is the cast's
`infusion_socket.tscn` and its wheel (`%ElementWheel`), authored in
`ranged_body.tscn` and driven by one `InfusionSockets.Chooser`; the body builds
none in code. It owns no plan state: it shows
`InfusionChoices.field_of(plan, index)`, or the remembered setting waiting behind
it when empty, and a pick writes through the plan's verbs (`set_stacks`,
`clear_stacks`).

- **The memory.** `VolleyPreference.fields` is what the player picked: the stacks, its ride
  entry alone (`_remembered` reads no other). Only a taken
  pick, a taken scroll step or a right-click clear (`_edit_elements`), or a
  right-click on a waiting setting (`_on_socket_cleared`), writes it
  (`ArmedStack.write_wish`). A refused pick or step writes nothing.
- **The carry.** Every `_refresh` writes `ArmedStack.clamp_fields(attacker, wish)`
  to the armed plan, with or without a target (`_carry_elements`), by the law the
  ammo follows: the body reads the preference and the clamp lives in the plan. The
  stacks fall point by point to what the pool holds, whatever the element, and
  come back whole once the pool can pay them.
- **The waiting setting.** A remembered setting the pool pays nothing of leaves its
  socket empty and shows behind it (`InfusionSocket.show_field` with the wish): the
  icon dimmed, `0 of 3 · 0 banked` under it, and what the pool is short of in the
  tooltip. One paid in part reads `3 of 6 · 4 banked`, as the cast's do; the socket's
  column is as wide as that line. A right-click on a waiting setting
  drops it from the memory, so no later refresh loads it.
- **The pools.** Both this body and `MeleeBody` repaint on any move of the
  player's three element pools (`InfusionChoices.watch_pools`), an open wheel
  included, so a snapshot's restore needs no other signal to reach the tray.
- **The held refresh.** A pick or a scroll step writes the plan and the plan
  announces it at once, so `_edit_elements` holds `_refreshing` across the write.
  Without that the announcement re-carries the preference as it stood and undoes
  the edit.
- **A volley in flight** has paid its bill. While this seat's flies
  (`CommandTrayBodyBase._is_own_launch_in_flight`) the body carries nothing,
  repaints no socket and leaves `%Hint` as it stood, as the bar holds its
  slices. Its socket, like a flying cast's (`InfusionSockets.held_reason`),
  takes no click and says so.

**The Scout body** (`bodies/scout_body.tscn`, `ScoutBody`) is the tray's body
while the Scout action is armed (`ScoutMode`, a `ScoutShotPlan`): `CommandTray`
keys its body on the scene, `_scene_for(plan)`, since the Scout plan shares
`mode == RANGED` with the volley. It holds the volley bar as the count of scout
arrows, Reset, Launch, `%Hint` (the prompt, else the plan's first `validate()`
error) and `%PriceLine`, which reads in scout arrows and leaf shots. It has no
element socket, no readout and no volleys line: a Scout action carries no
element and counts as no volley.

- **The count** is the plan's, never the seat's memory. An empty
  `ScoutShotPlan.ammo` reads as one arrow; every refresh writes the list back,
  scout types only in roster order, clamped to `ScoutShotPlan.max_n()` (the scout
  stock within the shots left on the reaching leaves; the scout stock alone
  before a target is aimed). A plan re-armed after a launch starts at one again.
  Nothing is written while the seat's own shot flies. The bar steps by one only,
  Shift or not (`VolleyBar.steps_by_wave` off, so its tooltip names no wave).
- **The Scout button** (`%ScoutButton`) stands in both bodies. Unpressed in the
  ranged body, a press calls `PlayerInputController.arm_scout()`; it is disabled,
  with the reason as its tooltip, while the quiver holds no scout arrow or no
  firing leaf has a shot left (`ScoutBody.paint_arm_button`, the one answer both
  bodies give). Pressed in the Scout body, a press calls `arm_attack(NONE)`.
- **No tab is lit** while Scout is armed (`AttackModeBar.clear_active`), so a
  press on Ranged asks for Ranged and a press on Manage puts Scout away.

**The info row.** `%Hint` prompts for a target and, once one is aimed, says why
the volley cannot launch: the plan's first `validate()` error. A reason hides the
"room for k more" line. `%LeavesLabel` takes the row's free width and clips, with the whole
line in its tooltip, so the leaf count moves no minimum width
(`test_many_leaves_stay_inside_the_tray_budget`).

**The readout** (`%Readout`, `_paint_readout`) says what the load does, beside the
cards and left of the socket, in this order. Each line is gone when it has nothing
to say, the column with them.

- `%StacksLine`: the stacks an arrow, the arrows, the total, from
  `ReadoutLines.volley_stacks`; it needs a composed volley. When the points buy
  no whole stack (`volley_stacks_per_point` below 1) it says so instead
  (`ReadoutLines.volley_too_few`).
- `%PoolLines`: the bill, one line an element, from
  `ReadoutLines.fill_pool_lines`, which `MeleeBody` fills its own with.
- `%PoolNotice`: a setting the pools cut short, in the cast's words
  (`ReadoutLines.pool_notice_text`).
- `%VolleysLine`: which volley the next one is at the target, once one was spent
  there. At a spent target it is gone and `%Hint` carries the refusal. The board
  shows the same count as marks on every target volleyed this turn, and a spent
  one's marker turns grey (`HighlightRole.INVALID`) unless it is the one aimed at.

A flying volley holds them as it does the socket, except the pool lines, which go:
the bill is paid. The column's width is authored and its own lines are one clipped
row each (the notice two), the whole text in the tooltip, so nothing said moves the body's minimum
width; only the card row gives way
(`test_the_whole_readout_stays_inside_the_tray_budget`).

## HeroSigilCard (`ui/hud/hero_sigil_card/`)

Left column, top card: class emblem (spinning ring + glyph), level badge, entity
name + class subtitle, the hero's element gains as pips, Health as a `PoolGauge`
with a dimmed "+N/t" regen caption.
Also the floater-anchor origin for entity/core stat-change toasts
(`float_anchor`; `GameRoot` wires `FloaterDirector.player_anchor`).

The whole card is the door to the inner ring (a left click emits
`ring_requested`), so hovering anywhere on it swells `%HoverHalo` (`EmblemHalo`,
chrome gold like the badge and level tab) round the portrait. The exit handler
rect-checks the pointer, because a mouse-stopping child reports as an exit.

**The element gains.** `%GainPips` is the scene a core wears on the board
(`ElementGainPips`, `docs/domain/node-readouts.md`), here with every element on one
line and no gate: it shows while a hero is bound, follows his gains live, and never
shows a bank (that is the turn panel's). `bind` hands it the hero's board; it drops
the last board's subscriptions itself, so it stays out of `_binds`. The row keeps
one pip's height (`custom_minimum_size`, twice the default `pip_radius`) so a first
gain does not move the card; change the two together. A gain past 7
(`max_pips_per_element`) shows one pip and its number (`number_past_max`), so the row
never widens the card: a larger pip needs a lower threshold.

**XP is not this card's business.** The gauge, its "+N XP" chip and the
level-replay state machine live in `XpTrack`. `XPRow` survives only as hidden,
deliberately UNBOUND scenery: a second binder on the same `xp` pool would run its
own sequencer and emit a second `level_reached`, which `LevelUpFlourish` would
stamp as "x2" for a single level. The level badge stays — `HudRoot` drives it from
`XpTrack.level_display_changed` via `show_level`, so badge, flourish and bar beat
together.

Root is a 0-margin `MarginContainer` (not a plain `Control`) so its reported
minimum size aggregates its children's — a plain `Control` reports (0,0), which
collapsed this card to zero height inside `HudRoot`'s `LeftColumnSlot`
`VBoxContainer` (shared bug across all HUD cards; see `combat_readout_card.gd`).

**The inner ring's door.** A left click anywhere on the card emits `ring_requested`
(`HudRoot` decides what opens); `%RingBadge` shows the hero's unspent
`ring_points.current` while it is > 0 and pops on `Events.ring_point_minted` for
that hero. The root STOPs mouse so a click never falls through to the board; every
decorative `Control` under it IGNOREs so the click reaches the root.

**The build it wears.** The emblem rim (`%EmblemRing`) is the build read. With
nothing bought it is the spinning ring in the hero's colour. Once a cell is
bought it holds still and becomes segments, one per aspect bought into, in that
aspect's hue: `RingSilhouette.arcs` gives each `min_arc_deg` plus its tier-sum's
share of the rest, so the rim is always full and a one-cell aspect stays legible.
Hovering a segment tooltips the aspect and its tier sum; the ring PASSes the
mouse and never accepts a click. The cell table comes from `ring_system`,
injected by `HudRoot`; without one the rim stays plain.

**Level.** `%LevelBadge` lives in `LevelEar`, a tab in the card's top-right
corner, off the portrait so it never reads as one of the emblem's marks.

## MinimapPanel (`ui/hud/minimap_panel/`)

Bottom-left cluster: the whole board at a fixed scale, with fog, a live viewport
outline, and click/drag to move the camera.

**Three layers, split by redraw cadence** — the entire performance story at
500-2500 SkillNodes:

- `MinimapGraphLayer` — dots + edges. Rebuilt on topology/ownership change only,
  drawn in two batched calls. It self-shades against the vision field
  (`minimap_graph_fog.gdshader`), so a fogged node is drawn at alpha zero rather
  than relying on the fog quad above it.
- `FogLayer` — a `ColorRect` running `minimap_fog.gdshader`, sampling the same
  GLOBAL vision field `FogOverlay` writes each vision tick. Zero CPU: the minimap
  asks `VisionSystem` nothing.
- `MinimapViewportRectLayer` — the outline. The only thing that moves with the
  camera, and the only thing a pan invalidates.

**Extent** is the raw SkillNode AABB plus a few percent of breathing room, held
FIXED. It is NOT the camera's effective bounds (those rescale on every zoom step,
so the board would breathe under an outline that is itself resizing: the board
must hold still), and NOT the AABB grown by `GraphCamera.pan_margin_base` (pan
SLACK; at 400 world units a side it nearly tripled a typical extent and the board
drew at a third of the panel). The minimap frames the graph, not the camera's
freedom of movement.

The outline can therefore run off the board's edge when the camera is panned into
the slack (~350 world units), and at low zoom the view is simply wider than the
graph; `MapArea` clips the overhanging sides. **Owner call, 2026-08-24**, choosing
that over clamping the box or widening the board: *"Leave it clipped."* The box
tells the truth — you really are looking past the graph, and the side that goes
missing is which way you overshot.

Out of v0: sensed-only blips, archetype fill + ownership ring, per-entity
territory boxes, combat pings, minimap zoom levels. Each is an added layer or a
swapped colour helper, not a rewrite.

### MinimapViewportRectLayer — device-pixel snapping

The white outline of what the main view covers. Split out of `MinimapGraphLayer`
because its cadence is the opposite: it moves on every pan and breathes through
every zoom tween while the graph is static for whole turns. It holds a rect in
MINIMAP-LOCAL space, not a camera — `MinimapPanel` owns the world mapping.

**The box is four filled spans, snapped to DEVICE pixel boundaries.**

1. A stroked `draw_rect` centres its hairline on the path, so an edge on a pixel
   boundary covers half of each neighbouring column and reads as nothing.
2. Snapping to whole LOCAL pixels does not fix that: `project.godot` sets
   `stretch/mode = "canvas_items"` against a 1440x960 base, so at any other window
   size the HUD is scaled by a non-integer factor.
3. Nor does a span one device pixel WIDE: Godot's 2D canvas does not antialias
   filled geometry — a pixel is covered iff its CENTRE falls inside the span, and
   a span landing halfway between two centres contains neither. This produced
   "fault lines" at a fixed set of screen positions per axis, same x for left and
   right edges, unaffected by panning: a property of the coordinate, not the edge.
4. Snapping against `CanvasItem.get_global_transform_with_canvas` is the wrong
   grid: it stops at the canvas and excludes the viewport's stretch (a 1440x960
   canvas in a 1440x932 window reports scale (1, 1) while the screen scales by
   ~0.971). `CanvasItem.get_screen_transform` goes all the way to the screen.

So the box is transformed into device space, snapped to integers there, and the
spans are transformed back (`_draw`): each covers exactly one full pixel column or
row and contains its centre by construction, at any window size and camera
position.

## SpellPickerBar / SpellPickerButton (`ui/spell_picker_bar/`)

The bar renders the player `SpellBook` as a row of `SpellPickerButton`s;
selecting one routes through `spell_selected`, which UIRoot forwards to
`MagicMemory.selected_spell`. It self-syncs two independent gates on each button:
the bar-wide act gate (not your turn / no AP: grey AND unclickable), and whether
ANY owned node clears the spell's `min_degree`. The latter goes grey but STAYS
clickable so the press can float its own denial.

**`min_degree` is a territory question, not a source question.** There is no
pre-picked cast-from node, so the gate asks `SpellBook.eligible_sources` — the
predicate `SpellTargetUnion` builds its source set from — so the picker and the
highlights can never disagree about whether a spell is castable.

**`HFlowContainer`, not `HBoxContainer`.** A `Control`'s rect is clamped UP to
`get_combined_minimum_size`, so anchors lose to content min size. An HBox of N
fixed 96px buttons has min width `N * 96 + (N - 1) * sep` (824px at 8 spells),
which shoves the Command Tray out from under its slot. A flow container's min
width is ONE button; overflow becomes rows, and the owning body caps rows at two
and scrolls past them (see MagicBody).

**No layout feedback loop.** `_relayout` picks the button size from the bar's
*available* width (`size.x`, handed down by the tray) versus what the book needs at
full size — never from the bar's own minimum size. The `.tscn` pins
`custom_minimum_size.x` at `FULL_BUTTON_PX`, a constant the chosen size cannot
move, so the decision is a pure function of (available width, spell count), not a
fixed-point search.

**Number keys.** Tile N carries the keycap for `ui_select_spell_N`, derived from
its POSITION via `PlayerInputController.spell_keycap` — the book is loot-driven and
reorders. Spells past the ninth get no chip and stay mouse-only; key handling is in
`PlayerInputController`, gated on MAGIC being the live mode.

### SpellPickerButton

A toggle button (radio-managed by the bar's `ButtonGroup`) rendering a spell card:
top inset with one tick per `SpellDef.min_degree`; the spell icon full-bleed in its
square (or the noun letter via `IdentityBadge.letter_of`; the tile is identity
enough, so no `IdentityBadge` frames it); the name label; one `IdentityChip` per
innate intake (aspect glyph + count; a non-1 ingest rate is named only in
`tooltip_text`, e.g. `poison x2`).

Same shader scaffolding as `AttackModeButton` — the bg shader does rounded-rect
rendering, mouse-proximity glow, rim, breathing pulse when active, and a
desaturated/dimmed disabled state; the text shader gives the name a soft halo +
tint blend. Hover / pressed / disabled route into shader strength uniforms via
tweens. On hover it emits `Events.spell_hovered` / `spell_unhovered` so the
floating `SpellTooltip` (mounted in `HudRoot`) shows.

**Two independent gates.** Both grey the same shader term, but only one flips the
engine `Button.disabled`: `set_actionable` (bar-wide "your turn, AP left"; truly
disabled — the whole bar is dimmed, nothing to explain) and `set_has_caster` (any
owned node clears `min_degree`; grey but CLICKABLE). The caster gate stays
clickable because a disabled `Button` swallows the very click its denial toast
needs.

`spell_picked` is the gated report of a press: `SpellPickerBar` connects to THAT,
never to the raw `BaseButton.pressed`, because two independent listeners on one
native signal can't have one veto the other, and only this button knows whether
its own press counts as a pick or a denial.

## StatusOverlay (`ui/status_overlay/status_overlay.gd`)

Every status readout on a bar: the projected-damage segment and the icon row, for
ONE host's rows. Composed as a full-rect child of the bar it annotates; the bar
owns the wiring.

- **Host.** `bind` takes a `NodeCombat` or an `EntityCombat` (both answer
  `get_statuses()` and `projected_status_damage()`) plus the signal announcing a
  row change (`SkillNode.statuses_changed` / `Entity.statuses_changed`). A node bar
  binds its node, a core bar the entity — two overlays, never merged.
- **Fill.** The bar pushes the fill it is DRAWING through `set_fill` (its animated
  `value`, not the pool), so the band stays glued to the fill tip while a damage
  tween runs.
- **Model, then draw.** `refresh` rebuilds `segments` and `icons` from the live
  rows; `_draw` only paints. A consumer adds segments to the model, never draws
  status on a bar outside this scene. Zero rows -> hidden, so a clean node costs no
  `_draw`. Colour is the row identity's `tint`, unlifted; icons share textures and
  tint through `modulate`, so the row batches.
- **Corruption layer** (node hosts only: an entity row has no threshold). A
  `SandpileSpread` row of a `CorruptionStatus` at `N` stacks against the node's live
  `T` (`SandpileSpread.threshold_of`) draws N blips above the icon row and N pending
  chunks back from the tip, worth what a degree-loss pop deals
  (`CorruptionStatus.burst_amount` at `N`). While critical (`N == T - 1`) a ghost
  chunk follows, worth the extra a landing stack's pop deals at `T`. `N` is drawn as
  read: a transient `N >= T` mid-settle is legal. `T` moves with no row change (a
  neighbour's owner, an incident edge or gate flip), so while a pile stands the
  overlay also listens to those. The pulse reads one global clock in `_draw`.

# Addon visual registers — plan, elevation, or elsewhere

Where a `SkillNodeAddon`'s visual goes, and why "put the icon on the node" is
the wrong answer three times running. Companion to
[skillnode-emblem.md](skillnode-emblem.md) (which owns the *central* registers)
and `.claude/rules/skill-node-addons.md` (which carries the short version).

## The centre is not available

The middle of the disk is the **CARVE** slot — a single-winner register where
`KEYSTONE(40)` / `LOOT(30)` / `SPELL(20)` all outrank anything an addon could
contribute. An addon routing its visual through `get_emblem()` as a CARVE is
therefore invisible on exactly the loaded nodes worth caring about: bunker a
spell node and the bunker disappears. BLOOM is available (additive, no
contention) but is an entity-tinted *glow*, which suits presence and payload,
not armour.

So addons draw their own geometry outboard of the emblem. That is what SpikeRing,
Bunker and Watchtower do.

## Why the sprite keeps coming back

The tooltip icon is right there on the addon (`SkillNodeAddon.icon`), so pasting
it into a `Sprite2D` at the origin looks like the cheap correct move. Two faults,
not one:

1. **Register clash** — it sits on the busiest, most contended pixels on the node.
2. **Projection clash** — the icons (`mapping.txt`: `bunker-assault`,
   `defensive-wall`, `watchtower`) are *buildings in elevation*: ground line,
   vertical axis, read from the side. The gem is a dome lit from above. A
   side-view building laid flat over it reads as a UI sticker, not an object.

## Which register — decided by what the addon does

**Shell** (changes what the node is made of) -> **plan**, a concentric band past
the rim. Bunker's `armor` + `min_damage_taken` floor.

**Structure** (built on the territory, projects outward) -> **elevation**,
standing on the rim on a bearing. Watchtower's `vision_range` / `range`.

**Neither** is legitimate — Clamp draws nothing on the carrier and thickens its
incident `Edge`s instead (`graph/edge.gd`'s `_clamp_code`).

The split is a rule, not a compromise between two looks: it is the difference
between "this node is armoured" and "this node has a building on it", and it
tracks the mechanics (local defensive stats vs. outward projection).

## The plan-view band budget

Bands stack — a node can carry several of these at once — so each claims a radius
range as a fraction of `SkillNode.radius` and documents it. The drawing (and
its band) lives in the addon scene's `Visual` child — an `AddonVisual` script
in `skill_node/addons/visuals/` — never in an addon subclass:

| Addon | Band | Elements | Hue |
|---|---|---|---|
| Bunker | `[0.90, 1.12]` (overlaps the rim) | 4 chamfered plates | dark cool body, bright bevel |
| SpikeRing | `[1.00, 1.45]` | 12 radial spikes | owner colour |
| Toxin | rim, drifting outward (no fixed band) | `bubble_count` froth bubbles popping into gas puffs, one `_draw` pass | green (identity tint), gas on a named `Emissive` tier |
| Compromiser (`compromiser_visual.gd`) | rim, in place (no fixed band) | one beating pustule + `blip_count` blips that swell and pop into a fading ring, one `_draw` pass | the addon's identity tint; pustule core and pops on a named `Emissive` tier |

**Separate neighbours by tone as well as by geometry.** Element count is
unreadable at zoom; two mid-grey bands at adjacent radii read as one crust
however different their silhouettes are up close. Bunker separates from its
neighbours by *value* — dark plate bodies over the rim, a bright bevel.

**A band that overlaps the rim must be judged against BOTH rim states.**
`rim_ring.gd` blends a bronze `BASE_COLOR` toward `archetype_tint` when the node
is allocated and dims to silver when it isn't. A warm gunmetal separates cleanly
from the dim silver rim and vanishes into the bronze one. Procgen puts addons on
content nodes and players fortify their own territory, so **allocated is the
primary case**, and an unallocated-only preview cannot show the failure. Separate
by hue or radius, never brightness: brightening breaks the non-emissive intent
below.

Shared polygon builders (`annular_sector` with an outer chamfer, the shadow
translate, the house light direction) live in `skill_node/addons/addon_geometry.gd`.
They are statics on their own class rather than on `SkillNodeVisual` because
addons are **not** part of the `node_visuals_composite` family — they hang off
the `SkillNode` directly and are driven by `configure_visual`, not by the
composite's identity fan-out, so borrowing that base class's statics would imply
a membership that doesn't exist.

## Readouts: above and beside the node

A third register, for a *number the player checks* rather than a thing the node is
or carries: pips outside every band. Two occupants, on two sides:

| Readout | Where | Elements | Shown when |
|---|---|---|---|
| ShotsPips (`skill_node/shots_pips.gd`) | `row_offset_r = -1.7`: y = `-1.7 * radius` (negative is above the node), centred | `shots_left()` lit of `max_shots_per_leaf` dots | the local attacker's plan is RANGED and the node is a leaf of *their* territory |
| ElementGainPips (`skill_node/readouts/element_gain_pips.gd`) | to the right (`anchor_bearing_deg = 0`), near edge at `anchor_offset_r = 1.6` radii: past SpikeRing's 1.45, clear of the bars above and the terrain bars below | one line an element, one dot a point gained a turn, in the element's tint on a named `Emissive` tier | the node is a visible core whose owner gains any element |

ElementGainPips is on cores alone, a handful a level, so it is a plain `_draw`.
ShotsPips is the render-budget template for any per-node readout that
hundreds of nodes carry at once: **one `Sprite2D`, one shared strip texture
(`CAPACITY` lit dots then `CAPACITY` unlit, built once in a `static var`),
default material.** "k lit of n" is a `region_rect` window into the strip,
the owner tint is `modulate` clamped under 1.0 — so it is UV + modulate
variation on one texture and every visible row batches into the same draw
(`rendering-performance.md`). It is refreshed off the writes that change it
(`SkillNode.shots_fired_this_turn`'s setter, BattleSystem's plan signals)
through `SkillNode._sync_shot_pips`, a deliberately narrow sibling of
`_sync_visuals` — a plan signal fires on every allocation while armed, and a
full emblem re-resolve per node per drag would not be free.

The node has no injected BattleSystem; it discovers one lazily through the
`HighlightController` group (the `PlayerInputController` precedent), which is
what a test must put in the tree (`test/unit/test_shot_pips.gd`).

## Elevation: straight up is shared

`skill_node.tscn` parks `HealthBar` at y -59..-46 and `CoreHealthBar` at y
-44..-28, both spanning x about +-35, and `FloatAnchor` at (0, -50). The
`WatchtowerVisual` script default is `stand_bearing_deg = 45`, which puts its
silhouette below y of about -21; the shipped `skill_node/addons/defs/watchtower_addon.tscn` sets
`stand_bearing_deg = -90` (straight up). Check the bars and `FloatAnchor` before
moving a structure's bearing.

An elevation piece needs a **contact shadow** at its footing, and should plant
just inside the rim (`_STAND_RADIUS = 0.94`) — without both it reads as pasted
over the node rather than standing on it.

Note the positioning contract still holds: the addon's own transform stays
identity. The bearing offset is baked into the drawn geometry, not into the root.

## Judge it at three zooms, on a dark unallocated node

A thin band of dark steel abutting the node's own dark rim renders as very nearly
nothing at distance, and many small parts (16 merlons) collapse into a dotted line.
Bunker therefore widens over the rim and warms/brightens its lit end.

Bold closed fills survive minification; thin many-part detail fragments (the same
point `.claude/rules/icon-assets.md` makes about baked icons). Build the shape out
of fills, and let the fine detail — Watchtower's X-bracing, Bunker's firing slits
— be what fades.

**Preview surface:** the sandbox host's **Node Visuals** tab
(`skill_node/visuals/panel/node_visuals_panel.tscn`) carries one slot per
structure addon plus an all-three crowding check. A headless `mise run check`
cannot validate any of this — it needs a real frame.

## Deliberately non-emissive

Bunker keeps every colour under 1.0 so it never enters the bloom pass
(`.claude/rules/hdr-color.md`). On a board where payload and identity announce
themselves with light, armour is the thing that absorbs it — and it should not be
the brightest object on its own node.

## Not yet built

A shell addon granting `node_health` (a resource that gets *consumed*) could
chip as the node takes damage. Deferred: it needs a health-change hook on the
addon and a redraw path.

## WatchtowerVisual: construction notes

`WatchtowerVisual` is the one addon drawn as a building, not a shell: a lattice
tower in elevation on the carrier's rim, roof and railing above, legs planted on
a contact shadow. It stands on the rim, not the middle, because the middle is the
CARVE slot (`skillnode-emblem.md`) and a side-view building laid flat over a
lit dome is a projection clash.

- **Bearing is constrained** by the health bars and `FloatAnchor` (see
  "Elevation: straight up is shared"): the default lower-right bearing keeps the
  whole silhouette clear of both bands while the tower's feet touch the rim.
- **Bold closed shapes first, lattice as detail on top.** At the zoom where a few
  hundred nodes share the screen, thin many-part glyphs fragment into noise and
  solid silhouettes hold (`.claude/rules/icon-assets.md` makes the same point
  for baked icons). Legs, cabin and roof are filled polygons that survive
  minification; the X-bracing is lines that fade out, losing detail, never shape.
- **The lantern:** the cabin window holds a lit beacon in the addon's identity
  hue (Scout's, never a school family colour), glowing on a named `Emissive`
  tier with a slow breath and a soft halo. The hue derives from the parent
  addon's `SkillNodeAddon.tint`, never authored on the visual.

---
status: exploring
---

# Info Gating — Skill Tree of Life

---

## The pitch

Visibility on the graph is not a boolean. A viewer can know that *a node
exists* without knowing *what it is*; can know *what archetype it is*
without knowing *who owns it*; can know *who owns it* without knowing
*what modifiers it carries*. These are independent dimensions of
information, and the game gets more interesting the more we can dial
each one separately — for the player, per enemy entity, and per
mechanic.

Today the engine has two states: **visible** (full info, clickable) and
**sensed** (a faint outline, no detail). That's a useful starting
point but it's a 2-level enum where what we actually want is a vector.
This doc captures *what the vector should look like* so the next
implementation pass on the vision system has a target to aim at, and so
mechanics in design (sensor towers, signal blockers, recon spells, the
Fairy's narration, eventual fog-of-war PvP) all reach for the same
vocabulary.

---

## The dimensions

Each is independent. A given "info level" toward a node or edge is
a tuple of which gates are open.

| Gate | Open means viewer can learn… | Closed means… |
|---|---|---|
| **Existence (node)** | "There is a node at this graph position." | Position hidden — node isn't even drawn |
| **Existence (edge)** | "There is an edge between these two nodes." | Edge hidden — topology not revealed |
| **Archetype** | The node's base type — e.g. "this is a STR node" | Outline shows but base-type colour suppressed |
| **Allocation status** | Whether the node is owned at all | Allocation = unknown |
| **Owner identity** | *Which* entity owns it (their colour / name) | Allocated, but by whom is hidden |
| **Core flag** | Whether the node is its owner's core | Core star suppressed |
| **Modifiers** | The list of `StatModifier`s the node grants | Modifier content hidden |
| **Addons** | Which addons (Armor Ring, Buffer, etc.) sit on the node | Addon visuals + tooltip suppressed |
| **Combat HP** | Current/max HP of the node | HP bar hidden |
| **Local stats** | The node's specific stat overrides | Hidden |

**Vision = all gates open.** That is the design definition of "in clear
sight" — not a separate code path, just every gate set to open. The
implementation should treat full vision as the maximum point on the
same scale as everything else, not as a distinct mode. That way new
information dimensions added later automatically extend "what does it
mean to be in vision" without rewriting the visible path.

---

## Default gate profiles

Most mechanics will fit one of a few common profiles. Profiles are *not*
the source of truth — they're shorthand for the underlying gate vector.

| Profile | Existence (node) | Existence (edge) | Archetype | Allocated? | Owner | Core | Modifiers | Addons | HP | Local stats |
|---|---|---|---|---|---|---|---|---|---|---|
| **Hidden** | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ |
| **Sensed** (current MVP) | ✓ | ✓ (if both endpoints reached) | ✓ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ |
| **Scouted** (proposed) | ✓ | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ |
| **Identified** (proposed) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✗ | ✓ | ✗ | ✗ |
| **Vision** | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

Gaps between profiles are where mechanics live:

- A scrying spell could open **Modifiers** + **Addons** on a single
  target without opening **Existence** for any nearby nodes — "I can
  read its secrets but not see around it."
- A truesight aura could open **Owner** on every node within range
  regardless of other gates — the rumoured presence becomes a known
  enemy.
- An Anti-Recon node could *close* the Archetype gate within its
  influence — sensed-only neighbours read as featureless rings even
  to a viewer who'd normally read archetype at this range.

---

## Decided: what a viewer learns about an opponent's stats

**Settled 2026-08-18 in #473** (the multiplayer sync-model session), because
versus forced the question "does every opponent know the full stat board of
every entity?". The answer is three rules, and they are gate-vector rows rather
than a new system. What they need beyond today's tooltips — a per-viewer stat estimate, the
shift stat-radar panel — is unbuilt; built, they would be a *display* rule, and under the deferred
fog-filtered sync model the delta filter, unchanged.

**1. Node-local stats are public whenever the node is visible.** Current/max HP,
`armor`, `min_damage_taken` — all open at the **Vision** profile, as the table
above already has them. This is stated as a *guarantee*, not an incidental: you
must never attack a node and only then discover it had 50 armor. Combat
legibility outranks the information game here, and until armour has a visual
encoding, the readout is the only channel there is.

**2. Entity-level stats are a best estimate derived from what you can see.** No
stat board is ever synced or revealed wholesale. Node modifiers are public
(rule 1), so a viewer *reconstructs* an opponent's build from the territory they
have scouted: spot three nodes each granting +10 STR and the readout says
**"+30 STR (estimate)"**. Scouting is how you learn a build — which makes the
sensor/vision layer a genuine intelligence mechanic instead of decoration. The
estimate is necessarily a floor: it cannot see core-class modifiers, looted
relics, or pool `current`.

**3. Seeing the core opens everything.** If a viewer can see an entity's core
node, they get that entity's **exact** stats — no secrets. Hide your core to
hide your build. This gives core placement a third axis on top of survivability
and reach: it is also your information posture.

**Where this surfaces:** the tooltip-V2 shift-panel (#343–#345) — hovering an
enemy node and holding `shift` raises a panel with a stat radar. That panel
shows **actual** values when the core is visible and **best estimate** values
when it is not, and says which it is showing. One panel, two states, driven off
the same gate vector.

---

## Mechanics roster (current design pressure)

These are the mechanics that already exist in design and need this
system to land cleanly:

- **Sensor range** (engine, MVP) — opens the **Sensed** profile on
  every node within N hops of an owned node, scaled by per-node
  `sensor_range` local stat. Edges between two reached nodes open
  their existence gate. Today this is hardcoded; should become "this
  mechanic raises the gate vector to **Sensed** within its reach."
- **Sensor Tower addon** (design) — pumps `sensor_range` on its node,
  same gate vector as Sensed.
- **Signal Blocker / Anti-Recon** (design, in vision-system future
  hooks) — raises hop cost OR closes gates within influence.
- **Recon spells** (design, spells.md) — single-target gate openers
  for **Modifiers** / **Addons**. Need a way to *upgrade* a node's
  info level for the caster only, for a duration.
- **The Fairy** (design, lore) — narrative reveals can be modelled as
  the Fairy opening specific gates at story beats. Same surface.
- **The scout shot** (a first form is built; its redesign is open) —
  ranged's way to open gates at a distance. What it should be is not
  settled: § Open: the scout shot.
- **PvP fog of war** (design, GDD) — each entity has its own gate
  vector toward every other node. The current single-viewer
  VisionSystem implicitly assumes the player is the one viewer; the
  general form is per-entity.

If we get the surface right once, all of these become "edit a gate
vector" rather than each one adding a new render path.

---

## Open: the scout shot, ranged's answer to vision

**A design beat opened 2026-12-24 and settled in part the same day.** The
shape is settled: a scout shot is its own action and its stacks mean
vision and nothing else. Its reach and its price are open. The section
holds the owner's thinking in his words, the five candidate pictures the
design pass put to him, his answers, and what is left.
What a scout shot does in the build today, and where that falls short, is
issue #1915, with the seven forks a redesign has to close.

### The problem ranged has

Owner, 2026-12-24, verbatim:

> my thoughts on scout arrow (these thoughts might as well be in a design doc, maybe it should be if it isn't):
> almost all attacks need a target node to be in vision before they can be fired at. at least: ranged needs it, magic needs it. melee doesn't need it, they can swing into the dark and hit whatever is in there. magic spells also can bounce off (from the visible primary target) into the darkness doing their thing
> this puts ranged in a uniquely disadvantaged position: they are ranged but need to have vision close or else they can't see shit.
> first idea is then: scout arrows. fire them at a node they can see, and that node becomes a light source for you(r camp), scaling with the Scout stacks you manage to land on it
> great. but this means you can only eat away ~semicircles, like marginal vision gain, diminishing returns because of what has already been made visible.
> hence i thought: we should get a second mode. that fires into the darkness. but: real darkness? blind shot just pick a position? that'd be totally new -- if you picked *empty space* then an empty space suddenly would act as vision source. would not be the worst but.. does require some entirely new things like some random spot being a vision source instead of a SkillNode being one. still: could be fun to allow it. like firing blindly, hitting one -> hey that's a SkillNode hit like any other and Scout stack(s) could be applied, or hit nothing could also light up the surroundings for a few seconds without a persistent holder and just extinguish.
> but then i figured a compromise by using the sensor system: sensed nodes you can see the outline of while they may be in the fog of war entirely. can't target them with attacks, can't see stats, you just know that there's a node there and iirc what archetype (≈rim color) they have like "this is a DEX node due to me seeing just a green rim". so i figured: how about a special Scout action or shot (tbd how exactly these can be launched and at what cost and how often; so far the most intuitive direction i got was "you need at least 1 Scout arrow in your quiver for this" but besides that still need to iron out the specifics) that you can fire at a *sensed* node and have it be lit. it suffers somewhat less from the marginal vision gain, or not at all if your `sensor_range` (counted in HOPS) is actually shyte and doesn't extend much or at all beyond your `vision_range` (counted in EUCLIDEAN PX DIST), or when your vision range is shyte but your sensor range is heckin good you can actually fire at a distant sensed node while your vision is nowhere near! to me that sounded like a good unification of sensor × vision × scout. but the exact mechanics/costs etc still need to work out

### The three shapes in that text

The split into three is the pass's reading; the words in quotes are the
owner's.

- **A scout arrow at a node you can see.** The node becomes a light for
  the firer's camp, and the light scales with the Scout stacks landed on
  it. Its limit, as he names it: *"you can only eat away ~semicircles"*,
  because most of the lit disc was visible already.
- **A blind shot at a position in real darkness.** A floated alternative,
  not his direction. If the arrow strikes a node, it is *"a SkillNode hit
  like any other"* and Scout stacks apply. If it strikes nothing, it
  lights the spot *"for a few seconds without a persistent holder"* and
  goes out. It needs what he calls *"some random spot being a vision
  source instead of a SkillNode being one"*.
- **A scout shot at a sensed node.** His direction: *"a good unification
  of sensor × vision × scout"*. The outline is the target, and the node is
  lit. `sensor_range` counts hops and `vision_range` counts pixels, so the
  two reach differently: where sensing runs past sight, the shot lights
  ground the camp could not otherwise see, and the diminishing return of
  the first shape goes away.

In this doc's terms the third shape makes the **Sensed** profile a
targeting gate for one action: an open Existence gate is enough to aim.
Which profile a lit node then opens, for whom and for how long, is part of
what is open.

### What the owner left to be worked out

His words: *"tbd how exactly these can be launched and at what cost and
how often"*, with one lean so far, *"you need at least 1 Scout arrow in
your quiver for this"*, and *"the exact mechanics/costs etc still need to
work out"*.

### Five candidate pictures

Proposals of the design pass of 2026-12-24. The owner's answers follow the
list.

1. **The lantern** (the owner's direction). Aim at a sensed outline. The
   arrow sticks, and the node is a light for the camp. `sensor_range`
   becomes ranged's exploration stat.
2. **The relay.** A lit node also extends sensing from where it sits, so
   its neighbours appear as new outlines. Scouting leapfrogs from light
   to light, which removes the diminishing return.
3. **The flare** (the owner's blind shot). Fire at empty dark. The area is
   lit for this turn only, with no holder. If the arrow strikes a node it
   sticks there as a lantern.
4. **The tracer.** No separate scout step. A real volley is aimed at an
   outline and led by a scout arrow: if the arrow reveals a hostile, the
   rest of the volley lands, and if not, those arrows are spent.
5. **The painted target.** Scout stacks on a hostile node also help the
   shots that follow against it, in range or in crit.

### What the owner settled, 2026-12-24

**The pictures.** Owner, 2026-12-24, verbatim:

> lantern: yes, as baseline
> relay: good idea and might close a loop, but might put too much on one mechanic. parked
> flare: good idea, not sure if we allow that just yet. "target any game world coordinate" is too new but we should keep this in mind
> tracer: no, would make it too much of a regular attack
> painted tgt: i mean, lantern already does this! the Scout stacks (added by the lantern mechanic) sitting on it don't disappear immediately and could linger for a while as they diminish over time. so this is not really a new mechanic, this *is* lantern or what is the difference?

- **The lantern is the baseline.** A scout shot is aimed at a sensed
  outline and the node is lit for the firer's camp.
- **The relay is parked**, and so is **the flare**. The flare's blocker is
  his: a target that is a world coordinate and not a node is too new.
- **The tracer is rejected.** A scout shot is not a regular attack.
- **The painted target is not a mechanic of its own.** Stacks that linger
  and fade already keep a node lit for the shots that follow.

**Scout stacks are pure vision.** The one thing the painted target added
was a combat bonus for later shots at a scouted node. Asked whether he
wanted it, the owner, 2026-12-24, verbatim:

> lantern, pure vision
> increased crit dmg or crit % taken is more fitting for another Aspect

**It is its own action.** The pass put three ways to fire it: its own
Scout action the player chooses; any volley made only of scout arrows is a
scout shot wherever it is aimed; keep today's rule, where the fog decides,
and let the host re-derive the fog. Owner, 2026-12-24, verbatim:

> own scout action sounds good
> the cost.. at least 1 Scout arrow (while supplies [=quiver] last)
> more scout arrows -> more Scouted stacks that land, bigger reveal -- these mechanics are already in!
> scout arrows can also still be included regularly in a volley which adds little benefit to yourself besides possibly a) keeping your target visible even as you move your own constellation away via deallocation b) grant vision for your allies even if they aren't nearby [tho afaik vision is camp-shared? or not? not sure. doesn't matter in this respect really]

So: the player chooses to scout, at least one scout arrow is spent, more
arrows land more stacks and a wider disc, and scout arrows may still ride
an ordinary volley.

What falls out of "its own action" is the pass's reading, tentative until
the spec is written: the kind of shot is a fact the player chose, so every
machine knows it without reading one seat's fog; it is not a volley, so it
never counts toward a target's volleys and carries no element; and the
tray no longer swaps the composition under the player's hand.

A naming note: "lantern" is already a word in the code, for the light a
scout carrier casts in flight (`ScoutStatus.lantern_radius_for`). The
picture keeps its nickname here; the action is "the scout shot" or "the
Scout action" in a spec.

### Still open

- **Reach.** Whether a sensed outline must also be inside a firing leaf's
  `range`. Owner, 2026-12-24, verbatim: *"good question, i'm on the fence.
  option A kinda implies your nodes can suddenly fire (possibly) a lot
  further than normal, and relatively blindly (at hidden but sensed target)
  at that. mmmmm"*. Option A was "sensed is enough". The other option on
  the table: sensed and inside a leaf's range times a scout factor, default
  1.0, "scout what you could shoot". At base a leaf's `range` is 400 px,
  `vision_range` is 400 px and `sensor_range` is 2 hops.
- **Price.** Whether the action also costs an action point (the owner's
  2026-09-21 call was 1 AP at a sensed node; on 2026-12-24 he named scout
  arrows only), and whether a scout arrow spends one of a leaf's shots for
  the turn (5 per leaf at base, shared with damage volleys).
- **Visible nodes.** Whether the action may also be aimed at a node the
  firer already sees. An ordinary volley can only be aimed at a hostile
  node, so today no scout arrow can reach a visible node nobody owns.
- **Fading on a node nobody owns.** Today a `Scouted` row fades at its
  holder's turn end, and such a node has no holder. `StatusDef` already has
  a per-world-turn decay switch.
- **The AI**, and **what the scouted side is shown**: forks 7 and 6 of
  issue #1915, untouched.

---

## Implementation sketch (not a contract)

The shape that keeps coming up: **per-viewer-per-target gate vector**,
computed by `VisionSystem` as the union of contributions from each
mechanic the viewer participates in. Roughly:

```
viewer × target → InfoLevel { existence, archetype, owner, ... }
```

- Mechanics register as "info sources" with a function
  `contribute(viewer, target) → InfoLevel`. Default is empty.
- The system unions contributions (per-gate OR — once any source
  opens a gate, it's open).
- `SkillNode` / `Edge` render against the resulting `InfoLevel` for
  the *local* viewer (single-player) or the controlling-entity viewer
  (PvP, eventually). The current `sensed: bool` becomes a derived
  view of "info level for the local viewer is sensed-or-higher."

This is sketch-level — pick a real data shape (struct vs. bitmask vs.
dictionary) when implementing, against actual mechanics that need it
rather than the speculative roster above.

### Ergonomics requirements

The thing that makes or breaks this system isn't the data model,
it's whether a designer can sit down with a new mechanic in mind and
quickly answer: *which gates does this open, how far, for whom?*
The interface should make that question reflexive.

- **Per-gate granularity** in the authoring layer. A mechanic should
  declare "I open Archetype within 3 hops" without having to also say
  anything about Owner or Modifiers — those default closed.
- **Profiles as presets, not categories.** "Sensed" is a shorthand
  designers can pick to fill in the common case; the system stores
  the underlying gate vector and a custom mechanic can deviate from
  the profile without forking it.
- **One render path per gate.** Renderers ask "is the Archetype gate
  open?" not "is the node sensed?" — so a new gate-opener mechanic
  doesn't need a render code path of its own.
- **PvP-ready from day one.** Even while we're single-player, every
  query is `(viewer, target) → InfoLevel`, never `target →
  InfoLevel`. Skipping this is the kind of choice that takes weeks
  to unwind later.

---

## Not in scope here

- The data structure that backs the gate vector — pick when there's
  a real mechanic forcing the choice.
- UI for the player to *see* info levels (e.g. a tooltip that says
  "you know X about this node but not Y"). Worth doing, but a
  separate doc.
- How info persists across turns / between sessions. Today vision is
  recomputed every frame from scratch; "discovered once, remembered"
  is a separate mechanic.

---

## Engineering companion

[../domain/vision-system.md](../domain/vision-system.md) is the current
engineering doc for the vision system. The MVP sensor/sensed
implementation lives there. When the info-gating system actually
lands, the engineering details move to a sibling
`docs/domain/info_gating.md` and this design doc stays as the *why*.

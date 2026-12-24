# The shared spell-VFX primitive kit (#670)

Five composable primitives that every per-spell VFX unit (#671-#678) assembles
from, so eight spells share one vocabulary instead of authoring eight. The
always-on pointer lives in [`.claude/rules/spell-vfx.md`](../../.claude/rules/spell-vfx.md);
this is the catalogue, the coordinator/clock contract and the reasoning.

Everything here is previewable from the sandbox host's **VFX tab**, left column
(`addons/sandbox_host/tabs/20_vfx_primitives.gd`): body x path x ease x crit
tier, on its own stage. That gallery's catalogues are the shopping list — if a
primitive is not in them, a per-spell unit will not find it.

## The catalogue

### ProjectilePath — the seven shapes

| Path | File | Use |
|---|---|---|
| `BezierArcPath` | `ui/vfx/projectile/path/bezier_arc_path.gd` | Quadratic arc through apex. Default for JUMP. |
| `LinearPath` | `ui/vfx/projectile/path/linear_path.gd` | Straight lerp origin→target. Canonical for EDGE. |
| `SelfLoopPath` | `ui/vfx/projectile/path/self_loop_path.gd` | Cubic Bezier teardrop loop. For SELF_LOOP (origin == target). |
| `CubicBezierPath` | `ui/vfx/projectile/path/cubic_bezier_path.gd` | General cubic with launch/arrival tangents. |
| `Curve2DPath` | `ui/vfx/projectile/path/curve2d_path.gd` | Authored `Curve2D` sampled and mapped. Used by AllocationVFX. |
| `WavePath` | `ui/vfx/projectile/path/wave_path.gd` | Lerp + transverse sine (#670 P3). "This propagates" rather than "this was thrown". Reverberator / Resonator. |
| `JitterPath` | `ui/vfx/projectile/path/jitter_path.gd` | Lerp + perpendicular hash noise (#670 P4). Unstable arcing electricity. Spark / the lightning family. |
| **Bounce** | `ui/vfx/projectile/path/bounce_path.tres` | A `BezierArcPath` at `apex_height = 420` — a high lob **over** the edge rather than a traversal along it, authored as a `.tres`. Reverberator. |

**Bounce is the catalogue's one authored entry:** a *tuning* of `BezierArcPath`,
not new geometry, so a `BouncePath` subclass would be a second name for one
shape. A named `.tres` is composable into any per-verb slot on any coordinator;
a `SubResource` is reachable only from the scene that owns it.

It is a **shared, live** resource — the shared coordinator's fallback slot and
Reverberator's `jump_path`/`edge_path` all reference the same instance. That is
safe because `evaluate` is pure and nothing mutates a path at runtime, but it
means anything that *does* want to retune it must `duplicate()` first (the
sandbox gallery does, for exactly this reason).

| Primitive | Files | What it is |
|---|---|---|
| `BoltBody` | `ui/vfx/projectile/visual/bolt_body.tscn` + five inherited configs (`bolt_small` / `_blunt` / `_streak` / `_packet` / `_soft`) | The workhorse body. Supersedes `GlowingDot` **for spell use** — `GlowingDot` is not deleted, it has non-spell callers. `MAX_TRAIL_SEGMENTS` is **8**; `_TAPER_SPAN` stays pinned at 4 so raising the cap re-spreads nothing, and segments past the fourth extend the tail at tail values. |
| `ImpactRing` | `ui/vfx/projectile/visual/impact_ring.tscn`, `impact_ring_absorb.tscn`, `impact_ring_reverberate.tscn` | Punctuation, and the **sole home of the crit grammar**. `OUT` = impact, `IN` = absorb/gather. **Reads two context channels off `_on_context`, never both:** with `visit_ramp_visits > 0` the `visit_index` ramp owns `expand_radius` and `emissive_tier` (authored start → `visit_expand_radius_end` / `visit_emissive_tier_end`, clamped at `visit_ramp_visits`; Reverberator's `impact_ring_reverberate.tscn`, #677); otherwise `convergence_count` widens the radius (Resonator). Both work against the authored values, so a repeated entry never compounds. A composing spell just forwards the context — the stock wrapper does. |
| `EdgeEnergize` | `ui/vfx/projectile/visual/edge_energize.tscn` + `edge_energize.gdshader` | A travelling front of light **painted on top of** an edge. **Self-derives its own endpoints** (#687): `_on_context(entry)` reads `origin`/`target` off the entry and sets `edge_origin`/`edge_target`/`top_level` itself — a composing spell forwards `_on_context`, it does not stamp the endpoints. Composed one-per-bolt by Resonator (`resonator_edge_visual.tscn`, #678) and N-per-closure by Cyclone (`cyclone_ring_flash.tscn`, #710 — one front laps the whole closed ring in walk order over a fixed `lap_seconds`, wraparound edge included). Both are spell-specific compositions deliberately **not** catalogued here; `CycloneRingFlash` takes a plain polyline, so promoting it to a kit `RingFlash` when a second spell has a ring to light is a rename plus a gallery entry. |
| `FaultLineCrack` | `ui/vfx/fault_line/fault_line_crack.tscn` + `fault_line_crack.gdshader` | A glowing fissure painted on top of an edge, Fault Line's `edge_visual`. Width = the landed `status_id` (Sunder) stacks summed off the entry's `hits`, riding the bar's y-scale (unlike `EdgeEnergize`, where y-scale is left to the shader); a crit lifts it one named tier and shatters the struck node with a `ShatterField`. Self-derives its endpoints like `EdgeEnergize`. Pinned by `test_fault_line_crack.gd`. |
| `GhostLoopBody` | `ui/vfx/projectile/visual/ghost_loop_body.tscn` | A body wearing TWO heads — a lead plus a `ghost_alpha`-dimmed twin sampled `GHOST_T_OFFSET` behind it, off the lead's own recorded `(t, position)` history rather than a second copy of the path. "An echo chasing itself." Drop-in for any `body_scene` slot; worn by Reverberator (#677) and Resonator (#678). |
| `ReachMark` | `ui/vfx/reach_mark.tscn` | A forewarning on the board, not a projectile part: handed a `ShapeReach`, a tint and the attacker, it draws the reach's ring, or a ring on each hostile node it takes in, in one `_draw`. Glow tier, thickness, node-ring scale and fade-in are its knobs. Mounted by `ArrowVolleyCoordinator` (`docs/domain/vfx-units.md`). |

### `ComposedProjectileVisual` — how a spell gets a body AND a ring

A `Projectile`'s `visual_scene` slot takes **one** scene per verb, but nearly
every spell wants a flying `BoltBody` *and* an arriving `ImpactRing` (the crit
grammar). `ui/vfx/projectile/visual/composed_projectile_visual.gd` is the shared
wrapper that composes them, authored for #671/#672 and **intended for every
per-spell unit after them — compose with it, do not re-invent it.**

- `body_scene` — the flight body, instantiated up front, lives the whole flight.
- `arrival_companions` — spawned **only at `_on_arrival`**, in order. Not as
  static children, and this is load-bearing: `ImpactRing` autoplays on `_ready`
  unless its DIRECT parent is a `Projectile`, so a ring authored one level deeper
  would defeat that guard and fire a full flight early.
- `forward_crit_to_body` (default true) — set false when the body must not
  escalate on a crit while the ring still does (Bruiser, which must never read
  as lethal).
- `tint` — forwarded down to the body and, raw, to every arrival companion with
  a `tint` field (at spawn, and again on any later stamp). See below.
- `tint_strength` (default 1.0, bounded 0..1) — how far the **body's** colour
  moves from its authored colour toward `tint`; the body's authored alpha is
  always kept. Body only — companions get the raw `tint`. Healing Beam's orb
  sets 0.35 (a light caster tint). Tentative, easy to change.

It forwards the whole duck-typed visual contract to the body, and to each
companion as it spawns. Its own `finished` fires deferred once every child that
has one has fired — deferred because a zero-length fade would otherwise emit
before `Projectile`'s `await finished` is listening, which hangs forever.

### The caster tint reaches the body through the wrapper (#663 D4)

`MagicBounceCoordinator` resolves the caster **once per cast** and stamps the
projectile's visual right after `launch`, mirroring `ArrowVolleyCoordinator`.
Once per cast, not per event, because a spell has one caster and a
CANCEL/pure-utility event carries no hit to read an attacker off.

Pinned by `test/unit/vfx/test_caster_tint_stamp.gd`.

The wrapper sits BETWEEN the projectile and the body, so it must forward the
stamp down — a stamp that stops at the wrapper is invisible in exactly the
composed case every spell uses. It reaches the arrival companions too: identity
rides the body and the rings alike, and each companion decides how much of it to
show — `ImpactRing` keeps `tint` under its tier ladder, and its `crit_color`
takes over on a crit. Which colour goes *into* `tint` is the coordinator's call.

**The crit grammar is authored once, in `ImpactRing`** (#663 D6): tier 1 = one
ring at `Emissive.ALERT`; tier 2+ = a second concentric ring plus a
**single-frame** `Emissive.PEAK` core flash. **It is the IMPACT punctuation
first and the crit grammar second** — it plays on *every* arrival, with
`crit_tier = 0` meaning one plain ring at rest, and the grammar *"overrides this
upward; it never overrides it downward"*. So a crit reads as an **escalation** of
a ring that was already there, never as the ring's mere existence; spec an
acceptance criterion as "a non-crit rings at tier 0", not "a non-crit spawns no
ring" (#709 was written to the wrong one first). A spell gets its crit look by
*configuring that scene*, never by writing a second one — that is what keeps
"where it fired" reading as placement rather than as three different effects.

**Identity is motion and heat, never hue** — see Design decisions below.

#### Per-arc weight: `BoltBody.arc_weight` (#708)

A spell that **splits its damage across a fan** needs each drawn bolt to say how
much it is carrying. Cyclone's rank-1 arc takes 0.70 of the incoming damage and
its rank-3 offshoot 0.20, and before #708 they were the same picture.

The value rides the **per-projectile stamp**, next to `tint`, and it has to:
`_on_context(entry)` is the surface every visual reads, but a `ScheduleEntry` is
**one landing moment**, and a convergence is one entry holding several arcs. It
structurally cannot carry a per-arc number.

- `MagicBounceCoordinator` stamps `arc_weight` on `proj.get_child(0)` right after
  `launch()`, under the same `in` guard `tint` uses, from
  `PropagationEvent.incident_shares[i]` — where `i` is the arc's index, which is
  why `_arc_indices_for` returns indices rather than nodes. Resolving to nodes
  first and looking the weight up afterwards is exactly how the two arrays drift.
- `ComposedProjectileVisual` forwards it with the **setter + `_ready` re-push**
  pair `tint` has, because the stamp can land before the body exists. Body only,
  never the arrival companions: a weak offshoot must still punctuate at full
  strength, and dimming an `ImpactRing` by its share would undo the crit grammar.
- **`arc_weight_influence` defaults to 0**, so the channel is opt-in and the eight
  spells that do not split are untouched by construction. Cyclone's own
  `cyclone_body.tscn` sets it to 1 (direct proportion) and raises `head_size`, so
  a 0.20 offshoot is scaled down and still visible.

Direct proportion rather than a softened curve, because *"bolt size means current
damage"* is already learned vocabulary from #663 D3's Lightning/Leafblower
teaching pair. A splitting spell is saying the same sentence about the same
quantity, one hop earlier.

#### Per-landing weight: `BoltBody.magnitude_influence` (#663)

The same sentence again, one granularity out: `arc_weight` splits ONE wave across
a fan, `magnitude` ranks the waves against each other. `ScheduleEntry.magnitude`
is this landing's authored hit amount as a fraction of the largest landing in the
same outcome, normalized 0..1 by the compiler because it is the only thing that
sees a whole outcome at once. It rode `_on_context` from #543 and was read by
nothing until now.

Deliberately the same opt-in shape as `arc_weight_influence` — default 0.0, so
all nine configs provably take the old path — so there is one idiom to learn
rather than two. It only ever **shrinks**: magnitude tops out at 1.0 on the
biggest entry, so opting in cannot inflate a spell past its authored silhouette.
`_magnitude` defaults to 1.0, not 0.0 — an opted-in body that never receives an
entry must draw at full size rather than vanish.

**`SpellDef.power` is NOT the hook for this, and the mistake is inviting.** Power
is a coefficient, not a damage: `spell_def.gd` is explicit that the seed hit is
`spell_damage(cast-from node) x power`, so a power-3 spell from a weak caster
lands softer than a power-1 spell from a strong one. Sizing off power would
contradict D3's lesson every time the caster and the coefficient disagree.

**Cross-SPELL loudness has no derived answer and stays authored** in each
config's `head_size`. Nothing in a resolved outcome carries an absolute,
comparable "how loud is this spell" — magnitude is normalized *within* one cast —
so "Lightning should read bigger than Spark" is a designer's judgement, made by
eye against the spell playground's Loop toggle.

**Never put per-arc weight on the wrapper's `modulate`.** `ComposedProjectileVisual`
is a `Node2D`, so `modulate` cascades to the `ImpactRing` too.

### `WavePath.handedness` — which side the bow rides (#708)

`amplitude` is *how wide*; `handedness` (+1/-1) multiplies the perpendicular and
is *which side*. Two knobs rather than a signed amplitude, because a negative
amplitude held only at runtime is invisible to whoever opens the `.tscn` — and
widening the amplitude range would re-label the knob for Reverberator and
Resonator, which share the class and leave `handedness` at 1.0.

The coordinator resolves the cast's `turn_sign` **once per cast** (in `play()`,
beside the caster tint) and caches one flipped `duplicate()` **per verb**, cleared
per cast. Paths are shared live resources, so the sign can never be written onto
the authored one — and a whole hex wheel costs at most two duplicates, never one
per bolt. A `+1` or absent sign hands back the shared resource and allocates
nothing.

## Two things that will silently cost 60x

1. **Never a per-instance `ShaderMaterial`, and never animate a per-instance
   shader uniform.** Batching breaks on a different texture *or* a different
   material. All `BoltBody` instances share one texture + one `CanvasItemMaterial`;
   all `EdgeEnergize` overlays share one `ShaderMaterial`, and all `FaultLineCrack`
   instances share a second (`fault_line_crack_material.tres`). Per-instance variation
   goes in `modulate`, transform, UV offset or `INSTANCE_CUSTOM` — nowhere else.
   `test_bolt_body.gd`, `test_edge_energize.gd` and `test_fault_line_crack.gd` pin this at 60 instances.
2. **`EdgeEnergize` paints on top; it never touches `Edge`, `Graph` or the edge
   MultiMesh** — do not "optimize" it in there (reasons: "Why `EdgeEnergize`
   paints on top" below). Concurrency is bounded by **linger, not hop count**:
   `EdgeEnergize.max_live_overlays(linger, beat)`; Trail Blazer's `max_hops` is
   `inf`, so any "at most 20" reasoning is wrong.

Opt-in needs no new knob: the coordinator's per-verb `edge_visual` / `jump_visual`
/ … slots already express it. A bool on the def or the tempo resource would be a
second parallel opt-in channel for something the slot system already says.

## Coordinators and clocks

### Coordinator zoo

One per "shape" of action — see [attack_plan_system.md](attack_plan_system.md) for how `BattleSystem.launch_attack` picks them.

| Coordinator | Used by | Visual | Cadence knob |
|---|---|---|---|
| `MagicBounceCoordinator` (`ui/vfx/coordinator/magic_bounce_coordinator.gd`) | All magic spells (`SpellDef.vfx_coordinator_scene`) | `GlowingDot` is the built-in *fallback*; every spell selects from the kit above | `beat_interval` |
| `ArrowVolleyCoordinator` (`ui/vfx/coordinator/arrow_volley_coordinator.gd`) | Ranged attacks (`AttackVFX.RANGED_VOLLEY_COORDINATOR`, mounted at commit) | `LightArrow` (oriented, sticks + fades); a typed shot flies its `AmmoType.visual_scene` (`StatusArrow` family), picked per shot off `HitInstance.ammo_type_id`; a volley carrying stacks flies every arrow in its element's `Element.arrow_look` instead | `PresentationTempo.volley_flight_time` — each shot's own `ScheduleEntry.window` carries its airtime; the reveal rides `DamageInstance.arrival_time` |

### The cadence clock (load-bearing)

`MagicBounceCoordinator` runs a **fixed cadence clock**: beat N fires at `t = N * beat_interval` regardless of what any visual is doing. Animations are given a normalized window and render into it; they may NOT gate the next wave. A slow fork of a fork-lightning spell must not hold up the propagation, and several in-flight visuals stacking is the intended look for branchy spells.

- Per-beat emission is `wave_started(hop_index, events_in_wave)`. Tests assert on this signal, not on projectile-finished timing.
- No `await previous-projectile-finished` coupling between waves; `test/unit/vfx/test_magic_bounce_coordinator.gd::test_hung_visual_does_not_delay_subsequent_waves` pins it.
- `launch_to_impact` defaults to slightly less than `beat_interval` so the projectile lands as the beat fires.
- The coordinator waits for all projectiles to drain before `play()` returns, so it does not `queue_free` mid-trail. That is a teardown-safety drain, not a wave gate.

### Three clocks

Impact is pinned to the **beat**, not to launch — each projectile is spawned one lead-in early so it arrives AT the beat:

- **Beat clock**: `wave_started` fires at `lead_in + N * beat_interval` (the ground truth).
- **Travel clock**: the projectile flies origin→target over `lead_in` seconds.
- **Visual clock**: the visual's own windup/linger, free to start before launch and outlive impact. Complex visuals author it in the Animation dock with an Impact marker; lightweight ones use the duck-typed `_on_progress(t)` path.

All three read one authored source. `beat_interval` and `beat_lead_in` live on a `PresentationTempo` resource (`attack/outcome/`), referenced from `SpellDef.tempo` with **one shared default `.tres`**. `MagicBounceCoordinator` exports neither: it reads `outcome.schedule.beat_interval()` / `.lead_in()` off the compiled `OutcomeSchedule`, and its own `tempo` export is a **fallback for a hand-built outcome only**. Retune a spell by editing its `.tres` — never a constant in code, never a coordinator export. The compiler clamps the lead-in to the interval: a longer one would launch wave N+1 before wave N landed. The player-facing **rate** (`GameSettings.combat_time_scale`) is a separate multiplier folded in after every shape term; it is per-peer and may legally differ between two machines.

### The mutation clock

`OutcomeApplier` lands each hit at its own `HitInstance.arrival_time`, so the world changes on a clock the coordinator does not own: **`arrival_time` is "when the hit lands", absolutely, not "which wave it belongs to".** The resolver records only the hop **ordinal**; `OutcomeSchedule.compile` is the sole writer of seconds, and the coordinator reads the schedule it wrote, so the picture and the model cannot disagree.

The lead-in exists so damage number, HP bar and node tint move when the projectile arrives, not a bolt-flight earlier (most visibly on the seed). **Seconds are presentation; ORDER is structure**: landing order and `CritRoll`'s seeded stream key off `HitInstance.schedule_index`, never off `arrival_time`, which is tempo-dependent and so per-peer. Sorting on the float is a desync that reports a green suite; `test_outcome_schedule.gd` scans for it.

### Verb → path and visual

Each `PropagationEvent.Verb` resolves to its own path and visual, through per-verb `@export` slots on the coordinator:

| Verb | Path export | Visual export | Default path shape |
|---|---|---|---|
| `JUMP` (seed) | `jump_path` | `jump_visual` | BezierArc (ignores edges) |
| `EDGE` (along edge) | `edge_path` | `edge_visual` | LinearPath (straight lerp) |
| `SELF_LOOP` | `self_loop_path` | `self_loop_visual` | SelfLoopPath (cubic teardrop) |
| `CANCEL` | (none — no projectile) | `cancel_visual` | CancelDissipate (in-place pop) |

Unset per-verb slots fall back to `projectile_path` / `visual_scene`, then to built-in defaults (`BezierArcPath` / `GlowingDot`). Three further visual slots sit beside them: `ring_visual` (once per event whose `closed_ring` is non-empty), `draw_streak_visual` (the neighbour streaks into the caster during the wind-up) and `aim_streak_visual` (the hitscan line of an aimed cast, before beat 0; null = none).

### CANCEL dissipate

A `CANCEL` event spawns a one-shot dissolve at `ev.target`; the default is `CancelDissipate` (`ui/vfx/projectile/visual/cancel_dissipate.tscn`): spawned in place, scales up and fades over `duration` (0.35 s), emits `finished`, then `queue_free`s. Override via `cancel_visual`; `null` disables it.

### The visual contract (duck-typed)

Spawned by `Projectile`. Inbound methods (any subset, all optional): `_on_launch()` once after the delay clears; `_on_progress(t)` each frame, `t ∈ [0, 1]`; `_on_arrival()` once at impact. Outbound: the `finished` signal — "I'm fully drained, safe to free"; missing, `Projectile.linger_seconds` is the fallback.

Tint hook: `ArrowVolleyCoordinator` stamps `tint: Color` on the visual right after `proj.launch()` (when `_visual` is already a child), as `MagicBounceCoordinator` does; visuals without a `tint` field ignore it. Pinned by `test/unit/vfx/test_caster_tint_stamp.gd`.

### The coordinator reads `outcome.timeline`, not `outcome.hits`

`MagicBounceCoordinator` walks `AttackOutcome.timeline: Array[PropagationEvent]` grouped by `beat`. Each event carries a movement `verb`, its `origin`/`target` nodes, and `hits: Array[HitInstance]` (shared refs into `outcome.hits`; empty for `CANCEL` and zero-damage landings). Crit tier lives on each hit; read `event.max_crit_tier()` for the per-event emphasis value.

The guard is `timeline.is_empty()`, not `hits.is_empty()`: a pure-utility spell (`power` 0) produces events with no hits and must still render its path.

`outcome.hits` is the universal flat list every attack type appends to; the timeline is **additive spell structure over the same `HitInstance` objects**. Branch per-hit on `HitInstance.kind` (`DAMAGE`/`HEAL`) to route the reveal — `_show_presentation` in the coordinator is the reference. The verb table and rationale are in [spell-propagation.md](spell-propagation.md).

## The ease knob on `ProjectilePath`

Every path carries `ease_curve` (a named enum: `LINEAR`/`IN`/`OUT`/`IN_OUT`/
`OUT_IN`) plus `ease_strength` (0..1). `Projectile` feeds a strictly **linear**
`t` — it is a clock and has no business deciding pacing — so per-spell motion
personality had nowhere to live except a bespoke subclass. Each path now runs
its incoming `t` through `eased()` as its first line.

**It remaps time, not shape.** `eased(0) == 0`, `eased(1) == 1`, monotonic — so
a path's endpoints are untouched and the coordinator's impact-on-the-beat
alignment survives any curve. `LINEAR` (the default) and strength 0 are the
exact identity, which is why adding the knob moved nothing already shipped.
Pinned in `test/unit/vfx/test_projectile_paths.gd`.

`JitterPath`'s randomness is **unseeded on purpose**, and its class docs say so
at length so a future reader does not "fix" it. No peer reproduces a
projectile's wiggle — it is not a result, nothing downstream reads it, and two
machines drawing two different squiggles between the same two nodes is not a
desync. So `.claude/rules/multiplayer-sync.md`'s unseeded-roll prohibition does
not reach it. Once resolved the seed is fixed, so `evaluate` stays a pure
function of `t` and a shared path resource cannot drift between two visuals.

## Design decisions (settled — do not re-open)

- **Identity is motion and heat, never hue** (#663 D3). Do not add colours to
  tell two spells apart; change the silhouette, the trail, the size ramp, the
  path.
- **The baseline body is the caster's identity tint**, stamped by the
  coordinator after `proj.launch()` — the same stamp `ArrowVolleyCoordinator`
  makes on `LightArrow`. `GlowingDot`'s gold default is in the reserved band and
  does not carry forward.
- **`GlowingDot` is not deleted.** It has non-spell callers; `BoltBody`
  supersedes it *for spell use* only. Retiring it is separate cleanup.
- **`_on_context(entry)` takes a `Variant`**, not a `ScheduleEntry`. The visual
  contract is duck-typed ("any subset, all optional"), and a visual should keep
  working when a coordinator hands it a shape it does not read. `VfxContext`
  (`ui/vfx/projectile/visual/vfx_context.gd`) is the one careful accessor for
  those reads, so there is not a defensive `if field in obj` at every call site.
  A visual that genuinely needs a field may tighten its own parameter type once
  #543 has landed.

## Why `EdgeEnergize` paints on top rather than riding the edge MultiMesh

The tempting route — stash energize state in a spare `INSTANCE_CUSTOM` channel
of `graph/edge_mesh.gdshader` — **is not available**, and this is worth writing
down because it looks free:

- All 8 per-instance floats are spoken for. `COLOR.rgb` is endpoint-A colour
  with the HDR lift baked in, `COLOR.a` is the shared alpha,
  `INSTANCE_CUSTOM.rgb` is endpoint-B colour, and `INSTANCE_CUSTOM.a` is a
  **three-digit packed field** (vis state + 10x self-loop + 100x clamp code)
  whose constants are mirrored in lockstep across `graph/edge.gd` and the
  shader — and which has already produced one decode-order bug.
- Taking it would make the VFX layer a **third writer** into a buffer
  `Graph`/`Edge` own under a strict two-writer discipline.
- It would need interrupt-restore semantics: a cast cut short by teardown
  (`BeatClock.drain()` inside `_exit_tree`) would leave edges stuck energized.
  That is the exact stuck-state bug class the presentation-clock arc spent five
  issues killing.

Paint-on-top is self-cleaning: the overlay frees itself and the edge was never
touched. `test/unit/vfx/test_edge_energize.gd` pins it at the source level,
because by the time the symptom shows up (a stuck-energized edge after a
teardown) no unit test would catch it.

Two further properties worth not breaking:

- **Width has no CPU mirror.** The shader reads the same
  `global uniform float edge_camera_zoom` that `graph/edge_mesh.gdshader` reads
  (pushed by `GraphCamera` on every zoom step), and `EdgeEnergize._sync_width()`
  pushes the *edge material's own* authored `width` onto the shared overlay
  material once at load. Retune the edge and the overlay follows.
- **The front's heat is expressed in EV stops**, and the shader does the lift in
  linear space through the exact sRGB transfer pair — so "one stop" means the
  same thing there that it means to `ui/theme/emissive.gd`. Resting tier is
  `VALUE` (a lit edge already carries a baked `VALUE` lift, and
  additive-on-lifted goes white fast); only the moving front reaches `ALERT`.
  See [hdr-color.md](hdr-color.md).

**Nothing in the kit reads the vision field.** It draws over `FogOverlay`, the
way `GlowingDot` bolts already do and the way `AllocationVFX` z-promotes to
`ZLayers.SPELL_VFX` to do — the whole layer is fog-oblivious, and that is the
rule rather than an omission
([ADR 0007](../adr/0007-spell-vfx-is-fog-oblivious.md)). Fog-awareness is a
one-line upgrade whenever fog-gating arrives — `#include`
`ui/vision_field.gdshaderinc` and multiply alpha by `vision_field_dim(world_pos)`,
the reader role #413 designed that file for.

## Tuning knobs, and where they live

The named constants an owner is most likely to want to move:

| Knob | Home | What it does |
|---|---|---|
| `front_gain_stops` (default 1.0) | `ui/vfx/projectile/visual/edge_energize_material.tres` | EV stops the moving front sits above the body. 1.0 = the VALUE→ALERT step. |
| `width_scale` (1.6) | same | How much wider than the edge the overlay sits. |
| `tail_level` (0.45) | same | Body brightness at the trailing end. |
| `front_width` (0.28) | same | Fraction of the quad the hot front occupies. |
| `linger_seconds` (2.5) | `edge_energize.tscn` / per-spell override | The burn-in fade — **and the thing that sets peak overlay count**, via `EdgeEnergize.max_live_overlays(linger, beat)`. Read #663's load table before raising it. |
| `head_size`, `trail_length`, `hop_scale_start/end` | the five `bolt_*.tscn` configs | Per-config silhouette and the #663 D3 size ramp. `head_size` is also the ONLY cross-spell loudness lever — see the magnitude section above for why nothing derives it. |
| `trail_alpha_head` (0.7) / `trail_alpha_tail` (0.05) | the `bolt_*.tscn` configs | Trail alpha ramp. Lifting the tail is what turns the segments past `_TAPER_SPAN` into a *flurry* (several arcs of comparable weight) rather than a fade. |
| `stretch_along_velocity` (0.0) | the `bolt_*.tscn` configs | Squash-and-stretch along travel — the disc-to-arc knob. Needs a stable facing; on a jagged path pair it with `facing_smoothing_seconds`. |
| `magnitude_influence` (0.0) | the `bolt_*.tscn` configs | Opt-in per-landing sizing. See above. |
| `facing_smoothing_seconds` (0.0) | `MagicBounceCoordinator`, forwarded to every `Projectile` | Low-passes `face_velocity`. `JitterPath`'s hard corners throw the snapped facing ~24 degrees off the travel line for one frame at each noise boundary — invisible on a symmetric disc, a wobble on a stretched one. 0.0 snaps, as before. |
| `radius`, `expand_radius`, `thickness`, `squash` | `impact_ring.tscn` / `impact_ring_absorb.tscn` | Ring geometry. |
| `visit_ramp_visits` (0 = off), `visit_expand_radius_end`, `visit_emissive_tier_end` | `impact_ring_reverberate.tscn` (3.0 / 48.0 / `ALERT`) | The `visit_index` ramp. Start values are the scene's own `expand_radius` / `emissive_tier`. Tentative, easy to change. |
| the `0.12` convergence widening coefficient | `ui/vfx/projectile/visual/impact_ring.gd` `_on_context` | How much each extra converging predecessor widens the ring. In code rather than on the scene, because it is a *rate*, not a per-config silhouette — Resonator is the only spell that will exercise it. |

Emissive values are **never** hand-picked floats: everything routes through
`Emissive.at` / `.tint` / `.tint_peak` with a named tier.

## Projectile visual contract and per-unit notes

`Projectile` is a single projectile-shaped VFX element: pure kinematics + visual
delegation, no game-state references. A `VFXCoordinator` spawns and configures it and
wires `arrived` to whatever mutation the action needs. Two axes: `path` (how it moves —
a `ProjectilePath`) and `visual_scene` (what it looks like — any `PackedScene`,
instantiated as a child so its transform rides along).

**Visual scene hooks (duck-typed).**

- inbound: `_on_launch()` once when flight begins (post-delay); `_on_progress(t)` each
  frame, t in [0, 1]; `_on_arrival()` once on impact, before the linger / free;
  `_on_crit(tier)` immediately after `_on_launch` when `crit_tier` > 0;
  `_on_context(entry)` once, at instantiation and therefore BEFORE `_on_launch`, with
  this projectile's `ScheduleEntry` (beat fraction, normalized magnitude, convergence
  count, visit index, terminal flag, its own launch/arrive window); skipped when no
  coordinator supplied one.
- outbound: `finished` — the visual says "fully done draining", so the projectile (and
  the `BattleSystem` await chain it feeds) waits on the actual fade-out instead of a
  fixed linger.

Any subset is fine; missing inbound methods are skipped, and a missing `finished`
signal falls back to `linger_seconds`.

### BoltBody

The workhorse body: one additive sprite quad plus an optional 0-4 segment micro-trail,
all drawing from ONE shared texture (`bolt_head_texture.tres`) and ONE shared
`CanvasItemMaterial` (`bolt_additive_material.tres`).

**The batching contract is the whole design.** Batching breaks on a different texture
*or* material (`docs/domain/rendering-performance.md`), and Resonator peaks at ~30-60
simultaneous bolts. Every instance shares those two resources and all per-instance
variation rides `scale`, `rotation` and `modulate`. Never give one instance its own
`ShaderMaterial`; that turns ~60 batched quads into ~60 draw calls.

Identity is **motion and heat, never hue**: the five shipped configs differ by
silhouette, trail and size-ramp, and the body colour is the **caster's** identity tint
stamped by the coordinator (the same `tint` precedent as `ArrowVolleyCoordinator` on
`LightArrow`). `GlowingDot`'s reserved-gold default does not carry forward; `GlowingDot`
is NOT deleted — it still has non-spell callers.

Five inherited configs ship beside the scene: `bolt_small` (Spark), `bolt_blunt`
(Bruiser), `bolt_streak` (Leafblower), `bolt_packet` (Reverberator/Resonator),
`bolt_soft` (Healing Beam).

### CycloneRingFlash

Cyclone's closing gesture: the ring the storm just closed, lit AS a ring. One front
runs the whole loop in the walk's own rotation over a fixed `lap_seconds`, and each
edge lingers and fades from its own completion.

**A composition of kit primitives, not a new primitive.** N `EdgeEnergize` children on
the N ring edges, all on `EdgeEnergize.SHARED_MATERIAL` — one batch, with paint-on-top /
width-tracks-zoom / fog-oblivious inherited. No new shader, no per-instance uniform.
`ResonatorEdgeVisual` is the precedent for a spell-specific composition deliberately
NOT catalogued; the API is a plain polyline of node positions with nothing
Cyclone-specific in it.

**One lap, whatever the ring's length** (owner, 2026-09-03). A 3-ring and a 20-ring both
take `lap_seconds`; per-edge speed would give a 20-ring a ~7-beat gesture that stacks
with the next closure. Simultaneous flash of all N was rejected — it loses the "it
circulates" read, and Cyclone's identity is motion.

**Stateless, once per event.** Uncapped revisits mean a triangle can close every beat;
each closing landing re-runs the lap, which reads as a continuously spinning ring.
Nothing remembers a ring across events — that would be the parallel view store
`.claude/rules/presentation-clock.md` forbids, and escalation-on-repeat would have to be
resolver-stamped. Simultaneous closures stack on purpose; a shared edge simply adds up.

**The concurrency bound is linger**, the `EdgeEnergize` precedent:
`ring_size * EdgeEnergize.max_live_overlays(lap_seconds + linger, beat)`.

### EdgeEnergize

An animated travelling front of light laid ALONG a real edge, drawn as an overlay quad.
Trail Blazer's fuse and Resonator's converging waves are built on it.

**Paint-on-top. It never touches `Edge`, `Graph` or the edge MultiMesh** (the reasoning
lives in `edge_energize.gdshader`'s header). The overlay frees itself and the edge was
never written to, so a cast cut short by teardown cannot leave an edge stuck energized.

**One material, one texture, for every overlay alive.** At Resonator's ~60 that is one
batch — and the only thing that keeps it true is that per-instance animation rides
**transform and `modulate` only**. The ignition front is the quad's x-scale
(`set_front`); intensity is `modulate` through `Emissive` tiers. Animating a per-overlay
shader UNIFORM duplicates the material and the batch is gone
(`test/unit/vfx/test_edge_energize.gd` pins this).

**Width tracks the edge, with no CPU mirror.** The shader reads the same
`edge_camera_zoom` global `graph/edge_mesh.gdshader` reads (pushed by `GraphCamera` on
every zoom step), and `_sync_width` pushes the edge material's own `width` onto the
shared overlay material once at load. No per-frame sync can drift.

**Fog-oblivious** (owner call 2026-08-30), matching every existing spell visual — see the
shader header for the one-line upgrade whenever fog-gating arrives.

**Concurrency is bounded by LINGER, not hop count.** Trail Blazer's `max_hops` is `inf`,
so N is unbounded. What caps live overlays is `max_live_overlays` — at the shipped 2.5 s
linger over 0.4 s beats that is 7, whatever the path length.

**Opt-in needs no new knob.** The coordinator's per-verb `edge_visual` slot already
expresses it; a bool on the def or the tempo resource would be a second opt-in channel.

# Click grammar — left pushes, right pops

The one input grammar allocation, targeting and every armed verb share. The
mechanism lives in `systems/player_input_controller.gd`, `systems/armed/armed_stack.gd`,
the `ArmedMode` base (`systems/armed_mode.gd`) and the `systems/armed/*_mode.gd`
levels; this doc is the grammar they implement. Decision: ADR 0034.

## The rule

**Left-click pushes forward. Right-click pops exactly one level off a state
stack and ignores which node was clicked** — it behaves like Backspace, not
like a click on a thing. Esc is the same pop.

```
idle / Manage                   (nothing armed)
  ↓ left-click a tray verb / a mode-eligible node
mode armed, no origin           (e.g. Melee selected, no pivot yet)
  ↓ left-click an origin-eligible node
origin set, selecting targets   (pivot locked, picking members/target)
```

- **Left-click** arms a mode, sets the origin, or resolves a target / toggles
  a blade member — whatever the current level expects.
- **Right-click** from "origin set" clears the origin **and everything built
  on it** (blade members, target) in one step, back to "mode armed, no
  origin". A second right-click exits the mode to idle. **Two pops
  from a set origin or target to idle**, and one more for each level open on
  top of it (a temp-upgrade card, a node menu, the spell picker, a socket's
  wheel): three with a wheel over a target, four in Melee with the wheel over
  an armed card. There is no flat "cancel everything" shortcut.
- **Re-pivoting is pop-then-push**: right-click clears the pivot, left-click
  sets the new one. Right-click never re-pivots, so one button never means two
  things depending on the node under it.
- **A scroll on an element socket** pushes and pops nothing: it steps the
  points in the socket.
- **Nothing armed**: right-click toggles the pin of the hovered node instead
  (a no-op over empty space).

## Self-targeting falls through to a pop

Left-clicking the armed origin again runs the mode's ordinary target check. A
legal target resolves normally; an illegal one **pops, silently** — no
`shake_denied`, since it is the expected "never mind", not an error.

**Melee is the exception: a picked node opens its menu.** At `BladeMode`, a
left-click on the pivot or a member pushes `BladeNodeMenuMode` (the HUD's
`BladeNodeMenu`, a `CardFan` around that node) instead of popping or
toggling; an unpicked node still toggles in. The menu's hub sits under the
cursor and replays the old click — on the pivot it pops Blade (clearing the
pivot), on a member it drops the member — so a double-click un-picks with no
timer. Its cards are the temp kinds placeable on that node now; a pick toggles
that kind there through `request_temp_upgrade_at(node, scene)` and pops the
menu, arming nothing. Right-click / Esc pops the menu back to Blade; a
left-click elsewhere pops it and falls through. An armed `TempUpgradeMode`
sits above Blade and takes the click first, so no menu opens while a card is
armed. The pivot click is still consumed at Blade, so the `MeleeMode` below
never re-arms it. Owner, 2026-10-17 (#1682).

## The stack, in pop order

`ArmedStack.branch()` is the active root-to-leaf path of a statechart: a real
push/pop stack, seat-local, never synced. `ManageMode` is the unpoppable root
(its native click is allocate, so the Allocate card is active iff the stack
is at root); every other level is pushed on it. `pop_top()` pops the top;
`pop(mode)` pops that level and everything above it ("pop me" — `StakeMode`
pops itself when its command lands). Arming a top-level mode while another
is up switches: pop to root, then push. Mid-swing the stack is frozen — a pop
is refused until the launch releases the attack level.

**The plan owns *which node*; the stack owns *what the next click means*.**
A step level (`BladeMode`, `TargetMode`) holds a typed reference to the arm
under it and moves on events, never by watching the plan: this player's
`BattleSystem.attack_launched` and the RESET button's
`BattleSystem.plan_reset` pop it, `TargetMode` also pops on a
`selected_spell_changed` that dropped the target, and a successful
`reform_blade` pushes Blade. After a launch the arm itself stays: a launch
in its mode by this seat's player is the arm's own, and the release
(`BattleSystem.in_flight_plan_changed` with null) resets the launched plan and
mints a fresh, empty one, so `[Manage, Melee]` stands. The match is by attacker
and mode, never by plan object: a LAN client's own launch comes back as a plan
rebuilt from the wire. The pools were paid at the launch, so the fresh cast is
re-fitted to what is left.

| Level | Sits on | Armed while | Pop clears |
|---|---|---|---|
| `MassActionMode` | whatever is top | a distant-allocate / would-island-deallocate click awaits confirmation | the pending request |
| `SpellPickMode` | `MagicMode` / `TargetMode` | the spell picker is open | nothing on the plan |
| `InfusionPickMode` | `MagicMode` / `RangedMode` / `TargetMode` / `BladeMode` / `TempUpgradeMode` | an infusion or element socket's wheel is open | nothing on the plan |
| `BladeNodeMenuMode` | `BladeMode` | a picked node's menu (un-pick + placeable temps) is open | nothing on the plan |
| `TempUpgradeMode` | `BladeMode` | a temp-upgrade card (Clamp, Spikes…) is armed — only ever with a blade up (owner, 2026-09-30) | just the arm — never the pivot/members under it |
| `BladeMode` | `MeleeMode` | a pivot is set | the pivot and every member |
| `TargetMode` | `RangedMode` / `MagicMode` / `ScoutMode` | a target is set | the target (magic: and its auto-picked caster) |
| `MeleeMode` / `RangedMode` / `MagicMode` / `ScoutMode` | `ManageMode` | that attack is armed (`arm_attack(mode)`; Scout by `arm_scout()`, refused with no scout arrow) | the plan itself (`cancel_attack`) |
| `CoreMoveMode` | `ManageMode` | core-move targeting has a source | the source |
| `StakeMode` / `ExtractMode` / `DeallocateMode` | `ManageMode` | that card is armed (Allocate is not a level) | the verb |

The viewport armed-mode glow reads the same branch **base-first** — the base
of the stack decides the colour while the badge and the pop read the top.
Opposite ends, on purpose.

## Per-mode shape

| Mode | Origin (left-click) | Leaf (left-click) | Pop clears |
|---|---|---|---|
| Melee | pivot (an owned node) | blade members, toggled, cap `blade_size` | pivot + all members |
| Melee, a picked node | *(its menu: un-pick at the hub, a card places that temp there)* | — | the menu only |
| Melee + temp upgrade | *(the card, armed from the command tray)* | a blade member; the arm stays set for repeat placement | the arm only |
| Ranged | *(none — firing positions are derived)* | the target, retargeted directly: a visible hostile | the target |
| Scout | *(none — firing positions are derived)* | the target, retargeted directly: any seen or sensed node in reach, whoever owns it. Sensed outlines take the click only while Scout is armed and the quiver holds a scout arrow (`VisionSystem.pick_sensed`) | the target |
| Magic | *(none — the cast-from node is auto-picked from the spell's reach union)* | the spell target, directly | source + target |

Ranged and Magic are two-level: their only step is the **target**, since a
null source is their resting state. Magic's spell picker, `SpellPickMode`, is a leaf
over either: the first arm with no sticky spell opens it, the spell button
toggles it, and a pick, a hotkey spell, a launch or a pop closes it; a graph
click closes it and goes through to the level below (target or retarget). See `MagicAttackPlan` and
`SpellTargetUnion` for the source pick.

## Core-move

Two doors arm it with the player's own core as the source: left-clicking the
core, or the **Move Core** tray card. It has no "armed, no origin" level — the
source is always the core. Then:

- left-click an owned node → commit the move along the owned path, clear;
- left-click the core again → cancel (a dedicated branch, not the generic
  self-target pop);
- left-click an unowned / enemy node → cancel **and fall through**, so the same
  click still allocates.

Dragging from the core is the same state machine, accelerated. The routing is
`CoreMoveMode.handle_left_click`.

## Where it lives

- `systems/armed/` — one class per level; `AttackArmMode` and
  `AttackStepMode` are the attack arms' and steps' shared bases. The plans
  carry only domain verbs (`set_pivot` / `clear_pivot` / `toggle_member`,
  `set_target`), no click grammar.
- `PlayerInputController._unhandled_input` — right-click is global, not a
  per-node signal; `pop_armed_level` pops the top level (`false` at root
  falls through to pin-toggle / the pause menu).
- `docs/domain/attack_plan_system.md` — the attack-plan architecture this
  grammar rides on.

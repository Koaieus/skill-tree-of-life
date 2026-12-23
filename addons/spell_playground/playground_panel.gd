## Bottom-panel preview harness for spells. Holds a small isolated world — a
## caster with a four-node territory wired into a defender's sixteen — plus a
## control strip (Cast + status + read-only spell summary).
##
## The spell itself lives wherever the user is editing it — this panel keeps a
## live reference and re-reads its exports on every Cast, so the inspector is the
## single source of truth.
##
## [b]The cast goes through the real systems (#536/#545).[/b] The panel mounts
## `sandbox_world.gd` — the anti-drift scaffold every played sandbox uses — arms
## a [MagicAttackPlan] with the same two left-clicks the click grammar routes in
## game, and calls [method BattleSystem.launch_attack]. That is what makes the
## preview an execution rather than a lookalike: the compute half resolves on a
## [method CombatWorld.shadow] and captures an [AttackRecord], the apply half
## rebuilds it and lands it on the live world through [OutcomeApplier] on a real
## [BeatClock], and the coordinator that draws it is a pure observer.
##
## It did NOT used to. The panel called [method SpellResolver.resolve] and played
## the coordinator itself, which was correct until "shadow always" landed: that
## call now mints a throwaway shadow, lands the whole cast on it and frees it, so
## the panel spent a release resolving spells perfectly and mutating nothing.
## Reproducing the two halves here would have been a second copy of
## [method BattleSystem.apply_launch_command]; mounting the system that owns them
## is the version that cannot drift.
@tool
extends PanelContainer
## Emitted when the panel wants the host to discard and re-instantiate it
## (#144) — e.g. a stuck `_casting` lock or a launch that never returned, which
## Reset (a board re-arm) can't clear.
signal reload_requested

const _SANDBOX_WORLD: Script = preload("res://scenes/dev/sandbox_world.gd")

const _SELECTED_TINT: Color = Color(1.0, 0.7, 0.7, 1.0)
const _UNSELECTED_TINT: Color = Color(1.0, 1.0, 1.0, 1.0)
## Padding, in authored world units, around the node bounding box the viewport
## fits to.
const _WORLD_PADDING: float = 30.0

## Re-established on every [method _arm_board] so a cast always starts from the
## same board rather than from whatever the last one left behind — the same
## contract `scenes/dev/outcome_playground_world.gd` states for its `arm()`.
## Skill points have to cover all twenty authored claims.
const SKILL_POINTS: float = 60.0
const ACTION_POINTS: float = 6.0

## `% increased cast_range_distance` granted to the cast-from node, folded over
## the spell's authored `max_distance` by [SpellRangeRules]. The playground
## exists to fire a spell at an arbitrary seed, and the real targeting gate is
## what decides whether a seed is legal — so the reach is bought with a stat
## rather than bypassed. Every other targeting rule (hostile-only, min_degree
## at the source) still applies and still reports itself in the status line.
##
## Euclidean-only — [HopRangeFinder] reads `cast_range_hops`, so a hop-ranged
## spell's reach is bought with [constant CASTER_SPELL_HOPS_BONUS] instead.
## Kept large regardless: a euclidean spell's `max_distance` is scene pixels,
## and +900% still clears the playground world comfortably.
const CASTER_SPELL_RANGE_BONUS: float = 900.0

## Flat `cast_range_hops` bonus granted to the cast-from node, added onto
## [HopRangeFinder]'s `max_hops` — see [method HopRangeFinder.effective_max_hops].
## Spark's authored reach is 3 hops; the playground's non-starter half (16
## nodes) has a diameter well under 50, so +50 turns any hop-ranged spell's
## reach into "past this graph's diameter" the same way
## [constant CASTER_SPELL_RANGE_BONUS] used to via the old shared multiplier.
const CASTER_SPELL_HOPS_BONUS: int = 50

## Seconds of dead air between one looped cast finishing and the next Reset.
## Short enough that the world is rarely empty — the whole point of Loop is that
## a projectile is on screen while you drag a slider — but not zero, so the
## impact rings and the post-arrival fade get their beat before the board snaps
## back underneath them.
const LOOP_GAP_SECONDS: float = 0.35

@onready var cast_button: Button = %CastButton
@onready var loop_button: CheckButton = %LoopButton
@onready var reset_button: Button = %ResetButton
@onready var reload_button: Button = %ReloadButton
@onready var end_turn_button: Button = %EndTurnButton
@onready var status_label: Label = %StatusLabel
@onready var values_label: RichTextLabel = %ValuesLabel
@onready var world: SubViewport = %World
@onready var background: ColorRect = %Background
@onready var graph: Graph = %Graph
@onready var caster_entity: Entity = %CasterEntity
@onready var defender_entity: Entity = %DefenderEntity
## The cast-from node, and the caster's core.
@onready var caster_node: SkillNode = %C_hub
@onready var spell_list: OptionButton = %SpellList
@onready var browse_button: Button = %BrowseButton
@onready var spell_damage_slider: HSlider = %SpellDamageSlider
@onready var spell_damage_label: Label = %SpellDamageLabel
@onready var node_health_slider: HSlider = %NodeHealthSlider
@onready var node_health_label: Label = %NodeHealthLabel
@onready var infusion_sockets: InfusionSockets = %InfusionSockets
@onready var aspect_slots_row: AspectSlotsRow = %AspectSlotsRow
@onready var infusion_slots_box: SpinBox = %InfusionSlotsBox
@onready var load_label: Label = %LoadLabel
@onready var _world_container: SubViewportContainer = $HBox/WorldContainer
## The real hover tooltip (EFFECTS + NODE STATS) over the world (test hook).
@onready var tooltip_mount: SandboxTooltipFanMount = %TooltipFanMount

var _spell: SpellDef = null
## The SET modifier behind the slots spin box, mutated in place.
var _infusion_slots_set: StatModifier = null
## One SET per rostered aspect's `<concept>_aspect`, keyed by stat id: the
## [AspectSlotsRow] amount when slotted, 0 otherwise.
var _aspect_sets: Dictionary[StringName, StatModifier] = {}
var _watched_plan: MagicAttackPlan = null
var _selected_target: SkillNode = null
## True from Cast until the launch returns. A re-arm (or a second cast) inside
## that window would interleave with a mutation loop still walking its beats, so
## both buttons are gated on it rather than trying to cancel one in flight.
var _casting: bool = false
## Guards the [method _run_loop] driver against a second copy of itself. The
## toggle can be flipped off and back on inside [constant LOOP_GAP_SECONDS], and
## two drivers racing would double the cast rate and never settle.
var _looping: bool = false
## Populated from attack/spell/defs/ — every .tres SpellDef in the directory.
var _listed_spells: Array[SpellDef] = []

## The systems this panel drives, and the pieces of them it talks to.
var _systems: Node = null
var _alloc: AllocationSystem = null
var _battle: BattleSystem = null

## Scene-authored ownership, captured before anything mutates. A cast can now
## really kill a node and cascade its neighbours out of the defender's territory,
## so `owned_by` is no longer readable off the scene once the first spell lands —
## this is what Reset replays.
## The two SET modifiers the node-HP slider drives — one per entity board. Held
## because the slider MUTATES them (see [method _on_node_health_changed]); they
## are added once and never removed.
var _node_health_sets: Array[StatModifier] = []
var _authored_owners: Dictionary[SkillNode, Entity] = {}
var _authored_cores: Dictionary[Entity, SkillNode] = {}
## Bounding box of the authored node positions; the viewport fits to it.
var _content_rect: Rect2 = Rect2()

## Where the two tuning sliders were last left, carried across a Reload.
##
## Reload discards and rebuilds the WHOLE TAB from its `.tscn`
## ([method SandboxHost.reload_tab]) — that is the point of it, and it is why an
## instance var cannot carry anything: this object does not survive. A static
## does, for as long as the editor keeps the script loaded, which is the right
## lifetime (a script reload is a code change, and starting from the authored
## values then is correct).
##
## Restored under [method Engine.is_editor_hint] only. GUT instantiates this
## panel per test, and a static leaking between tests would have each one start
## from wherever the last one left its slider — while Reload is an editor
## affordance in the first place, so the hint is exactly the right question. The
## WRITES below are unguarded: with the restore gated there is nothing for a
## headless write to leak into.
##
## `NAN` rather than a sentinel number: every real slider value is a legal one,
## so "never touched" has to be un-representable as a value.
static var _remembered_spell_damage: float = NAN
static var _remembered_node_health: float = NAN


func _ready() -> void:
	# Bring-up, before anything reads a board or resolves a spell. `Entity._ready`
	# short-circuits under the editor hint, so in the bottom panel this is the
	# only call that ever runs; headless (GUT) the entity already self-initialized
	# and this is the documented no-op.
	caster_entity.initialize()
	defender_entity.initialize()
	_capture_authored_world()
	_build_systems()
	# Before `_arm_board`, which stamps the spell-damage slider onto the caster's
	# board — restoring after it would arm the board from the authored value and
	# leave the slider disagreeing with the stat until the next Reset.
	_restore_remembered_sliders()
	_arm_board()
	_grant_caster_reach()
	cast_button.pressed.connect(_cast)
	loop_button.toggled.connect(_on_loop_toggled)
	reset_button.pressed.connect(_reset_state)
	reload_button.pressed.connect(reload_requested.emit)
	end_turn_button.pressed.connect(_end_turn)
	spell_damage_slider.value_changed.connect(_on_spell_damage_changed)
	_refresh_spell_damage_label()
	_install_node_health_sets()
	node_health_slider.value_changed.connect(_on_node_health_changed)
	_install_infusion_sets()
	infusion_slots_box.value_changed.connect(_on_infusion_limit_changed)
	aspect_slots_row.changed.connect(_on_aspect_slots_changed)
	world.size_changed.connect(_layout_world)
	_populate_spell_list()
	spell_list.item_selected.connect(_on_spell_list_selected)
	browse_button.pressed.connect(_on_browse_pressed)
	# Deliberately OFF, and this is the one wiring a live tab must not do:
	# the panel hand-routes clicks below because Area2D pickup through an
	# editor-hosted SubViewport is unreliable, and enabling both double-routes
	# whichever pick does land. See docs/domain/sandbox-framework.md.
	world.physics_object_picking = false
	_layout_world()
	# Hit-test clicks on the SubViewportContainer rather than through the
	# SubViewport. The container is 1:1 with the viewport (stretch=true, no
	# camera), so `event.position` is viewport space; `graph.to_local` takes it
	# the rest of the way through the fit transform below.
	_world_container.gui_input.connect(_on_world_gui_input)
	tooltip_mount.mount(world, graph)
	tooltip_mount.attach_motion(_world_container, _pick_node_at)
	# Default seed: the defender's hub. Interior enough that a 3-hop spell fans
	# out through the loop and down the chain, and hostile, so it passes the
	# targeting gate the way a corner of the caster's own territory would not.
	_selected_target = graph.get_node_or_null(^"Nodes/d_hub") as SkillNode
	# No-op until a spell is loaded (there is nothing to aim yet); `load_spell`
	# is what first puts rings on the board.
	_arm_plan()
	_refresh_status()


## The world's topology, ownership and shape are SCENE-AUTHORED — this only
## records what the scene said, so Reset can put it back.
##
## The board is a graph, not a grid, on purpose. A 4×4 cardinal mesh made every
## interior node degree-4 and every rule that reads topology answer the same
## thing everywhere; nothing about it resembled a procgen level. What is authored
## now, and what each part is FOR:
##
##   * `d_chain1..4 → d_tip` — four degree-2 nodes in a row. Trail Blazer's whole
##     mechanic is accumulating through a string of them and detonating at the
##     first junction, and the old grid had no string to walk.
##   * `d_gate` — a cut vertex. Killing it islands `d_limb1` + `d_limb2` (they
##     hold each other up and nothing else), which is what makes the forced
##     dealloc cascade visible here at all.
##   * `d_loop_a/b` and `d_loop_c/d` — two disjoint 3-hop paths from `d_hub` that
##     re-converge on `d_join`. Simultaneous arrival at one node is what the
##     [IncidentReducer] exists for (Resonator), and a mesh where every pair of
##     paths converges everywhere cannot isolate it.
##   * `d_hub` carries a self-loop, and degree 5; `d_entry`, `d_core` and `d_tip`
##     are degree-1 leaves. The board spans degrees 1..5 so `min_degree` gating
##     and degree-reading propagation have something to discriminate.
##   * `d_core` sits behind `d_join`, two leaves away from anything — the
##     defender survives ordinary casts, and killing it is a deliberate act.
##
## The caster's own five nodes are not scenery: [method SpellBook.is_castable]
## measures `min_degree` over the caster's OWNED subgraph, and the deepest spell
## in the catalog wants 4 (Cyclone, #696). `C_hub` has exactly four owned
## neighbours — `C_n`, `C_w`, `C_s`, `C_ne` — so every catalogue spell is
## castable here and none is castable with room to spare.
func _capture_authored_world() -> void:
	for sn in graph.get_skill_nodes():
		if sn.owned_by != null:
			_authored_owners[sn] = sn.owned_by
	for entity in [caster_entity, defender_entity]:
		if entity.core_location != null:
			_authored_cores[entity] = entity.core_location
	_capture_content_rect()


## Mount the real systems. `attack_vfx` is what makes a spell DRAW — without one
## [method BattleSystem._commit]'s magic branch has nothing to hand the
## coordinator to, and the panel would apply a correct cast invisibly. The
## turn manager is required rather than optional: [method
## BattleSystem.build_launch_command] refuses outright with no `current_entity`.
## `highlight` is what makes TARGETING visible — the same [HighlightController]
## + overlays the game runs, painting the origin, every legal target and the
## committed one, plus the spell's reach. The panel used to state its whole
## targeting situation in one word of a status line.
##
## `input` (which brings `commands`): the plan is armed the way the game arms
## it — [method PlayerInputController.arm_attack] pushes a [MagicMode] onto the
## seat's [ArmedStack], which owns the plan, and the [HighlightController]
## paints the targeting rings off that stack. [BattleSystem] holds no plan to
## arm, so a controller-less panel would show no rings at all.
func _build_systems() -> void:
	_systems = _SANDBOX_WORLD.new()
	_systems.name = "Systems"
	add_child(_systems)
	_systems.build(graph, {input = true, attack_vfx = true, highlight = true})
	_alloc = _systems.allocation_system
	_battle = _systems.battle_system
	# Every sandbox tab shares one tree: unscoped, End turn's tick-until-ready
	# would hand the turn to another tab's entities.
	if _systems.turn_manager != null:
		_systems.turn_manager.entity_root = graph
	if _systems.armed_stack != null:
		_systems.armed_stack.attack_plan_changed.connect(_on_stack_plan_changed)


## Restore the authored starting state through the REAL primitives: strip every
## claim, refill, reset both boards, re-allocate what the scene authored, re-seat
## both cores. Idempotent and total — it is the Reset button and it is also
## bring-up, so there is one answer to "what does this board look like".
##
## [method AllocationSystem.register_scene_authored_ownership] is deliberately
## NOT the call here even though the ownership IS scene-authored: it reads
## `owned_by` off the nodes, and after the first cascade the nodes no longer
## carry it. `force_allocate` from the captured map does the same work
## (SP claim, entity modifiers, node effects, the fill) and survives a kill.
##
## [member AllocationVFX.muted] wraps it: the strips below are genuine
## `force_deallocate` calls and would otherwise shatter the whole board on every
## Reset.
func _arm_board() -> void:
	var vfx: AllocationVFX = _systems.allocation_vfx
	if vfx != null:
		vfx.muted = true
	for entity in [caster_entity, defender_entity]:
		_alloc.deallocate_all_owned(entity)
	CombatWorld.live().flush_removals()
	for sn in graph.get_skill_nodes():
		sn.refill(true)
	for entity in [caster_entity, defender_entity]:
		entity.is_dead = false
		entity.core_location = null
		_reset_board(entity)
	for sn in _authored_owners:
		_alloc.force_allocate(_authored_owners[sn], sn)
	for entity in _authored_cores:
		entity.core_location = _authored_cores[entity]
	# The board is fit-scaled into the panel, and a core look's full-viewport
	# composite does not follow that transform — it lands shrunk mid-view, off
	# any node. Both cores stay cores for every rule; only the dressing goes.
	for sn in graph.get_skill_nodes():
		sn.core_presence_visible = false
	if vfx != null:
		vfx.muted = false
	# Whose turn it is is part of the pre-state, not a per-cast step: the plan
	# builder reads it. Never TICKED — adopting the cursor (silent, idempotent
	# across resets) IS the whole of "it is the caster's turn" (the standing
	# sandbox rule).
	if _systems.turn_manager != null:
		_systems.turn_manager.adopt_turn(caster_entity, _systems.turn_manager.turns_taken)
	# The seat plays the caster: the attack level mints its plan for this entity.
	if _systems.input_controller != null:
		_systems.input_controller.player = caster_entity


func _reset_board(entity: Entity) -> void:
	var board: EntityStatBoard = entity.stat_board
	if board == null:
		return
	if board.skill_points != null:
		board.skill_points.wounded = 0
		board.skill_points.staked = 0
		board.skill_points.base_value = SKILL_POINTS
		board.skill_points.set_current(SKILL_POINTS)
	if board.action_points != null:
		board.action_points.base_value = ACTION_POINTS
		board.action_points.current = ACTION_POINTS
	for pool in [board.health, board.deallocation_points]:
		if pool != null:
			pool.restore_to_full()
	_fund_element_pools(entity)
	if board.spell_damage != null:
		board.spell_damage.base_value = spell_damage_slider.value


## Node-local, and applied once — `force_deallocate` revokes granted effects and
## swapped effect-sets, but never a hand-added local modifier, so this survives
## every Reset. Grants both reach stats so the playground covers euclidean-
## and hop-ranged spells alike.
func _grant_caster_reach() -> void:
	var range_mod := StatModifier.new()
	range_mod.stat_id = &"cast_range_distance"
	range_mod.operation = StatModifier.Operation.INCREASE
	range_mod.value = CASTER_SPELL_RANGE_BONUS
	caster_node.add_local_modifier(range_mod)

	var hops_mod := StatModifier.new()
	hops_mod.stat_id = &"cast_range_hops"
	hops_mod.operation = StatModifier.Operation.ADD_BASE
	hops_mod.value = CASTER_SPELL_HOPS_BONUS
	caster_node.add_local_modifier(hops_mod)


## Called by the EditorPlugin whenever a SpellDef becomes the inspected
## object. Tolerates null (e.g. selecting something that isn't a SpellDef
## via something other than the inspector) and rapid re-fires.
func load_spell(spell: SpellDef) -> void:
	if spell == _spell:
		_refresh_status()
		return
	_spell = spell
	_sync_spell_list_selection()
	# Re-arm before the status read: a new spell is new reach and possibly a new
	# ownership filter, so the rings and "is this seed legal" both change.
	_arm_plan()
	_refresh_status()


## Scans attack/spell/defs/ and adds every SpellDef .tres to the dropdown.
## Kept separate from the caster's spellbook: the dropdown is for preview
## selection and should show ALL spells, not just the caster's equipped set.
## The two never disagree at the gate — [method SpellBook.is_castable] asks about
## the SOURCE node's degree, not about membership.
func _populate_spell_list() -> void:
	_listed_spells.clear()
	spell_list.clear()
	spell_list.add_item("Pick a spell…")
	spell_list.set_item_disabled(0, true)
	var dir := DirAccess.open("res://attack/spell/defs/")
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var res := load("res://attack/spell/defs/" + file_name) as SpellDef
			if res != null:
				_listed_spells.append(res)
		file_name = dir.get_next()
	dir.list_dir_end()
	_listed_spells.sort_custom(func(a: SpellDef, b: SpellDef): return a.name < b.name)
	for spell in _listed_spells:
		spell_list.add_item(spell.name if spell.name != "" else spell.resource_path.get_file())
	spell_list.select(0)


func _on_spell_list_selected(index: int) -> void:
	var spell_index := index - 1  # slot 0 is the disabled placeholder
	if spell_index < 0 or spell_index >= _listed_spells.size():
		return
	load_spell(_listed_spells[spell_index])


## Keeps the dropdown showing whichever spell is actually loaded, including
## when it arrived via the Inspector "Open Spell Playground" sync rather than
## a dropdown pick.
func _sync_spell_list_selection() -> void:
	var idx := _listed_spells.find(_spell)
	spell_list.select(idx + 1 if idx >= 0 else 0)


## Reveals attack/spell/defs/ in the editor's FileSystem dock — a shortcut to
## authoring a new SpellDef .tres alongside the existing eight.
func _on_browse_pressed() -> void:
	if not Engine.is_editor_hint():
		return
	var dock := EditorInterface.get_file_system_dock()
	if dock == null:
		return
	var target := "res://attack/spell/defs/"
	if not _listed_spells.is_empty() and _listed_spells[0].resource_path != "":
		target = _listed_spells[0].resource_path
	dock.navigate_to_path(target)


## Called by the EditorPlugin on `property_edited` — the spell reference
## hasn't changed but one of its exports has. Re-render the readout so
## live edits show up without re-clicking the inspector button.
func refresh_from_spell() -> void:
	_refresh_status()


func _on_target_clicked(node: SkillNode) -> void:
	# No targeting gate HERE — the selection is just a seed pick, and an ILLEGAL
	# pick is worth making. The real gate is the plan's; [method _arm_plan] offers
	# it the pick immediately (so the rings answer at click time rather than at
	# Cast) and [method _refresh_status] says so when it declines.
	if node == null:
		return
	_selected_target = node
	_arm_plan()
	_refresh_status()


## Keep a [MagicAttackPlan] armed at [member caster_node] for as long as a spell
## is loaded — not only for the duration of a Cast.
##
## [b]The armed plan IS the targeting visualization.[/b] It is the
## [HighlightProvider] the overlays read (see [method
## MagicAttackPlan.get_node_role]), so an idle panel with no plan paints nothing:
## no origin, no legal targets, no reach. That was this panel's state — the
## targeting rules were fully evaluated at Cast and never shown, so the only way
## to learn a seed was illegal was to be refused by it.
##
## Idempotent, and re-armed after everything that invalidates a plan: a spell
## swap (reach changes), Reset (ownership changes), a cast (the [MagicMode]
## level swaps in a fresh plan once its launched one is released).
##
## Returns the armed plan, or null when there is nothing to arm.
func _arm_plan() -> MagicAttackPlan:
	if _casting or _battle == null or _systems.input_controller == null:
		return null
	var stack: ArmedStack = _systems.armed_stack
	if not is_instance_valid(_spell):
		# No spell, no targeting to show — and a plan armed with a null spell
		# would paint a stale reach. Drop it rather than leave it lying.
		stack.cancel_attack()
		_watch_plan(null)
		return null
	stack.select_spell(_systems.input_controller.player, _spell)
	if stack.attack_plan() == null or stack.attack_mode() != BattleSystem.AttackMode.MAGIC:
		_systems.input_controller.arm_attack(BattleSystem.AttackMode.MAGIC)
	var plan := stack.attack_plan() as MagicAttackPlan
	if plan == null:
		push_warning("Spell Playground: no magic plan to arm")
		_watch_plan(null)
		return null
	_watch_plan(plan)
	plan.reset()
	plan.set_target(caster_node)
	if _selected_target != null:
		plan.set_target(_selected_target)
		# A left-click on the source that the spell won't self-target pops the
		# whole plan (the click grammar's "never mind" — see
		# docs/domain/click-grammar.md). Here the source is fixed furniture, so
		# put it back; the seed simply stays unaccepted.
		if plan.source == null:
			plan.set_target(caster_node)
	# A standing plan keeps the shape and ride it was trimmed to; the pools may
	# have been filled under it since (Reset, a cast's refill, a turn start).
	_systems.armed_stack.restore_fields(plan)
	infusion_sockets.bind(plan, _systems.armed_stack)
	_refresh_load()
	return plan


## A launch's release makes the [MagicMode] level arm a fresh plan frames
## after [method _cast]'s own re-arm found none; adopt it, so the sockets and
## the rings follow it rather than going blank. Deferred: the stack is
## mid-mutation when it emits, and [method _arm_plan] mutates it again.
func _on_stack_plan_changed(plan: AttackPlan) -> void:
	if plan is MagicAttackPlan and plan != _watched_plan:
		_rearm_if_stale.call_deferred()


func _rearm_if_stale() -> void:
	if _casting or not is_inside_tree():
		return
	var plan: AttackPlan = _systems.armed_stack.attack_plan()
	if plan is MagicAttackPlan and plan != _watched_plan:
		_arm_plan()
		_refresh_status()


## Follow [param plan]'s infusion and reprint the load readout. One connection at a time.
func _watch_plan(plan: MagicAttackPlan) -> void:
	if plan == _watched_plan:
		return
	if is_instance_valid(_watched_plan) and _watched_plan.state_changed.is_connected(_on_plan_changed):
		_watched_plan.state_changed.disconnect(_on_plan_changed)
	_watched_plan = plan
	if plan != null:
		plan.state_changed.connect(_on_plan_changed)
	else:
		infusion_sockets.bind(null)
		_refresh_load()


func _on_plan_changed() -> void:
	_refresh_load()


## `Poison 2 · Curse 0` from [method Infusion.load_of] for the armed plan —
## the spell's [AspectIntake] rows and the strip's
## points, readable without launching the game.
func _refresh_load() -> void:
	var plan := _watched_plan
	if not is_instance_valid(plan) or plan.spell == null:
		load_label.text = ""
		return
	var counts := plan.infusion.load_of(plan.spell)
	var parts: PackedStringArray = []
	for id in counts:
		parts.append("%s %d" % [String(id).capitalize(), counts[id]])
	load_label.text = "Load: " + (" · ".join(parts) if not parts.is_empty() else "none")


## SET modifiers on the caster's board — the slots / points the spin boxes drive
## and one `<concept>_aspect` per rostered aspect, driven by the
## [AspectSlotsRow] — so the infusion sockets have something to spend, and a wheel
## wedge for exactly the slotted aspects. Same mechanism as [method _install_node_health_sets].
func _install_infusion_sets() -> void:
	var board: EntityStatBoard = caster_entity.stat_board
	if board == null:
		return
	_infusion_slots_set = _add_set(board, &"infusion_slots", infusion_slots_box.value)
	for aspect in AspectRoster.shared().aspects:
		if aspect != null and aspect.stat != null:
			_aspect_sets[aspect.stat.id] = _add_set(board, aspect.stat.id, 0.0)
	_apply_aspect_slots()


func _add_set(board: EntityStatBoard, stat_id: StringName, value: float) -> StatModifier:
	var mod := StatModifier.new()
	mod.stat_id = stat_id
	mod.operation = StatModifier.Operation.SET
	mod.value = value
	board.add_modifier(mod)
	return mod


func _on_infusion_limit_changed(_value: float) -> void:
	if _infusion_slots_set != null:
		_infusion_slots_set.value = infusion_slots_box.value
	if is_instance_valid(_watched_plan):
		_watched_plan.state_changed.emit()


func _on_aspect_slots_changed() -> void:
	_apply_aspect_slots()
	if is_instance_valid(_watched_plan):
		_watched_plan.state_changed.emit()


func _apply_aspect_slots() -> void:
	var granted := aspect_slots_row.slotted()
	for id in _aspect_sets:
		_aspect_sets[id].value = granted.get(id, 0)


func _on_world_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var hit := _pick_node_at(mb.position)
	if hit != null:
		_on_target_clicked(hit)
		# Container handles the click; don't let it leak back into the editor.
		_world_container.accept_event()


## Find the topmost skill node whose disc covers `viewport_pos`. The graph is
## SCALED to fit the panel (see [method _layout_world]), so the position has to
## come back through its transform before it can be compared against a radius
## authored in world units.
func _pick_node_at(viewport_pos: Vector2) -> SkillNode:
	var local := graph.to_local(viewport_pos)
	var best: SkillNode = null
	var best_d2: float = INF
	for sn in graph.get_skill_nodes():
		if sn == null:
			continue
		var d2 := local.distance_squared_to(sn.position)
		var r := sn.radius
		if d2 <= r * r and d2 < best_d2:
			best = sn
			best_d2 = d2
	return best


func _refresh_status() -> void:
	# The tint marks the RAW pick, which the highlight rings deliberately can't:
	# they show the plan's state, and a pick the gate refused never reaches it.
	for sn in graph.get_skill_nodes():
		sn.modulate = _SELECTED_TINT if sn == _selected_target else _UNSELECTED_TINT
	if not is_instance_valid(_spell):
		_spell = null
		status_label.text = "No spell loaded — select a SpellDef in the inspector to sync it here."
		values_label.text = ""
		cast_button.disabled = true
		return
	var target_name: String = _selected_target.name if _selected_target != null else "—"
	status_label.text = "%s · seed → %s" % [_spell.name, target_name]
	# The gate already answered — say so now rather than at Cast. WHICH rule
	# refused (owner, reach, source degree) is deliberately not re-derived here:
	# that would be a second copy of the targeting rules, and the in-range rings
	# the overlay just painted answer it better than a sentence could.
	var plan: MagicAttackPlan = null
	if _systems != null and _systems.armed_stack != null:
		plan = _systems.armed_stack.attack_plan() as MagicAttackPlan
	if plan != null and _selected_target != null and plan.target != _selected_target:
		status_label.text += " · not a legal target (the green rings are)"
	var holder := _turn_holder()
	if holder != null and holder != caster_entity:
		status_label.text += " · %s's turn — End turn to hand it back" % holder.name
	cast_button.disabled = (_selected_target == null) or _casting \
			or (holder != null and holder != caster_entity)
	values_label.text = _build_values_text(_spell)


func _build_values_text(spell: SpellDef) -> String:
	var lines: PackedStringArray = []
	for p in spell.get_property_list():
		var usage: int = p.usage
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		if (usage & PROPERTY_USAGE_EDITOR) == 0:
			continue
		if (usage & (PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_GROUP | PROPERTY_USAGE_SUBGROUP)) != 0:
			continue
		var prop_name: String = p.name
		lines.append("[b]%s[/b] = %s" % [prop_name, _format_value(spell.get(prop_name))])
	if lines.is_empty():
		return "[i]<no exports>[/i]"
	return "\n".join(lines)


func _format_value(v: Variant) -> String:
	if v == null:
		return "[i]<null>[/i]"
	if v is bool:
		return "true" if v else "false"
	if v is float:
		# `%.3s` (what this was) is a STRING precision spec — it stringifies the
		# float and truncates to 3 characters, so 12.5 printed as "12.".
		# `%.3g` (what the vfx playground's copy uses) is worse: GDScript's `%`
		# has no `g` conversion at all, so it pushes "unsupported format
		# character" errors every call. `String.num` is the one that works, and
		# it trims trailing zeros — 12.5 -> "12.5", 3.14159 -> "3.142".
		return String.num(v, 3)
	if v is int:
		return str(v)
	if v is String:
		var s: String = v
		return "\"%s\"" % (s if s.length() < 40 else s.substr(0, 37) + "…")
	if v is Array:
		return "[%d item(s)]" % (v as Array).size()
	if v is PackedScene:
		var ps: PackedScene = v
		return ps.resource_path if ps.resource_path != "" else "<inline PackedScene>"
	if v is Resource:
		var r: Resource = v
		var path: String = r.resource_path
		if path != "":
			return "%s (%s)" % [path.get_file(), r.get_class()]
		return "<inline %s>" % str(r.get_class())
	return str(v)


## The authored node positions, as a box. Computed once: nothing moves a node
## after `_ready` any more (see [method _layout_world]).
func _capture_content_rect() -> void:
	var first := true
	for sn in graph.get_skill_nodes():
		var r := maxf(sn.radius, 1.0)
		var box := Rect2(sn.position - Vector2(r, r), Vector2(r, r) * 2.0)
		_content_rect = box if first else _content_rect.merge(box)
		first = false
	_content_rect = _content_rect.grow(_WORLD_PADDING)


## Fit the authored world into the current viewport by SCALING the Graph, not by
## moving its nodes.
##
## This used to overwrite every authored position with a generated 4×4 grid at
## `_ready`, which is why the scene's shape was a lie and why edges had to be
## refreshed behind it. Scaling the Graph instead keeps the authored layout
## intact and — the part that matters beyond tidiness — scales everything
## parented under it by the same factor, VFX included. A [MagicBounceCoordinator]
## arc is authored for a full-screen battlefield (apex 420 px); in a ~340 px
## panel the projectile used to leave the top of the viewport for most of its
## flight, read as "no projectile, damage just appeared", and the panel patched
## the coordinator's `apex_height` by hand to hide it. Under one shared transform
## there is nothing to patch: the arc is as tall relative to the board as it is
## in game.
func _layout_world() -> void:
	if world == null or background == null:
		return
	if _content_rect.size.x <= 0.0 or _content_rect.size.y <= 0.0:
		return
	var size := Vector2(world.size)
	if size.x <= 0.0 or size.y <= 0.0:
		return
	background.size = size
	var fit := minf(size.x / _content_rect.size.x, size.y / _content_rect.size.y)
	graph.scale = Vector2(fit, fit)
	graph.position = size * 0.5 - _content_rect.get_center() * fit


## Restore the authored board. Casts deliberately do NOT auto-reset: damage (and
## ownership) accumulate across casts, so a node no single spell can kill still
## dies to three of them — which is most of what this harness is for.
func _reset_state() -> void:
	if _casting:
		return
	_arm_board()
	# Ownership is back to what the scene authored, so the legal-target set is
	# too — the plan armed against the post-cascade board is stale.
	_arm_plan()
	_refresh_status()


## Put both sliders back where the last incarnation of this panel left them.
## See [member _remembered_spell_damage] for what Reload does and why a static
## is what survives it.
func _restore_remembered_sliders() -> void:
	if not Engine.is_editor_hint():
		return
	if not is_nan(_remembered_spell_damage):
		spell_damage_slider.set_value_no_signal(_remembered_spell_damage)
	if not is_nan(_remembered_node_health):
		# A remembered value can sit above the authored ceiling if the ceiling
		# was itself widened for a big baseline last time round.
		node_health_slider.max_value = maxf(node_health_slider.max_value, _remembered_node_health)
		node_health_slider.set_value_no_signal(_remembered_node_health)


func _on_spell_damage_changed(value: float) -> void:
	_remembered_spell_damage = value
	_refresh_spell_damage_label()
	if caster_entity != null and caster_entity.stat_board != null \
			and caster_entity.stat_board.spell_damage != null:
		caster_entity.stat_board.spell_damage.base_value = value


func _refresh_spell_damage_label() -> void:
	spell_damage_label.text = "Spell DMG: %.1f" % spell_damage_slider.value


## Put a SET modifier on each entity's `node_health` baseline, seeded with
## whatever that baseline already computes to — so installing the slider changes
## nothing until it is dragged.
##
## SET rather than a `base_value` write because the baseline is not a plain
## number: it is `10 + node_health_scaling × CON` (docs/domain/stat-knobs-and-bins.md
## §1), so a base write would leave the slider reading one number and the nodes
## capping at another. SET overrides the whole pipeline, which makes the slider
## the literal max HP of every owned node — the one thing this control is for.
##
## Nothing else needs wiring: [method NodeCombat._hp_pool] installs the OWNER's
## baseline as each node pool's cap provider and re-reads it on every cap read
## (#660), so one modifier per board reaches every node that board owns, with no
## per-node push and nothing to refill. A node that has cascaded OUT of
## ownership is the exception: it falls back to its own stored base (the def's
## 10) through the no-owner branch of [method NodeCombat._node_health_base],
## until Reset puts it back under an owner.
func _install_node_health_sets() -> void:
	# A restored slider is already the answer — seeding from the baseline again
	# would silently snap it back to the authored cap.
	var seeded: float = node_health_slider.value
	if is_nan(_remembered_node_health) or not Engine.is_editor_hint():
		if defender_entity != null and defender_entity.stat_board != null:
			var baseline: Stat = defender_entity.stat_board.get_stat(&"node_health")
			if baseline != null:
				seeded = float(baseline.get_value())
	node_health_slider.max_value = maxf(node_health_slider.max_value, seeded)
	node_health_slider.set_value_no_signal(seeded)
	for entity in [caster_entity, defender_entity]:
		if entity == null or entity.stat_board == null:
			continue
		var mod := StatModifier.new()
		mod.stat_id = &"node_health"
		mod.operation = StatModifier.Operation.SET
		mod.value = seeded
		entity.stat_board.add_modifier(mod)
		_node_health_sets.append(mod)
	_refresh_node_health_label()


## Move both entities' `node_health` BASELINE — the one number every owned
## node's max HP derives from (#660: [method NodeCombat._hp_pool] installs the
## owner's baseline as the pool's cap provider and re-reads it on every cap
## read, so there is nothing to push per node and nothing to refill).
##
## Damage survives the move: `node_combat_health` is authored FOLLOW/FOLLOW, so
## it stores damage taken and derives `current` from the live cap — which is
## exactly the accumulate-across-casts behaviour this panel exists for.
##
## A node that has cascaded out of ownership falls back to its own stored base
## (the def's 10), not the slider — the no-owner branch of
## [method NodeCombat._node_health_base]. Reset puts it back under an owner.
func _on_node_health_changed(value: float) -> void:
	# Writing `value` emits `Resource.changed`, which every Stat holding the
	# modifier is subscribed to (`stats_system/stat.gd:370`) — so the recompute,
	# the `value_changed` fan-out and every node's next cap read follow from this
	# one assignment. No re-add, no board poke.
	_remembered_node_health = value
	for mod in _node_health_sets:
		mod.value = value
	_refresh_node_health_label()


func _refresh_node_health_label() -> void:
	node_health_label.text = "Node HP: %.0f" % node_health_slider.value


## Gate Cast + Reset for the duration of a launch — its mutation loop walks the
## beat clock across several frames, and both buttons would otherwise interleave
## with hits still in the air.
func _set_casting(value: bool) -> void:
	_casting = value
	reset_button.disabled = value
	_refresh_status()


## Re-arm ([method _arm_plan] — the click grammar's two clicks, cast-from node
## first) and launch. Going through [MagicAttackPlan] rather than straight
## to [SpellResolver] is what buys the whole production path: affordability, the
## seeded crit stream, the record round trip, the beat clock and the coordinator.
##
## It also means a seed can be REFUSED (a friendly node, a source whose owned
## degree is under the spell's `min_degree`). That is not a regression from the
## old gate-free panel — a refusal a spell author would hit in game is worth
## seeing here, so it is reported rather than swallowed.
func _cast() -> void:
	if _casting or _battle == null:
		return
	if not is_instance_valid(_spell) or _selected_target == null:
		return
	# The harness must never run dry: a spell costs AP, and there is no turn
	# loop here to give it back.
	_replenish_caster()
	# The plan is already armed — it has been since the spell loaded, because it
	# is what the rings are drawn from. Re-arming here is the same two clicks
	# against the CURRENT board, so a cast can never fire the plan a stale
	# ownership state left behind.
	var plan := _arm_plan()
	if plan == null:
		return
	var errors := plan.validate()
	if not errors.is_empty():
		status_label.text = "%s · %s → refused: %s" \
				% [_spell.name, _selected_target.name, ", ".join(errors)]
		return
	_set_casting(true)
	@warning_ignore("redundant_await")
	await _battle.launch_attack(plan)
	# The panel can be torn down mid-launch (plugin disabled, tab rebuilt); its
	# buttons are gone by then and re-enabling them would crash.
	if not is_inside_tree():
		return
	# `launch_attack` is `-> void` and its two remaining refusals — the plan going
	# invalid in the queue, and the affordability gate reading the REAL board —
	# only `push_warning`. Left alone, `_set_casting(false)` below rewrites the
	# status line with the ordinary "spell · seed →" text, and a refused cast
	# becomes byte-identical to a cast that legitimately changed nothing (a heal
	# on a full node). That is the exact shape of silence this panel just spent a
	# release in. A launch's release makes the [MagicMode] level drop the plan
	# it launched, so the same plan still armed here means nothing launched.
	# Read BEFORE the re-arm below, which arms a fresh plan and would make a
	# launched cast look like a refused one.
	var launched: bool = _systems.armed_stack.attack_plan() != plan
	_set_casting(false)
	# The cast consumed the plan; re-arm so the board goes on showing what this
	# spell can reach from the caster's hub — including how the cascade just
	# changed it. Ordered after `_set_casting(false)` because `_arm_plan` refuses
	# to touch a plan mid-launch.
	_arm_plan()
	_refresh_status()
	if not launched:
		status_label.text = "%s · %s → refused: unaffordable, or the plan went invalid" \
				% [_spell.name, _selected_target.name]


## Loop is the by-eye tuning affordance (#663): one cast is a blink — Lightning's
## body fades in 0.12s — so judging a size, a trail or a tier change means casting,
## missing it, and casting again. With this on, the panel Resets and re-casts on
## its own, so the spell is on screen most of the time and a slider drag can be
## watched rather than inferred.
##
## [b]A driver loop, not a tail call from [method _cast].[/b] Re-entering `_cast`
## from its own end is the obvious shape and the wrong one: each iteration is an
## `await` that never returns until the loop stops, so a few hundred casts is a
## few hundred stacked frames. This owns the iteration instead and calls `_cast`
## as an ordinary coroutine.
func _on_loop_toggled(pressed: bool) -> void:
	if pressed:
		_run_loop()


## The driver. Every exit condition is re-checked each pass, because each pass
## spans several frames of `await` and the panel can be torn down, the toggle
## flipped, or the target cleared inside any of them.
func _run_loop() -> void:
	if _looping:
		return
	_looping = true
	while loop_button.button_pressed and is_inside_tree():
		if _selected_target == null or not is_instance_valid(_spell):
			# Nothing to fire at. Drop the toggle rather than spin — a Loop that
			# silently does nothing looks identical to a Loop that is broken.
			loop_button.set_pressed_no_signal(false)
			status_label.text = "Loop stopped — pick a spell and a target first."
			break
		# The cascade this spell just ran left nodes depleted and deallocated, so
		# an un-Reset second cast is a DIFFERENT cast against a smaller board.
		# Loop exists to show the same shot repeatedly; the Reset is what makes
		# the repetition mean anything.
		_reset_state()
		await _cast()
		if not is_inside_tree():
			break
		await get_tree().create_timer(LOOP_GAP_SECONDS).timeout
	_looping = false


## One [method TurnManager.end_turn] per click — never from a loop or timer
## (docs/domain/sandbox-framework.md). The ending entity resolves its turn end
## (its own and its owned nodes' statuses tick), then the next ready entity
## starts. Neither entity has a controller, so a turn handed to the defender
## sits there until End turn is pressed again.
func _end_turn() -> void:
	if _casting or _systems == null or _systems.turn_manager == null:
		return
	_systems.turn_manager.end_turn()
	if _turn_holder() == caster_entity:
		_arm_plan()
	_refresh_status()


func _turn_holder() -> Entity:
	if _systems == null or _systems.turn_manager == null:
		return null
	return _systems.turn_manager.current_entity


func _replenish_caster() -> void:
	var board: EntityStatBoard = caster_entity.stat_board
	if board == null:
		return
	if board.action_points != null:
		board.action_points.restore_to_full()
	_fund_element_pools(caster_entity)


## Fill [param entity]'s element pools: a cast pays its forged shape and ride
## points out of them at launch, and no turn start runs between casts to bank
## the counts back.
func _fund_element_pools(entity: Entity) -> void:
	ElementPool.fill(entity)

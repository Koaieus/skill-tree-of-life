@tool
class_name HighlightController
extends Node

## Single source of truth for which [HighlightProvider] is currently driving the
## highlight overlays. Only ONE provider is active at a time — there's a natural
## priority among the things that want to highlight, and stacking two would just
## read as noise. The overlays ([NodeHighlightOverlay], [EdgeHighlightOverlay])
## subscribe here, not to each provider, so a new highlight source is wired by
## teaching this resolver about it — the overlays never change.
##
## Priority (highest first): active attack plan > core-move targeting >
## manage-mode allocation (#176) > none.
## Mirrors the old ContextPanel resolver's shape (now retired, #118) —
## same priority-resolve pattern, different output.
##
## A scene-tree system (sibling of the other Systems nodes). Its system deps are
## NodePath @exports wired in game_root.tscn — same DI style as AllocationSystem
## / PlayerInputController — so they're resolved before `_ready` and the signal
## wiring lives there. Joins [constant GROUP] for discovery.
##
## `@tool` because a live sandbox tab mounts it to get the real targeting rings
## (see `scenes/dev/sandbox_world.gd`'s `highlight` opt) — which is also why
## every [member input_ctl] touch goes through [method _live_input_ctl].

const GROUP := &"highlight_controller"

## Fires when the active provider is swapped (incl. to/from null).
signal provider_changed(provider: HighlightProvider)
## Fires when the active provider mutates internally (target picked, drag moved)
## or a result it was working out comes in
## ([signal HighlightProvider.answers_changed]), without a swap. Overlays repaint
## on both.
signal provider_state_changed

# Scene-wired deps (NodePath @exports — see game_root.tscn).
@export var battle_system: BattleSystem
@export var input_ctl: PlayerInputController
## The seat's armed-input stack: the armed plan is read off its attack level.
## Assignable at any time: the setter moves the signal hookup and re-resolves.
@export var armed_stack: ArmedStack:
	set(value):
		if armed_stack == value:
			return
		if armed_stack != null:
			armed_stack.attack_plan_changed.disconnect(_on_attack_plan_changed)
			armed_stack.changed.disconnect(_on_armed_branch_changed)
		armed_stack = value
		if armed_stack != null:
			armed_stack.attack_plan_changed.connect(_on_attack_plan_changed.unbind(1))
			armed_stack.changed.connect(_on_armed_branch_changed)
		if is_node_ready():
			_on_attack_plan_changed()
@export var allocation_system: AllocationSystem
@export var graph: Graph
@export var turn_manager: TurnManager
## The entity whose core moves (the human player) — fallback when a core node's
## owner can't be read. Set by GameRoot once the player resolves (it's spawned at
## runtime, so it can't be a scene NodePath); only read during a live core-move.
var player: Entity:
	set(value):
		if player == value:
			return
		if player != null and player.stat_board != null and player.stat_board.skill_points != null \
				and player.stat_board.skill_points.current_changed.is_connected(_on_player_sp_changed):
			player.stat_board.skill_points.current_changed.disconnect(_on_player_sp_changed)
		player = value
		if player != null and player.stat_board != null and player.stat_board.skill_points != null \
				and not player.stat_board.skill_points.current_changed.is_connected(_on_player_sp_changed):
			player.stat_board.skill_points.current_changed.connect(_on_player_sp_changed)
		_resolve()

## The active provider. Setter rebinds its [signal HighlightProvider.state_changed]
## and [signal HighlightProvider.answers_changed] so internal mutations re-emit as
## [signal provider_state_changed].
var provider: HighlightProvider = null:
	set = _set_provider

# Reused across core-move sessions so we don't churn instances every drag.
var _core_provider: CoreMoveHighlightProvider = null
var _allocation_provider: ManagerHighlightProvider = null
var _mass_action_provider: MassActionHighlightProvider = null
var _gate_cut_provider: GateCutHighlightProvider = null

## The armed melee plan's fuse warning — the fused swing's predicted stranded
## union, pushed by the melee tray body, which resolves a fused swing whole and
## pushes what it found. Non-empty
## overlays [GateCutHighlightProvider] on the armed plan; reset with the plan.
var fuse_stranded: Array[SkillNode] = []:
	set(v):
		if v == fuse_stranded:
			return
		fuse_stranded = v.duplicate()
		_resolve()


func _enter_tree() -> void:
	add_to_group(GROUP)


## Wire to the systems whose state drives provider selection, then pick the
## initial provider. Deps are scene-injected via NodePath @exports, so they're
## populated by the time `_ready` runs.
func _ready() -> void:
	if battle_system != null:
		battle_system.in_flight_plan_changed.connect(_on_source_changed.unbind(1))
	var ctl := _live_input_ctl()
	if ctl != null:
		ctl.core_move_targeting_changed.connect(_on_source_changed.unbind(1))
		ctl.mass_action_pending_changed.connect(_on_source_changed.unbind(1))
		ctl.gate_confirm_changed.connect(_on_source_changed.unbind(1))
		ctl.core_drag_target_changed.connect(_on_core_drag_target_changed)
	if allocation_system != null:
		allocation_system.allocated.connect(_on_source_changed.unbind(3))
		allocation_system.deallocated.connect(_on_source_changed.unbind(2))
		allocation_system.force_deallocated.connect(_on_source_changed.unbind(2))
	_resolve()


func _on_source_changed() -> void:
	_resolve()


## The armed branch moved — the Manage verb level lives on it.
func _on_armed_branch_changed() -> void:
	if is_node_ready():
		_resolve()


## A new (or cleared) plan never inherits the last one's fuse warning.
func _on_attack_plan_changed() -> void:
	if fuse_stranded.is_empty():
		_resolve()
	else:
		fuse_stranded = [] as Array[SkillNode]


## Pick the active provider by priority and install it (the setter handles
## rebinding + the provider_changed emit).
func _resolve() -> void:
	var next: HighlightProvider = null
	var ctl := _live_input_ctl()
	if ctl != null and ctl.pending_mass_action() != null:
		next = _build_mass_action_provider()
	elif ctl != null and not ctl.pending_gate_strand().is_empty():
		next = _build_gate_cut_provider(ctl.pending_gate_strand(), null)
	elif battle_system != null and _shown_plan() != null:
		var shown := _shown_plan()
		_fog_in_flight(shown)
		# The fuse warning is PLAN-time: it overlays the armed plan only, never
		# a launch in flight (whose flips are landing for real).
		if not fuse_stranded.is_empty() and shown == _armed_plan():
			next = _build_gate_cut_provider(fuse_stranded, shown)
		else:
			next = shown
	elif ctl != null and ctl.move_targeting_source() != null:
		next = _build_core_provider()
	elif _is_player_managing():
		next = _build_allocation_provider()
	provider = next


## The plan whose highlights paint: the launch in flight (an AI's or a
## mirror's never sits in the slot), else the seat's armed plan.
func _shown_plan() -> AttackPlan:
	var in_flight := battle_system.in_flight_plan
	return in_flight if in_flight != null else _armed_plan()


## A launch in flight that carries no fog (an AI's, or one decoded off the wire)
## is painted under the seat's, whatever its mode. One minted under a fog keeps
## its own, and an armed plan is never written. Safe on a live launch: it was
## validated and resolved before it flew, and only highlights read the fog after.
func _fog_in_flight(plan: AttackPlan) -> void:
	var ctl := _live_input_ctl()
	if ctl != null and plan == battle_system.in_flight_plan and plan.viewer_vision == null:
		plan.viewer_vision = ctl.vision_system


## [member input_ctl], or null when touching it would throw.
##
## [PlayerInputController] is not `@tool` and must not become one — it would eat
## editor input — so the copy `game_root.tscn` wires into this export is a
## PLACEHOLDER whenever the editor merely *displays* that scene, and any
## method/signal on it throws (`.claude/rules/gdscript-pitfalls.md`). This
## controller IS `@tool`, so it runs there and would be the one to hit it.
##
## The editor hint is the whole test because the only OTHER HighlightController
## alive in-editor is a sandbox's, and no sandbox mounts an input controller
## beside it — plan-driven highlights are all a tab wants. Attack plans are
## unaffected either way: they arrive on [signal ArmedStack.attack_plan_changed],
## and ArmedStack is `@tool`. Revisit this if a live tab ever wants core-move
## or manage-mode rings; that tab's controller is a real `.new()` instance and
## would be usable.
func _live_input_ctl() -> PlayerInputController:
	return null if Engine.is_editor_hint() else input_ctl


func _build_core_provider() -> CoreMoveHighlightProvider:
	var src := input_ctl.move_targeting_source()
	var entity: Entity = src.owned_by if src != null and src.owned_by != null else player
	var budget := 0
	if entity != null and entity.stat_board != null and entity.stat_board.movement_points != null:
		budget = entity.stat_board.movement_points.available()
	var reach: Dictionary = {}
	if allocation_system != null and entity != null:
		reach = allocation_system.reachable_core_landings(entity, budget)
	if _core_provider == null:
		_core_provider = CoreMoveHighlightProvider.new()
	_core_provider.configure(src, reach, graph)
	return _core_provider


## The active core-move provider when core-move is the active driver; null otherwise.
func active_core_provider() -> CoreMoveHighlightProvider:
	return provider as CoreMoveHighlightProvider


## Mirror the core-drag ghost's landing into the core-move provider so the
## brightened target ring tracks it. No-op when anything else drives highlights.
func _on_core_drag_target_changed(landing: SkillNode) -> void:
	var core_provider := active_core_provider()
	if core_provider != null:
		core_provider.set_target(landing)


func _set_provider(value: HighlightProvider) -> void:
	if provider == value:
		return
	if provider != null:
		for repaint: Signal in [provider.state_changed, provider.answers_changed]:
			if repaint.is_connected(_on_provider_state_changed):
				repaint.disconnect(_on_provider_state_changed)
	provider = value
	if provider != null:
		for repaint: Signal in [provider.state_changed, provider.answers_changed]:
			if not repaint.is_connected(_on_provider_state_changed):
				repaint.connect(_on_provider_state_changed)
	provider_changed.emit(provider)


func _on_provider_state_changed() -> void:
	provider_state_changed.emit()


func _on_player_sp_changed(_new_current: Variant) -> void:
	_resolve()


func _is_player_managing() -> bool:
	return player != null and turn_manager != null \
			and turn_manager.current_entity == player


## Reused across arms; the controller disarms (emitting empty) between two
## arms, so the provider always passes through another before it returns.
func _build_gate_cut_provider(stranded: Array[SkillNode], base: HighlightProvider) -> GateCutHighlightProvider:
	if _gate_cut_provider == null:
		_gate_cut_provider = GateCutHighlightProvider.new()
	_gate_cut_provider.base = base
	_gate_cut_provider.stranded = stranded.duplicate()
	return _gate_cut_provider


func _build_mass_action_provider() -> MassActionHighlightProvider:
	if _mass_action_provider == null:
		_mass_action_provider = MassActionHighlightProvider.new()
	_mass_action_provider.configure(input_ctl.pending_mass_action(), graph)
	return _mass_action_provider


func _build_allocation_provider() -> ManagerHighlightProvider:
	if _allocation_provider == null:
		_allocation_provider = ManagerHighlightProvider.new()
	var verb := PlayerInputController.ManageVerb.ALLOCATE
	# One stack, the [member armed_stack] export — the same object the input
	# controller arms on; a fixture that wires `input_ctl` wires this too.
	var level := armed_stack.find(ManageVerbMode) as ManageVerbMode if armed_stack != null else null
	if level != null and level.verb != PlayerInputController.ManageVerb.NONE:
		verb = level.verb
	_allocation_provider.configure(player, allocation_system, graph, verb)
	return _allocation_provider


## The seat's armed plan ([method ArmedStack.attack_plan]), or null unwired.
func _armed_plan() -> AttackPlan:
	return armed_stack.attack_plan() if armed_stack != null else null

class_name InfusionPickMode
extends ArmedMode

## One infusion socket's chooser is open: a leaf over an attack level or a step
## above it ([TargetMode]; in melee [BladeMode] or the card armed on it), opened
## by [method toggle]. It mirrors
## [SpellPickMode] — seat-local, never on the wire, never seen by the AI. Its
## one plan write is [method pick]'s — [method MagicAttackPlan.set_socket] on a
## cast's aspect socket, [method InfusionChoices.pick_element] on an element
## socket of any plan that has one — and either closes it; every other close
## (a pop on Esc or right-click, a click outside, a graph click, a spell swap,
## a cleared pivot, this player's launch) leaves the plan as it was. Every close tolerates the
## chooser already being gone.

## The attack level whose plan the chooser fills.
var arm: AttackArmMode
## The socket index the chooser fills; [constant InfusionChoices.SHAPE_SOCKET]
## and [constant InfusionChoices.RIDE_SOCKET] name the two element sockets.
var socket: int = 0


func _init(p_arm: AttackArmMode, p_socket: int) -> void:
	arm = p_arm
	ctl = p_arm.ctl
	socket = p_socket


## Open the chooser on socket [param index] of [param level]'s plan, close it
## when that socket's is already open, or move an open one to [param index]; an
## open spell picker or blade-node menu closes. True iff a chooser is open afterwards. The entry
## point a socket's left-click reaches, whatever the attack level.
static func toggle(level: AttackArmMode, index: int) -> bool:
	var on := level.stack if level != null else null
	if on == null:
		return false
	var open := on.find(InfusionPickMode) as InfusionPickMode
	if open == null or open.arm != level:
		var rival := on.find(SpellPickMode)
		if rival == null:
			rival = on.find(BladeNodeMenuMode)
		return on.open_leaf(InfusionPickMode.new(level, index), rival)
	if open.socket == index:
		open.pop_self()
		return false
	return on.open_leaf(InfusionPickMode.new(level, index), open)


func on_pushed() -> bool:
	stack.selected_spell_changed.connect(_on_spell_changed)
	var bs := ctl.battle_system if ctl != null else null
	if bs != null:
		bs.attack_launched.connect(_on_attack_launched)
	return true


func on_popped() -> void:
	if stack != null and stack.selected_spell_changed.is_connected(_on_spell_changed):
		stack.selected_spell_changed.disconnect(_on_spell_changed)
	var bs := ctl.battle_system if ctl != null else null
	if bs != null and bs.attack_launched.is_connected(_on_attack_launched):
		bs.attack_launched.disconnect(_on_attack_launched)


## Take [param id] in this socket and close: [method MagicAttackPlan.set_socket]
## on a cast's aspect socket, [method InfusionChoices.pick_element] on an
## element socket (a negative [member socket]), where reopening and re-picking
## steps its points. True iff the pick was taken — an element pick the pools
## refuse closes the chooser too and answers false.
func pick(id: StringName) -> bool:
	var plan := arm.plan()
	var taken := false
	if socket < 0:
		taken = InfusionChoices.pick_element(plan, socket, id)
	elif plan is MagicAttackPlan:
		(plan as MagicAttackPlan).set_socket(socket, id)
		taken = true
	pop_self()
	return taken


## Close, and let the click through to the level below.
func handle_left_click(_node: SkillNode) -> bool:
	pop_self()
	return false


func _on_spell_changed(_spell: SpellDef) -> void:
	pop_self()


func _on_attack_launched(_mode: BattleSystem.AttackMode, _spell: SpellDef) -> void:
	var flying := ctl.battle_system.in_flight_plan
	if flying != null and flying.attacker == ctl.player:
		pop_self()


## The chooser has no badge of its own: with no [method icon], the badge stays
## that of the level beneath it (the blade's, an armed card's, the attack's).
func tint() -> Color:
	return arm.tint()

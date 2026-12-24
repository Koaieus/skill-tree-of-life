extends GutTest

## Headless smoke for the arrow gallery sandbox tab (visual tool: no look test,
## `.claude/rules/red-green.md`). The panel instantiates, its picker holds every
## roster type, and every type fires through `BattleSystem.launch_attack` under
## every verdict preset, each preset producing the verdict it exists to show.
##
## Instant mutation: the beat clock is the game's, not what this asserts, and
## 13 types x 5 presets on the reveal clock would blow the 15 s integration-tier budget.

const _PANEL_PATH := "res://addons/arrow_gallery/arrow_gallery_panel.tscn"
const _ROSTER_PATH := "res://attack/ammo/ammo_type_roster.tres"
const _BUDGET_SECONDS := 10.0
const _VOLLEY := 4
const _RANGED_TAB_PATH := "res://addons/sandbox_host/tabs/11_ranged_tab.tscn"

var _panel: Node


func before_each() -> void:
	var scene := load(_PANEL_PATH) as PackedScene
	assert_not_null(scene, "the gallery panel scene loads")
	if scene == null:
		return
	_panel = scene.instantiate()
	_panel.instant = true
	add_child_autofree(_panel)
	await wait_physics_frames(1)


func test_picker_holds_every_roster_type() -> void:
	var roster := load(_ROSTER_PATH) as AmmoTypeRoster
	assert_not_null(_panel, "panel instantiated")
	if _panel == null:
		return
	assert_eq(_panel.type_count(), roster.types.size(), "one picker entry per roster type")


func test_every_type_fires_under_every_preset() -> void:
	assert_not_null(_panel, "panel instantiated")
	if _panel == null:
		return
	var started := Time.get_ticks_msec()
	for preset in _panel.Preset.values():
		for i in _panel.type_count():
			_panel.reset(preset)
			var outcome: AttackOutcome = await _panel.fire(i, preset, _VOLLEY)
			var ammo: AmmoType = _panel.type_at(i)
			var label := "%s / %s" % [ammo.id, _panel.Preset.keys()[preset]]
			assert_not_null(outcome, "%s fired" % label)
			if outcome != null:
				_assert_preset_beat(outcome, preset, ammo, label)
	assert_lt((Time.get_ticks_msec() - started) / 1000.0, _BUDGET_SECONDS,
			"80 instant volleys inside the budget")


## A 0-damage type (blindness) never reaches mitigation or the crit
## multiplier, so the damage presets read nothing off it.
func _assert_preset_beat(outcome: AttackOutcome, preset: int, ammo: AmmoType, label: String) -> void:
	var deals := not is_zero_approx(ammo.damage_scale)
	var arrows: Array[HitInstance] = _panel.arrows_of(outcome)
	# The sandbox stocks the whole volley past the type's real bin cap.
	assert_eq(arrows.size(), _VOLLEY, "%s: the asked-for volley" % label)
	var gated := 0
	var healed := 0
	var held := 0
	var crits := 0
	for a in arrows:
		if a.gated:
			gated += 1
		elif a.kind == HitInstance.Kind.HEAL:
			healed += 1
		elif is_zero_approx(a.effective_amount):
			held += 1
		if a.is_crit:
			crits += 1
	if preset == _panel.Preset.DUD:
		if deals:
			assert_gt(gated, 0, "%s: a later arrow duds on the depleted target" % label)
	elif preset == _panel.Preset.HELD:
		assert_eq(held, arrows.size(), "%s: armour holds every arrow" % label)
	elif preset == _panel.Preset.GAINED:
		if deals:
			assert_eq(healed, arrows.size(), "%s: every arrow feeds the defender" % label)
	elif preset == _panel.Preset.CRIT:
		if deals:
			assert_eq(crits, arrows.size(), "%s: every arrow crits" % label)


func test_the_tooltip_mount_follows_the_rebuilt_graph() -> void:
	if _panel == null:
		return
	var mount: SandboxTooltipFanMount = _panel.tooltip_mount
	assert_eq(mount.fan.graph, _panel._graph, "bound to the board on open")
	_panel.reset(_panel.Preset.NORMAL)
	assert_eq(mount.fan.graph, _panel._graph, "re-bound to the board Reset rebuilt")
	assert_eq(mount.fan.get_viewport(), _panel._graph.get_viewport(), "inside the world viewport")


## A special's own bin cap never clamps the sandbox volley.
func test_the_volley_count_beats_a_bin_cap() -> void:
	if _panel == null:
		return
	var curse := _type_index(&"curse")
	assert_gt(curse, -1, "the roster carries curse")
	assert_lt(_panel.type_at(curse).max_stock, 10, "fixture: the volley is past the bin's cap")
	var outcome: AttackOutcome = await _panel.fire(curse, _panel.Preset.NORMAL, 10)
	assert_not_null(outcome, "fired")
	if outcome != null:
		assert_eq(_panel.arrows_of(outcome).size(), 10, "all ten curse arrows fly")


## Fire keeps the board: a second type lands on the same target, carrying the
## first volley's riders, until Reset.
func test_fire_keeps_the_board_until_reset() -> void:
	if _panel == null:
		return
	var graph: Graph = _panel._graph
	var first: AttackOutcome = await _panel.fire(_type_index(&"poison"), _panel.Preset.NORMAL, 3)
	var second: AttackOutcome = await _panel.fire(_type_index(&"sunder"), _panel.Preset.NORMAL, 3)
	assert_not_null(first, "first volley fired")
	assert_not_null(second, "second volley fired on the re-armed board")
	assert_eq(_panel._graph, graph, "Fire never rebuilt the board")
	_panel.reset(_panel.Preset.NORMAL)
	assert_ne(_panel._graph, graph, "Reset rebuilt it")


## A single arrow under Fire or Lightning stacks is one arrow: single shots until the target's
## band goes off, then that volley draws one arrow (its go-off's copies are the
## ring's, never arrows) and the board has a ring to draw them with.
func test_a_blasting_arrow_draws_one_arrow_and_the_board_has_a_ring() -> void:
	if _panel == null:
		return
	for id: StringName in [&"fire", &"lightning"]:
		_panel.reset(_panel.Preset.NORMAL)
		assert_not_null(_panel._sandbox.blast_vfx, "%s: the sandbox mounts a blast ring" % id)
		var blasted: AttackOutcome = null
		for shot in 12:
			var outcome: AttackOutcome = await _panel.fire(
					_type_index(AmmoTypeRoster.BASE_ID), _panel.Preset.NORMAL, 1, "d_target", _stack_index(_panel, id))
			if outcome != null and outcome.hits.any(func(h: HitInstance) -> bool: return h.blast_mark != null):
				blasted = outcome
				break
		assert_not_null(blasted, "%s: a band went off within 12 single shots" % id)
		if blasted == null:
			continue
		var arrows := blasted.hits.filter(func(h: HitInstance) -> bool:
			return ArrowVolleyCoordinator.is_arrow(h))
		assert_eq(arrows.size(), 1, "%s: one arrow flies; its blast draws no more" % id)


## The stacks picker offers none and every roster element, and a choice plays
## the volley, whatever its arrow type, in that element's look.
func test_a_stacks_choice_plays_the_volley_in_the_elements_look() -> void:
	if _panel == null:
		return
	var elements := ElementRoster.shared().elements
	assert_eq(_panel.stack_count(), elements.size() + 1, "none, and one choice per roster element")
	assert_eq((_panel.get_node("%StackList") as OptionButton).item_count, elements.size() + 1, "all in the picker")
	assert_null(_panel.stack_at(0), "the first choice is none")
	for i in elements.size():
		var element := elements[i]
		assert_eq(_panel.stack_at(i + 1), element, "choice %d is %s" % [i + 1, element.id()])
		for type_id: StringName in [AmmoTypeRoster.BASE_ID, &"poison"]:
			var label := "%s under %s" % [type_id, element.id()]
			_panel.reset(_panel.Preset.NORMAL)
			var outcome: AttackOutcome = await _panel.fire(
					_type_index(type_id), _panel.Preset.NORMAL, 3, "d_target", i + 1)
			assert_not_null(outcome, "%s: the pools pay and it fires" % label)
			assert_eq(_looks_in_flight(), _times(element.arrow_look, 3), "%s: every arrow in its look" % label)
	_panel.reset(_panel.Preset.NORMAL)
	await _panel.fire(_type_index(&"poison"), _panel.Preset.NORMAL, 3)
	assert_eq(_looks_in_flight(), _times(_panel.type_at(_type_index(&"poison")).visual_scene, 3),
			"none: the arrow type's own look")


## The reach picker offers none and every element a volley can reach with, and a
## choice puts that reach on the plan the volley commits.
func test_a_reach_choice_fires_a_volley_that_carries_it() -> void:
	if _panel == null:
		return
	var probe := RangedAttackPlan.new()
	var elements := ElementRoster.shared().elements.filter(func(e: Element) -> bool:
		return probe.can_reach_with(e.id()))
	assert_gt(elements.size(), 0, "fixture: some element takes a shape")
	assert_eq(_panel.reach_count(), elements.size() + 1, "none, and one choice per element that reaches")
	assert_null(_panel.reach_at(0), "the first choice is none")
	var list := _panel.get_node_or_null("%ReachList") as OptionButton
	assert_eq(list.item_count if list != null else 0, elements.size() + 1, "all in the picker")
	var launched: Array[RangedAttackPlan] = []
	var record := func(plan: AttackPlan) -> void:
		if plan != null:
			launched.append(plan as RangedAttackPlan)
	for i in elements.size():
		var id: StringName = elements[i].id()
		assert_eq(_panel.reach_at(i + 1), elements[i], "choice %d is %s" % [i + 1, id])
		_panel.reset(_panel.Preset.NORMAL)
		_panel._battle.in_flight_plan_changed.connect(record)
		launched.clear()
		var outcome: AttackOutcome = await _panel.fire(
				_type_index(AmmoTypeRoster.BASE_ID), _panel.Preset.NORMAL, 3, "d_target", 0, i + 1)
		assert_not_null(outcome, "%s: the pools pay and it fires" % id)
		assert_eq(launched.size(), 1, "%s: one plan launched" % id)
		if launched.size() != 1:
			continue
		var carried := launched[0].effective_elements()
		assert_eq(carried.shape_element, id, "%s: the reach is the choice" % id)
		assert_eq(carried.shape_points, _panel.get("reach_points"), "%s: at the panel's points" % id)


## The scene path of every arrow the live board is drawing.
func _looks_in_flight() -> Array[String]:
	var out: Array[String] = []
	for node: Node in _panel._sandbox.attack_vfx.find_children("*", "", true, false):
		if node is Projectile:
			out.append(node.get_child(0).scene_file_path)
	return out


func _times(look: PackedScene, n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append(look.resource_path)
	return out


func _type_index(id: StringName) -> int:
	for i in _panel.type_count():
		if _panel.type_at(i).id == id:
			return i
	return -1


## [param panel]'s stacks choice for element [param id] (choice 0 is none).
func _stack_index(panel: Node, id: StringName) -> int:
	for i in range(1, panel.stack_count()):
		if panel.stack_at(i).id() == id:
			return i
	return -1


## The Ranged TAB (not the bare panel: the tab is what authors the readouts):
## after a volley, with the pointer elsewhere, what landed is shown unhovered —
## the bars on the target, the stuck fan on it with its effects up — and the
## next volley's target takes the subject over.
func test_the_ranged_tab_shows_what_a_volley_landed_on() -> void:
	var tab := (load(_RANGED_TAB_PATH) as PackedScene).instantiate() as SandboxLiveTab
	var panel = tab.get_node("Layout/Split/PanelHost/ArrowGalleryPanel")
	panel.instant = true
	add_child_autofree(tab)
	await wait_physics_frames(1)
	var poison := _type_index(&"poison")
	var heat := _stack_index(panel, &"fire")
	assert_gt(heat, 0, "the picker carries Fire stacks")
	var outcome: AttackOutcome = await panel.fire(poison, panel.Preset.NORMAL, 3, "d_target", heat)
	assert_not_null(outcome, "fired")
	var target: SkillNode = panel._nodes["d_target"]
	assert_true(target.is_look_revealed(), "the target is in view")
	assert_true(target.terrain_bars.is_shown(), "Heat bars up with no hover")
	assert_true(target.get_node("Visuals/HealthBar").is_shown(), "health bar up with no hover")
	var mount: SandboxTooltipFanMount = panel.tooltip_mount
	assert_eq(mount.fan._hovered_node, target, "the fan's subject is what the volley landed on")
	var effects: FanUnit = null
	if mount.fan._current_fan != null:
		effects = mount.fan._current_fan.find_child("EffectReadout", true, false)
	assert_true(effects != null and mount.fan._should_up(effects), "the effects unit is up")
	await panel.fire(poison, panel.Preset.NORMAL, 1, "d_left", heat)
	assert_eq(mount.fan._hovered_node, panel._nodes["d_left"], "the next volley's target takes the subject")

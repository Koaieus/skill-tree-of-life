@tool
extends RefCounted
## Worked example: on the Sandbox host's Arrow Gallery tab, fire a volley of base
## arrows with Fire stacks at the target (its terrain bars + the tooltip fan's
## Effects), then flip the terrain-bars readout OFF; state lines + a world and a
## whole-editor screenshot at each step.

var plugin: EditorPlugin
var out := OS.get_environment("PROBE_OUT")


func _wait(s: float) -> void:
	await plugin.get_tree().create_timer(s).timeout


func _shot(shot_name: String, vp: Viewport) -> void:
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out.path_join(shot_name + ".png"))
	plugin.get_tree().root.get_texture().get_image().save_png(out.path_join(shot_name + "_editor.png"))


func _state(tag: String, nodes: Array) -> void:
	for n: SkillNode in nodes:
		var hb: HealthBar = n.get_node("Visuals/HealthBar")
		var tb: TerrainBars = n.terrain_bars
		var c := n.get_combat()
		print("PROBE %s | %s | hb shown=%s vis=%s a=%.2f val=%s/%s alloc=%s | tb shown=%s a=%.2f bars=%s t=%d charge=%d | edited=%s" % [
			tag, n.name, hb.is_shown(), hb.visible, hb.modulate.a, hb.value, hb.max_value, n.is_allocated(),
			tb.is_shown(), tb.modulate.a,
			TerrainBars.bars_for(n, tb.max_overflow_blocks).map(func(b): return "%s:%d" % [b.label, b.count]),
			c.terrain_t(), c.charge(), n.is_part_of_edited_scene()])


## Drive a control through its own signal — what a user pick emits.
func _flip(menu: SandboxReadoutMenu, id: StringName, mode: int) -> void:
	var opt := menu.option_for(id)
	var idx := opt.get_item_index(mode)
	opt.select(idx)
	opt.item_selected.emit(idx)


func _open(host: SandboxHost, id: StringName) -> SandboxLiveTab:
	EditorInterface.set_main_screen_editor("Sandbox")
	await _wait(0.5)
	host.reveal_tab(id)
	await _wait(2.0)
	return host.get_node("Tabs").get_current_tab_control() as SandboxLiveTab


func run(p: EditorPlugin) -> void:
	plugin = p
	var host: SandboxHost = EditorInterface.get_editor_main_screen().get_node("Sandbox")
	var tab := await _open(host, &"arrow_gallery")
	var menu: SandboxReadoutMenu = tab.get_node("%ReadoutMenu")
	var gal := tab.get_node("Layout/Split/PanelHost/ArrowGalleryPanel")
	var world: SubViewport = gal.get_node("%World")
	var fire_i := -1
	for i in gal.stack_count():
		var element: Element = gal.stack_at(i)
		if element != null and element.id() == &"fire":
			fire_i = i
	var arrow_i := -1
	for i in gal.type_count():
		if gal.type_at(i).id == AmmoTypeRoster.BASE_ID:
			arrow_i = i
	var tl: OptionButton = gal.get_node("%TypeList")
	tl.select(arrow_i)
	tl.item_selected.emit(arrow_i)
	var sl: OptionButton = gal.get_node("%StackList")
	sl.select(fire_i)
	sl.item_selected.emit(fire_i)
	var target: SkillNode = (gal.get("_nodes") as Dictionary)["d_target"]
	print("PROBE ranged tab=", tab, " menu.visible=", menu.visible, " type=", tl.get_item_text(tl.selected),
			" fire_i=", fire_i, " stacks=", sl.get_item_text(sl.selected))
	_state("R0 before", [target])
	await _shot("ranged_0_before", world)
	(gal.get_node("%FireBtn") as Button).pressed.emit()
	await _wait(6.0)
	target = (gal.get("_nodes") as Dictionary)["d_target"]
	_state("R1 after Fire volley", [target])
	var fan_info := []
	for n in tab.find_children("*", "TooltipFan", true, false):
		fan_info.append("%s vis=%s" % [n.name, n.is_visible_in_tree()])
		for c in n.find_children("*", "Control", true, false):
			if c.is_visible_in_tree() and (String(c.name).contains("Effect") or c is RichTextLabel or c is Label):
				var txt: String = str(c.get("text")) if c.get("text") != null else ""
				if txt != "" or String(c.name).contains("Effect"):
					fan_info.append("  %s(%s) a=%.2f '%s'" % [c.name, c.get_class(), c.modulate.a, txt.substr(0, 70)])
	print("PROBE R1 fan:\n", "\n".join(fan_info.slice(0, 40)))
	print("PROBE R1 status: ", (gal.get_node("%StatusLabel") as RichTextLabel).get_parsed_text().substr(0, 300))
	await _shot("ranged_1_fired", world)
	_flip(menu, &"terrain_bars", ReadoutPolicy.Mode.OFF)
	await _wait(1.0)
	_state("R2 terrain_bars OFF", [target])
	await _shot("ranged_2_terrain_off", world)

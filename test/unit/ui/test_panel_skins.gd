extends GutTest

## The two panel looks are two packed scenes over one [FusedPanel] shader:
## `glass_panel.tscn` (calm navy gradient, no scanlines) for the mostly static
## UI, `holo_panel.tscn` (teal fill + scanlines) for the hover surfaces — every
## tooltip-fan panel, the spell tooltip and the node inspector card. Each look
## is ONE shared `.tres`, so every instance of a look batches with the rest.
## See docs/domain/tooltip-fan.md (skin = which packed scene is instanced).

const _GLASS_MAT_PATH := "res://ui/theme/glass_panel_material.tres"
const _HOLO_MAT_PATH := "res://ui/theme/holo_panel_material.tres"
const _GLASS_SCENE_PATH := "res://ui/theme/glass_panel.tscn"
const _HOLO_SCENE_PATH := "res://ui/theme/holo_panel.tscn"

## Hover surfaces. Everything under the tooltip fan is holo too.
const _HOLO_DIR := "res://ui/tooltip_fan/"
const _HOLO_SCENES := [
	"res://ui/spell_tooltip/spell_tooltip.tscn",
	"res://ui/hud/node_inspector_card/node_inspector_card.tscn",
	_HOLO_SCENE_PATH,
]

## Seeds of the reference closure: a scene that names one of these carries a skin.
const _SKIN_REFS := [
	"glass_panel.tscn", "holo_panel.tscn",
	"glass_panel_material.tres", "holo_panel_material.tres",
]


func _scenes_under(dir: String, out: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_scenes_under(dir.path_join(sub), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tscn"):
			out.append(dir.path_join(f))


## Every `ui/` scene that instances a skin, directly, through a nested scene
## or through an inherited base — a fixpoint over the text references.
func _skin_scenes() -> Array[String]:
	var all: Array[String] = []
	_scenes_under("res://ui", all)
	var text := {}
	for p in all:
		text[p] = FileAccess.get_file_as_string(p)
	var hits: Array[String] = []
	for p in all:
		for ref in _SKIN_REFS:
			if (text[p] as String).contains(ref):
				hits.append(p)
				break
	var grew := true
	while grew:
		grew = false
		for p in all:
			if p in hits:
				continue
			for h in hits:
				if (text[p] as String).contains('path="%s"' % h):
					hits.append(p)
					grew = true
					break
	return hits


func _is_holo_scene(path: String) -> bool:
	return path.begins_with(_HOLO_DIR) or path in _HOLO_SCENES


## The skin nodes this scene itself authors (its root, or nodes it owns) — a
## nested scene's own skins are checked when that scene is walked.
func _own_skins(root: Node) -> Array[FusedPanel]:
	var out: Array[FusedPanel] = []
	if root is FusedPanel:
		out.append(root as FusedPanel)
	for n in root.find_children("*", "FusedPanel", true, false):
		if n.owner == root:
			out.append(n as FusedPanel)
	return out


func test_every_skin_site_resolves_its_looks_shared_material() -> void:
	var glass := load(_GLASS_MAT_PATH)
	var holo := load(_HOLO_MAT_PATH)
	assert_not_null(glass, "the glass look is one shared .tres")
	assert_not_null(holo, "the holo look is one shared .tres")
	var scenes := _skin_scenes()
	var holo_skins := 0
	var glass_skins := 0
	for path in scenes:
		var packed := load(path) as PackedScene
		if packed == null:
			fail_test("%s does not load" % path)
			continue
		var root := packed.instantiate()
		for skin in _own_skins(root):
			var want_holo := _is_holo_scene(path)
			var want: Variant = holo if want_holo else glass
			assert_same(skin.material, want, "%s:%s wears the %s look" % [
				path, root.get_path_to(skin), "holo" if want_holo else "glass"])
			if want_holo:
				holo_skins += 1
			else:
				glass_skins += 1
		root.queue_free()
	await get_tree().process_frame  # let the queue_free()s land: no orphans
	# Non-vacuity: the walk must actually find the shipped sites.
	assert_gt(holo_skins, 9, "every fan panel + spell tooltip + inspector found")
	assert_gt(glass_skins, 20, "the static HUD + frontmatter panels found")


func test_glass_has_no_scanlines_and_holo_keeps_them() -> void:
	var glass := load(_GLASS_MAT_PATH) as ShaderMaterial
	var holo := load(_HOLO_MAT_PATH) as ShaderMaterial
	assert_not_null(glass)
	assert_not_null(holo)
	if glass == null or holo == null:
		return
	assert_almost_eq(float(glass.get_shader_parameter(&"scanline_intensity")), 0.0, 0.0001,
		"glass is the calm look: no scanlines")
	assert_gt(float(holo.get_shader_parameter(&"scanline_intensity")), 0.0,
		"holo keeps its scanlines")


func test_two_instances_of_one_look_share_one_material() -> void:
	for path in [_GLASS_SCENE_PATH, _HOLO_SCENE_PATH]:
		var packed := load(path) as PackedScene
		assert_not_null(packed, "%s exists" % path)
		if packed == null:
			continue
		var a := packed.instantiate() as Control
		var b := packed.instantiate() as Control
		assert_not_null(a.material, "%s carries its look's material" % path)
		assert_same(a.material, b.material, "%s: one material object per look" % path)
		a.queue_free()
		b.queue_free()


func test_a_bare_fused_panel_falls_back_to_glass() -> void:
	var panel := FusedPanel.new()
	add_child_autofree(panel)
	assert_same(panel.material, load(_GLASS_MAT_PATH), "a code-built panel is glass")

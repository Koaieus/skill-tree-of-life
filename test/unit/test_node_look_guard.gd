extends GutTest
## No scene stores a look on a NodeVisualsComposite embedded in a SkillNode: a
## board node's look is authored on the SkillNode root (`base_type_color`,
## `base_radius`, `base_inner_radius`), and SkillNode hands it over unsaved.
## The match is the node NAME, so the parts under the composite (InnerDisk,
## RimRing, SensedOutline) that store their own radius and tints are not in
## scope; a standalone composite (the visuals panel) has another name and may
## author its own `look`.

const COMPOSITE_NAME := "[node name=\"NodeVisualsComposite\""
const FORBIDDEN: Array[String] = [
	"look", "driven_look", "radius", "entity_tint", "archetype_tint", "allocated",
	"stake_level", "allocation_level", "geom_inner_r", "geom_crest_r", "geom_outer_r",
]


func _collect(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tscn"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or (dir == "res://" and d == "addons"):
			continue
		_collect(dir.path_join(d), out)


func test_no_embedded_composite_stores_a_look() -> void:
	var scenes: Array[String] = []
	_collect("res://", scenes)
	assert_gt(scenes.size(), 50, "the walk reached the repo's scenes")
	var hits: Array[String] = []
	for path in scenes:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		var inside := false
		for i in lines.size():
			var line := lines[i]
			if line.begins_with("["):
				inside = line.begins_with(COMPOSITE_NAME) and line.contains(" parent=\"")
				continue
			if not inside:
				continue
			var key := line.get_slice(" = ", 0).strip_edges()
			if key in FORBIDDEN:
				hits.append("%s:%d %s" % [path, i + 1, key])
	assert_eq(hits, [] as Array[String],
		"a board node's look is authored on the SkillNode root (base_type_color / " +
		"base_radius / base_inner_radius), never stored on its NodeVisualsComposite:\n  " +
		"\n  ".join(hits))

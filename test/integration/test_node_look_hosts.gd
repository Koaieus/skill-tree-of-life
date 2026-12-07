extends GutTest
## The rendered look of a board node survives the move to one driven NodeLook:
## the rim's radii and the disk's tints a composed SkillNode scene draws.

const SKILL_NODE := preload("res://skill_node/skill_node.tscn")
const NATURAL_XP := preload("res://skill_node/keystone/instances/natural_xp_node.tscn")


func _composite(scene: PackedScene) -> Node2D:
	var node: SkillNode = scene.instantiate()
	add_child_autofree(node)
	return node.node_visuals()


func _assert_look(comp: Node2D, inner: float, crest: float, outer: float,
		entity: Color, archetype: Color) -> void:
	var rim = comp.get_node("%RimRing")
	var disk = comp.get_node("%InnerDisk")
	assert_almost_eq(rim.inner_radius, inner, 0.001, "rim inner")
	assert_almost_eq(rim.crest_r, crest, 0.001, "rim crest")
	assert_almost_eq(rim.outer_radius, outer, 0.001, "rim outer")
	assert_eq(disk.entity_tint, entity, "disk entity tint")
	assert_eq(disk.archetype_tint, archetype, "disk archetype tint")


func test_a_plain_skill_node_renders_as_before() -> void:
	_assert_look(_composite(SKILL_NODE), 24.0, 28.0, 32.0,
		Color.WHITE, Color(0.4117647, 0.4117647, 0.4117647, 1))


func test_the_natural_xp_keystone_renders_as_before() -> void:
	_assert_look(_composite(NATURAL_XP), 32.0, 36.0, 40.0,
		Color.WHITE, Color(0.2, 0.85, 0.35, 1))

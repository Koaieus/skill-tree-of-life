extends GutTest
## A host drives a [NodeVisualsComposite] through ONE [NodeLook] in an unsaved
## slot; the host's look wins whole over the composite's own, and the composite
## never writes either. See docs/domain/skillnode-visuals.md "Identity contract".

const CompositeScript := preload("res://skill_node/visuals/node_visuals_composite.gd")
const CompositeScene := preload("res://skill_node/visuals/node_visuals_composite.tscn")
const MenuNodeViewScene := preload("res://ui/frontmatter/menu_node_view.tscn")
const DISK_RIM_OVERLAP: float = CompositeScript.DISK_RIM_OVERLAP


## A fresh composite with its OWN look replaced by a fresh object — the scene's
## authored look is shared by every instance and must never be mutated.
func _composite_with_own(own: NodeLook) -> Node2D:
	var comp: Node2D = CompositeScene.instantiate()
	comp.look = own
	add_child_autofree(comp)
	return comp


func _look(radius: float, tint: Color, stake: int) -> NodeLook:
	var l := NodeLook.new()
	l.radius = radius
	l.inner_radius = radius - 8.0
	l.archetype_tint = tint
	l.stake_level = stake
	return l


func test_driven_look_wins_whole_and_leaves_the_own_look_alone() -> void:
	var own := _look(32.0, Color(0.2, 0.3, 0.4), 1)
	var comp := _composite_with_own(own)
	comp.driven_look = _look(40.0, Color(0.9, 0.1, 0.1), 3)
	var disk = comp.get_node("%InnerDisk")
	var rim = comp.get_node("%RimRing")
	assert_almost_eq(rim.outer_radius, 40.0, 0.001, "the rim takes the driven radius")
	assert_almost_eq(disk.radius, 40.0, 0.001, "the disk is configured with the driven radius")
	assert_almost_eq(disk.disk_radius, 32.0 + DISK_RIM_OVERLAP, 0.001)
	assert_eq(disk.archetype_tint, Color(0.9, 0.1, 0.1), "the driven tint reaches the disk")
	assert_eq(rim.fill_max, 3, "the driven stake reaches the rim dial")
	assert_almost_eq(own.radius, 32.0, 0.001, "the composite never writes its own look")
	assert_eq(own.archetype_tint, Color(0.2, 0.3, 0.4))
	assert_eq(own.stake_level, 1)


func test_mutating_the_driven_look_resyncs_with_no_further_call() -> void:
	var comp := _composite_with_own(_look(32.0, Color(0.2, 0.3, 0.4), 1))
	var driven := _look(40.0, Color(0.9, 0.1, 0.1), 1)
	comp.driven_look = driven
	driven.radius = 44.0
	driven.archetype_tint = Color(0.1, 0.9, 0.1)
	driven.stake_level = 2
	driven.allocation_level = 1
	var rim = comp.get_node("%RimRing")
	assert_almost_eq(rim.outer_radius, 44.0, 0.001)
	assert_eq(rim.archetype_tint, Color(0.1, 0.9, 0.1))
	assert_eq(rim.fill_max, 2)
	assert_eq(rim.fill_current, 1)
	assert_true(comp.allocated, "allocated is derived from the look's allocation level")
	assert_true(rim.allocated)


func test_clearing_the_driven_look_returns_to_the_own_look() -> void:
	var comp := _composite_with_own(_look(32.0, Color(0.2, 0.3, 0.4), 1))
	var driven := _look(40.0, Color(0.9, 0.1, 0.1), 3)
	comp.driven_look = driven
	comp.driven_look = null
	var rim = comp.get_node("%RimRing")
	assert_almost_eq(rim.outer_radius, 32.0, 0.001)
	assert_eq(rim.archetype_tint, Color(0.2, 0.3, 0.4))
	assert_eq(rim.fill_max, 1)
	driven.radius = 50.0
	assert_almost_eq(rim.outer_radius, 32.0, 0.001, "a released look no longer drives")


func test_an_undriven_composite_forwards_its_own_look() -> void:
	var comp := _composite_with_own(_look(36.0, Color(0.5, 0.5, 0.1), 2))
	var rim = comp.get_node("%RimRing")
	assert_almost_eq(rim.outer_radius, 36.0, 0.001)
	assert_almost_eq(rim.inner_radius, 28.0, 0.001)
	assert_eq(rim.archetype_tint, Color(0.5, 0.5, 0.1))
	assert_eq(rim.fill_max, 2)
	assert_almost_eq(comp.radius, 36.0, 0.001, "the inherited radius carries the effective value")


func test_a_null_look_draws_with_node_look_defaults() -> void:
	var comp := _composite_with_own(null)
	var defaults := NodeLook.new()
	var rim = comp.get_node("%RimRing")
	var disk = comp.get_node("%InnerDisk")
	assert_almost_eq(rim.outer_radius, defaults.radius, 0.001)
	assert_almost_eq(rim.inner_radius, defaults.inner_radius, 0.001)
	assert_almost_eq(rim.crest_r, defaults.crest_r, 0.001)
	assert_eq(disk.entity_tint, defaults.entity_tint)
	assert_eq(disk.archetype_tint, defaults.archetype_tint)
	assert_eq(rim.fill_max, defaults.stake_level)
	assert_null(comp.look, "the fallback is private, never written into the saved slot")


## Values an unbranded menu node rendered before the look existed: the
## composite script's defaults, since neither scene authors them.
func test_an_unbranded_menu_node_keeps_the_composite_defaults() -> void:
	var view: MenuNodeView = MenuNodeViewScene.instantiate()
	add_child_autofree(view)
	var comp := view.get_node("%Visuals")
	var rim = comp.get_node("%RimRing")
	var disk = comp.get_node("%InnerDisk")
	assert_eq(disk.entity_tint, Color(0.291, 0.5892, 1.0))
	assert_eq(disk.archetype_tint, Color(0.65, 0.67, 0.72))
	assert_eq(rim.fill_max, 1)
	assert_almost_eq(rim.crest_r, 0.0, 0.001)
	assert_eq(view.display_color(), Color(0.65, 0.67, 0.72))


func test_the_fan_out_finishes_when_a_look_is_driven() -> void:
	var comp := _composite_with_own(NodeLook.new())
	var driven := NodeLook.new()
	comp.driven_look = driven
	driven.entity_tint = Color(0.3, 0.3, 0.3)
	driven.allocation_level = 1
	assert_eq(comp.entity_tint, Color(0.3, 0.3, 0.3), "the fan-out ran and returned")


func test_setting_a_field_to_its_current_value_does_not_emit_changed() -> void:
	var l := NodeLook.new()
	watch_signals(l)
	l.radius = l.radius
	l.inner_radius = l.inner_radius
	l.crest_r = l.crest_r
	l.entity_tint = l.entity_tint
	l.archetype_tint = l.archetype_tint
	l.stake_level = l.stake_level
	l.allocation_level = l.allocation_level
	assert_signal_not_emitted(l, "changed")
	l.radius = 40.0
	assert_signal_emit_count(l, "changed", 1)

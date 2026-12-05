extends GutTest

## The allocation readout's text — one pure function formats M/N everywhere:
## "M/N" idle, "M/N → T, k/K turns" while channelling. And the stats panel it
## left: no allocation-cap row, no ceiling row, no channel row.

const _PANEL_SCENE := preload("res://ui/tooltip_fan/panels/node_stats_panel.tscn")


func test_idle_node_reads_fill_over_cap() -> void:
	assert_eq(GrantedModifiersRoot.allocation_text(0, 1, 0, 0, 2), "0/1")
	assert_eq(GrantedModifiersRoot.allocation_text(1, 2, 0, 0, 2), "1/2",
			"idle is still a readout — never empty")


func test_stake_channel_reads_fill_cap_target_and_turns() -> void:
	assert_eq(GrantedModifiersRoot.allocation_text(1, 2, 3, 1, 2), "1/2 → 3, 1/2 turns")


func test_extract_channel_reads_the_lower_target() -> void:
	assert_eq(GrantedModifiersRoot.allocation_text(2, 3, 2, 0, 3), "2/3 → 2, 0/3 turns")


func test_unknown_turn_count_drops_the_counter() -> void:
	assert_eq(GrantedModifiersRoot.allocation_text(1, 2, 3, 1, 0), "1/2 → 3",
			"no AllocationSystem bound → no K to show, never a guessed one")


func test_stats_panel_shows_no_cap_ceiling_or_channel_row() -> void:
	var world := TestWorld.create(self)
	var node := world.add_node(&"N0")
	node.stake_level = 3
	node.allocation_level = 2
	node.channel_target = 4
	var panel := _PANEL_SCENE.instantiate() as NodeStatsPanel
	add_child_autofree(panel)
	panel.bind(node, world.graph)
	for label in panel.find_children("*", "Label", true, false):
		var text := (label as Label).text
		assert_false(text.containsn("stake"), "no stake wording: '%s'" % text)
		assert_false(text.containsn("allocation"), "the cap lives in the roots slab: '%s'" % text)
		assert_false(text.contains("→"), "no channel row: '%s'" % text)

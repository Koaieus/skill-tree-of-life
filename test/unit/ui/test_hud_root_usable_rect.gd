extends GutTest

## [method HudRoot.usable_rect] — the screen the HUD leaves free for world
## overlays (the tooltip fan's keep-in). It is the HUD's own rect minus the
## docked chrome on each side, so it must sit strictly inside on every side
## that carries chrome.

const _HUD_ROOT := preload("res://ui/hud/hud_root.tscn")

var _hud: HudRoot


func before_each() -> void:
	_hud = _HUD_ROOT.instantiate()
	add_child_autofree(_hud)
	# Two frames: containers sort their children on the first.
	await get_tree().process_frame
	await get_tree().process_frame


func test_usable_rect_excludes_the_docked_chrome() -> void:
	var whole := _hud.get_global_rect()
	var usable := _hud.usable_rect()
	assert_true(usable.has_area(), "the chrome leaves some screen free: %s" % usable)
	assert_gt(usable.position.x, _hud.left_column_slot.get_global_rect().end.x - 0.5,
			"left edge clears the left column")
	assert_gt(usable.position.y, _hud.xp_track.get_global_rect().end.y - 0.5,
			"top edge clears the top strip")
	assert_lt(usable.end.x, _hud.combat_readout.get_global_rect().position.x + 0.5,
			"right edge clears the combat readout")
	assert_lt(usable.end.y, _hud.command_tray.get_global_rect().position.y + 0.5,
			"bottom edge clears the command tray")
	assert_lt(usable.end.y, _hud.minimap_panel.get_global_rect().position.y + 0.5,
			"bottom edge clears the minimap")
	assert_true(whole.encloses(usable), "and never reaches past the HUD itself")


## The pinned-node inspector card docks under the combat readout, flush with
## the right margin, at any HUD size — never hanging past the window edge.
func _assert_card_docked(label: String) -> void:
	var card := _hud.node_inspector_card.get_global_rect()
	var readout := _hud.combat_readout.get_global_rect()
	var margin := float(_hud.get_node("MarginContainer").get_theme_constant(&"margin_right"))
	var inner := _hud.get_global_rect().grow(-margin)
	assert_true(card.has_area(), "%s: the card has a size: %s" % [label, card])
	assert_true(inner.encloses(card),
			"%s: card %s sits inside the margined HUD %s" % [label, card, inner])
	assert_almost_eq(card.end.x, inner.end.x, 0.5,
			"%s: card is flush with the right margin" % label)
	assert_false(card.intersects(readout),
			"%s: card %s does not overlap the readout %s" % [label, card, readout])
	assert_gt(card.position.y, readout.end.y - 0.5, "%s: card sits below the readout" % label)


func _show_card_at(hud_size: Vector2) -> void:
	_hud.size = hud_size
	_hud.node_inspector_card.visible = true
	await get_tree().process_frame
	await get_tree().process_frame


func test_inspector_card_is_docked_on_screen_at_default_size() -> void:
	await _show_card_at(_hud.size)
	_assert_card_docked("default")


func test_inspector_card_is_docked_on_screen_at_a_small_window() -> void:
	await _show_card_at(Vector2(1280, 720))
	_assert_card_docked("1280x720")


func test_usable_rect_clears_the_visible_inspector_card() -> void:
	# A card wider than the readout (a long node name): only the card itself
	# can then bound the right edge.
	_hud.node_inspector_card.custom_minimum_size.x = 600.0
	await _show_card_at(_hud.size)
	assert_lt(_hud.usable_rect().end.x,
			_hud.node_inspector_card.get_global_rect().position.x + 0.5,
			"right edge clears the pinned-node inspector card")

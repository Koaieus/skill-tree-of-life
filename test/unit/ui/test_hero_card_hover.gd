extends GutTest
## HeroSigilCard is a button: the pointer anywhere on it swells the portrait's
## hover halo, crossing onto a child keeps it, leaving the card cools it.

const _SCENE := preload("res://ui/hud/hero_sigil_card/hero_sigil_card.tscn")

var _vp: SubViewport
var _card: HeroSigilCard


func before_each() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(600, 300)
	_vp.handle_input_locally = true
	_vp.gui_embed_subwindows = true
	add_child_autofree(_vp)
	_card = _SCENE.instantiate()
	_card.position = Vector2(20, 20)
	_card.hover_fade_s = 0.0
	_vp.add_child(_card)
	await wait_physics_frames(2)


func _move(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	_vp.push_input(ev, true)
	await wait_physics_frames(2)


func test_hovering_the_card_lights_the_portrait_halo() -> void:
	var halo := _card.get_node("%HoverHalo") as EmblemHalo
	assert_false(_card.is_hot())
	assert_eq(halo.strength, 0.0, "cold at rest")
	await _move(_card.position + Vector2(40, 40))
	assert_true(_card.is_hot(), "the pointer on the portrait heats the card")
	assert_eq(halo.strength, 1.0)
	var gauge := _card.get_node("%HealthGauge") as Control
	await _move(gauge.get_global_rect().get_center())
	assert_true(_card.is_hot(), "crossing onto a child is still on the card")
	await _move(Vector2(590, 290))
	assert_false(_card.is_hot(), "leaving the card cools it")
	assert_eq(halo.strength, 0.0)

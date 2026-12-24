extends GutTest

## `shared()` reads its file once and holds what it read: every later call is
## the same instance, with nobody else keeping a reference in between. The
## ids are compared, not the objects: a variable here would itself hold the
## resource and hide a second read.


func _assert_held(shared: Callable, path: String) -> void:
	var first: int = shared.call().get_instance_id()
	assert_true(is_instance_id_valid(first), "%s outlives the call that read it" % path)
	assert_eq(shared.call().get_instance_id(), first, "%s is read once" % path)
	assert_eq(load(path).get_instance_id(), first,
			"%s is held as the cached resource, the one an inspector edits" % path)


func test_the_element_roster_is_held() -> void:
	_assert_held(ElementRoster.shared, ElementRoster.PATH)


func test_the_status_roster_is_held() -> void:
	_assert_held(StatusRoster.shared, StatusRoster.PATH)


func test_the_terrain_rules_are_held() -> void:
	_assert_held(TerrainRules.shared, TerrainRules.PATH)


func test_the_aspect_roster_is_held() -> void:
	_assert_held(AspectRoster.shared, AspectRoster.PATH)


func test_the_identity_roster_is_held() -> void:
	_assert_held(IdentityRoster.shared, IdentityRoster.PATH)


func test_the_badge_frames_are_held() -> void:
	_assert_held(BadgeFrames.shared, BadgeFrames.PATH)

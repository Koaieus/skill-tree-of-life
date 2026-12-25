extends GutTest

## The element roster mirrors `elements/defs/` and each Element holds what
## #1793 authors (`docs/domain/elements.md`): facets on the element identity,
## ascending bands, the travel verbs, light and the decay knobs.

const DEFS_DIR := "res://elements/defs/"
const _POISON := preload("res://effects/status/poison.tres")
## element → [terrain id, school id, primed band id, overflow band id or &"", verb]
const _SHAPE := {
	&"fire": [&"heat", &"strength", &"burning", &"", ElementBand.Travel.SPREADS],
	&"ice": [&"cold", &"dexterity", &"frozen", &"deep_freeze", ElementBand.Travel.ENDS],
	&"lightning": [&"charge", &"intelligence", &"shocked", &"", ElementBand.Travel.CONDUCTS],
}


func _elements() -> Array[Element]:
	var out: Array[Element] = []
	var roster := ElementRoster.shared()
	assert_not_null(roster, "element_roster.tres loads")
	if roster != null:
		out = roster.elements
	return out


func test_roster_lists_every_def_in_the_directory() -> void:
	var listed := {}
	for element in _elements():
		assert_not_null(element)
		listed[element.resource_path] = true
	var on_disk := PackedStringArray()
	for file in DirAccess.get_files_at(DEFS_DIR):
		if file.ends_with(".tres"):
			on_disk.append(DEFS_DIR + file)
	assert_eq(on_disk.size(), 3, "three elements authored")
	for path in on_disk:
		assert_true(listed.has(path), "%s is on the roster" % path)
	assert_eq(listed.size(), on_disk.size(), "roster lists nothing else")


func test_ids_unique_and_lookups_resolve() -> void:
	var roster := ElementRoster.shared()
	assert_not_null(roster)
	if roster == null:
		return
	var seen := {}
	for element in roster.elements:
		var id := element.id()
		assert_false(seen.has(id), "id %s unique" % id)
		seen[id] = true
		assert_eq(roster.by_id(id), element, "by_id(%s)" % id)
		assert_not_null(element.stat, "%s has a count stat" % id)
		if element.stat != null:
			assert_eq(roster.for_stat(element.stat.id), element, "for_stat(%s)" % element.stat.id)
		assert_not_null(element.terrain, "%s has a terrain stack" % id)
		assert_eq(roster.for_status(element.terrain), element, "for_status(terrain of %s)" % id)
		for mover in element.movers:
			assert_eq(roster.for_status(mover), element, "for_status(mover of %s)" % id)
	assert_eq(seen.size(), _SHAPE.size(), "fire, ice, lightning")
	assert_null(roster.by_id(&"no_such_element"))
	assert_null(roster.for_stat(&"no_such_stat"))
	assert_null(roster.for_status(_POISON), "an aspect's status is no member")
	assert_null(roster.for_status(null))


func test_every_facet_carries_the_element_identity() -> void:
	for element in _elements():
		var id := element.id()
		assert_eq(element.identity.kind, Identity.Kind.ELEMENT, "%s is Kind.ELEMENT" % id)
		assert_eq(element.stat.identity, element.identity, "%s: count stat identity" % id)
		assert_eq(element.stat.role, StatDef.Role.COUNT, "%s: count stat is the COUNT facet" % id)
		assert_eq(element.stat.id, StringName("%s_element" % id), "%s: count stat id" % id)
		assert_eq(element.stat.display_name, "%s attunement" % element.identity.noun, "%s: count display" % id)
		assert_true(element.stat.parent_ids.is_empty(), "%s: count has no family parent" % id)
		assert_eq(element.terrain.identity.kind, Identity.Kind.ELEMENT, "%s: terrain is Kind.ELEMENT" % id)
		assert_eq(element.terrain.id, _SHAPE[id][0], "%s: terrain stack" % id)
		assert_eq(element.school.kind, Identity.Kind.ATTRIBUTE, "%s: school is an attribute" % id)
		assert_eq(element.school.id, _SHAPE[id][1], "%s: school" % id)
		for band in element.bands:
			if band.identity != null:
				assert_eq(band.identity.kind, Identity.Kind.ELEMENT, "%s: band identity kind" % id)


func test_bands_ascend_and_only_the_last_is_at_cap() -> void:
	for element in _elements():
		var id := element.id()
		var bands := element.bands
		assert_eq(bands.size(), 2, "%s: a primed band and an overflow band" % id)
		for i in bands.size():
			assert_gte(bands[i].threshold_multiple, 1, "%s band %d multiple" % [id, i])
			if i > 0:
				assert_gte(bands[i].threshold_multiple, bands[i - 1].threshold_multiple,
						"%s band %d ascends" % [id, i])
			assert_eq(bands[i].at_cap, i == bands.size() - 1, "%s band %d at_cap only last" % [id, i])
		if not bands.is_empty():
			assert_eq(bands[0].threshold_multiple, 1, "%s primes at ×1" % id)


## Fire's Burning band holds Burning's disc (#1800), a [DiscGoOff], and its
## overflow band holds the same instance (acceptance 5c, a lead call).
## Lightning's Shocked band holds its arc (#1806), an [EdgeGoOff], shared the
## same way. Ice alone authors an admits: one [FrozenAdmits] on both its bands.
func test_fire_and_lightning_hold_their_go_offs_and_only_ice_authors_admits() -> void:
	for element in _elements():
		if element.id() == &"ice":
			assert_true(element.bands[0].admits is FrozenAdmits, "ice: Frozen's band holds a FrozenAdmits")
			assert_true(is_same(element.bands[-1].admits, element.bands[0].admits),
					"ice: Deep freeze holds Frozen's instance")
		for band in element.bands:
			if element.id() != &"ice":
				assert_null(band.admits, "%s: no admits" % element.id())
			if element.id() == &"ice":
				assert_null(band.go_off, "ice: no go_off")
		if element.id() == &"lightning":
			assert_true(element.bands[0].go_off is EdgeGoOff, "lightning: Shocked's band holds an EdgeGoOff")
			assert_true(is_same(element.bands[-1].go_off, element.bands[0].go_off),
					"lightning: the overflow band shares Shocked's instance")
		if element.id() == &"fire":
			assert_true(element.bands[0].go_off is DiscGoOff, "fire: Burning's band holds a DiscGoOff")
			assert_true(is_same(element.bands[-1].go_off, element.bands[0].go_off),
					"fire: the overflow band holds Burning's instance")


## The overflow band keeps its primed band's verb (lead call, tentative: this
## test alone moves if the owner rules otherwise).
func test_travel_verbs_and_band_identities() -> void:
	for element in _elements():
		var id := element.id()
		if element.bands.size() < 2:
			continue
		var primed := element.bands[0]
		var overflow := element.bands[1]
		assert_eq(primed.identity.id if primed.identity else &"", _SHAPE[id][2], "%s primed band" % id)
		assert_eq(overflow.identity.id if overflow.identity else &"", _SHAPE[id][3], "%s overflow band" % id)
		assert_eq(primed.travel, _SHAPE[id][4], "%s primed verb" % id)
		assert_eq(overflow.travel, primed.travel, "%s overflow keeps the primed verb" % id)


func test_burning_lights_and_no_ice_or_lightning_band_does() -> void:
	var roster := ElementRoster.shared()
	assert_not_null(roster)
	if roster == null:
		return
	assert_true(roster.by_id(&"fire").bands[0].light, "Burning is a light source")
	for id in [&"ice", &"lightning"]:
		for band in roster.by_id(id).bands:
			assert_false(band.light, "%s band lights nothing" % id)


func test_decay_rates() -> void:
	for element in _elements():
		var id := element.id()
		assert_eq(element.decay_per_world_turn, 1, "%s decays 1 below its first band" % id)
		if element.bands.size() < 2:
			continue
		assert_gte(element.bands[1].decay_per_world_turn, element.bands[0].decay_per_world_turn,
				"%s: overflow decays at least as fast as its primed band" % id)


func test_every_element_has_its_own_arrow_look() -> void:
	for element in _elements():
		var id := element.id()
		assert_not_null(element.arrow_look, "%s has an arrow look" % id)
		if element.arrow_look != null:
			assert_eq(element.arrow_look.resource_path,
					"res://ui/vfx/projectile/visual/arrows/%s_arrow.tscn" % id, "%s: its look" % id)


## The part an arrow with its own look gains under stacks is the very scene the
## element's full look holds, so the two never drift apart.
func test_every_arrow_look_holds_the_elements_own_part() -> void:
	for element in _elements():
		var id := element.id()
		if element.arrow_look == null:
			continue
		assert_not_null(element.arrow_part, "%s names an arrow part" % id)
		if element.arrow_part == null:
			continue
		var part: Node = autofree(element.arrow_part.instantiate())
		assert_true(part is ArrowPart and (part as ArrowPart).element_part, "%s: a flagged ArrowPart" % id)
		var look: Node = autofree(element.arrow_look.instantiate())
		var held := look.get_children().filter(func(c: Node) -> bool:
			return c is ArrowPart and (c as ArrowPart).element_part)
		assert_eq(held.size(), 1, "%s: one element part in the full look" % id)
		if held.size() == 1:
			assert_eq((held[0] as Node).scene_file_path, element.arrow_part.resource_path, "%s: the same scene" % id)

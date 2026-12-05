extends GutTest
## RingSilhouette: the hero card's read-only wheel entries and rim sector,
## built from the shipped ring's RingTable and a `ring_spent` list.

var _table: RingTable


func before_each() -> void:
	var system: RingSystem = add_child_autofree(RingSystem.new())
	_table = system.table()


func _value_of(entries: Array[AspectWheelEntry], id: StringName) -> int:
	for e in entries:
		if e.id == id:
			return e.value
	fail_test("no entry for %s" % id)
	return -1


func _spent(names: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for n in names:
		out.append(StringName(n))
	return out


func test_no_cells_gives_one_empty_entry_per_aspect() -> void:
	var entries := RingSilhouette.entries(_table, _spent([]))
	assert_eq(entries.size(), 12)
	var ids := {}
	for e in entries:
		assert_eq(e.value, 0, "%s starts empty" % e.id)
		assert_not_null(e.identity, "%s carries its identity" % e.id)
		assert_false(e.hub_text.is_empty(), "%s names itself on hover" % e.id)
		ids[e.id] = true
	assert_eq(ids.size(), 12, "one entry per distinct aspect")


func test_entries_follow_ring_order() -> void:
	var entries := RingSilhouette.entries(_table, _spent([]))
	assert_eq(entries[0].id, &"bleeding")
	assert_eq(entries[1].id, &"weakness")


func test_bought_tiers_fill_their_aspect() -> void:
	var t1 := RingSilhouette.entries(_table, _spent(["BleedingT1"]))
	var both := RingSilhouette.entries(_table, _spent(["BleedingT1", "BleedingT2"]))
	assert_gt(_value_of(both, &"bleeding"), _value_of(both, &"weakness"))
	assert_gt(_value_of(both, &"bleeding"), _value_of(t1, &"bleeding"), "T2 fuller than T1")
	assert_gt(_value_of(t1, &"bleeding"), 0)


func test_dominant_sector_is_none_with_nothing_bought() -> void:
	assert_null(RingSilhouette.dominant_sector(_table, _spent([])))


func test_dominant_sector_has_most_bought_cells() -> void:
	var s := RingSilhouette.dominant_sector(_table, _spent(["BleedingT1", "PoisonT1", "PoisonT2"]))
	assert_not_null(s)
	assert_eq(s.id if s != null else &"", &"dexterity")


func test_dominant_sector_tie_breaks_str_dex_int_con_per_wis() -> void:
	var s := RingSilhouette.dominant_sector(_table, _spent(["PoisonT1", "BleedingT1"]))
	assert_eq(s.id if s != null else &"", &"strength")
	s = RingSilhouette.dominant_sector(_table, _spent(["CorruptionT1", "WitherT1", "ScoutT1"]))
	assert_eq(s.id if s != null else &"", &"constitution", "CON before PER before WIS")


# ── arcs: the emblem rim's segments ──────────────────────────────────────────

func _arcs(names: Array, min_arc := 20.0, gap := 6.0) -> Array[RingArc]:
	return RingSilhouette.arcs(RingSilhouette.entries(_table, _spent(names)), min_arc, gap)


func test_nothing_bought_gives_no_arcs() -> void:
	assert_eq(_arcs([]).size(), 0)


func test_one_aspect_takes_the_whole_rim_without_a_gap() -> void:
	var arcs := _arcs(["BleedingT1"])
	assert_eq(arcs.size(), 1)
	assert_almost_eq(arcs[0].sweep(), 360.0, 0.001)
	assert_eq(arcs[0].identity.noun, "Bleeding")


func test_arcs_and_gaps_fill_the_rim_in_ring_order() -> void:
	var arcs := _arcs(["PoisonT1", "BleedingT1", "PoisonT2"], 20.0, 6.0)
	assert_eq(arcs.size(), 2, "one arc per invested aspect, none for the other ten")
	var total := 0.0
	for a in arcs:
		total += a.sweep() + 6.0
	assert_almost_eq(total, 360.0, 0.001)
	assert_almost_eq(arcs[0].start_deg, 0.0, 0.001)
	assert_almost_eq(arcs[1].start_deg, arcs[0].end_deg + 6.0, 0.001)
	var order: Array[StringName] = []
	for e in RingSilhouette.entries(_table, _spent(["PoisonT1", "BleedingT1"])):
		if e.value > 0:
			order.append(e.id)
	assert_eq([arcs[0].id, arcs[1].id], [order[0], order[1]], "ring order, not purchase order")


func test_sweep_is_the_floor_plus_a_share_of_the_rest() -> void:
	# Bleeding 1, Poison 1 + 2 = 3; usable = 360 - 2 * 6 = 348; spare = 348 - 2 * 20 = 308.
	var by_noun := {}
	for a in _arcs(["BleedingT1", "PoisonT1", "PoisonT2"], 20.0, 6.0):
		by_noun[a.identity.noun] = a
	assert_almost_eq(by_noun["Bleeding"].sweep(), 20.0 + 308.0 * 0.25, 0.001)
	assert_almost_eq(by_noun["Poison"].sweep(), 20.0 + 308.0 * 0.75, 0.001)
	assert_eq(by_noun["Poison"].value, 3)


func test_a_floor_too_big_for_the_rim_splits_it_evenly() -> void:
	var arcs := _arcs(["BleedingT1", "PoisonT1", "PoisonT2"], 300.0, 6.0)
	assert_almost_eq(arcs[0].sweep(), 174.0, 0.001)
	assert_almost_eq(arcs[1].sweep(), 174.0, 0.001)

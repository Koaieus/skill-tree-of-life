extends GutTest

## [ElementFields]: the forged shape and ride a plan carries, their wire form
## and the bill they run up; and a cast's bill
## ([method MagicAttackPlan.element_bill]), which holds forged points only.

const _SPARK: SpellDef = preload("res://attack/spell/defs/spark.tres")
const _LIGHTNING_BOLT: SpellDef = preload("res://attack/spell/defs/lightning_bolt.tres")
const _ICE: Identity = preload("res://identity/defs/ice.tres")


func _fields(shape: StringName, shape_points: int, ride: StringName, ride_points: int) -> ElementFields:
	var f := ElementFields.new()
	f.set_shape(shape, shape_points)
	f.set_ride(ride, ride_points)
	return f


func _cast_of(spell: SpellDef) -> MagicAttackPlan:
	var plan := MagicAttackPlan.new()
	plan.spell = spell
	plan.infusion = Infusion.innate(spell)
	return plan


## A spell whose Ice concentrate row is authored loaded: a built-in Ice shape.
func _ice_shaped_spell() -> SpellDef:
	var row := AspectIntake.new()
	row.identity = _ICE
	row.use = ConcentrateUse.new()
	row.innate = 2
	var spell := SpellDef.new()
	spell.intakes = [row] as Array[AspectIntake]
	return spell


# --- the bill ----------------------------------------------------------------

func test_a_shape_and_a_ride_of_one_element_bill_one_summed_line() -> void:
	var bill := _fields(&"fire", 2, &"fire", 1).bill()
	assert_eq(bill, {&"fire": 3} as Dictionary[StringName, int])


func test_a_shape_and_a_ride_of_two_elements_bill_a_line_each() -> void:
	var bill := _fields(&"lightning", 3, &"fire", 2).bill()
	assert_eq(bill, {&"lightning": 3, &"fire": 2} as Dictionary[StringName, int])


func test_nothing_forged_bills_nothing() -> void:
	assert_eq(ElementFields.new().bill().size(), 0)


func test_a_cleared_field_leaves_no_zero_line() -> void:
	var f := _fields(&"ice", 2, &"fire", 1)
	f.set_shape(&"ice", 0)
	assert_eq(f.bill(), {&"fire": 1} as Dictionary[StringName, int])


# --- the fields and their wire form ------------------------------------------

func test_a_field_takes_an_element_and_positive_points_only() -> void:
	var f := _fields(&"poison", 2, &"fire", 0)
	assert_eq(f.shape_element, &"", "an aspect never fills a field")
	assert_eq(f.shape_points, 0)
	assert_eq(f.ride_element, &"", "nor do zero points")
	assert_eq(f.spent_on(&"fire"), 0)


func test_the_wire_form_round_trips_the_fields() -> void:
	var sent := _fields(&"lightning", 3, &"fire", 2)
	var back := ElementFields.new()
	back.read(sent.to_dict())
	assert_eq(back.shape_element, &"lightning")
	assert_eq(back.shape_points, 3)
	assert_eq(back.ride_element, &"fire")
	assert_eq(back.ride_points, 2)
	assert_eq(back.bill(), sent.bill())
	assert_eq(sent.bill().size(), 2, "and the bill it round-trips is the forged one")


func test_the_wire_form_omits_an_unset_field() -> void:
	assert_eq(ElementFields.new().to_dict(), {})
	assert_eq(_fields(&"", 0, &"ice", 2).to_dict(), {"ride": {"id": "ice", "points": 2}})


func test_infusion_ships_the_form_it_always_did() -> void:
	var inf := Infusion.innate(_SPARK)
	inf.set_shape(&"lightning", 3)
	inf.set_ride(&"fire", 2)
	assert_eq(inf.fields_to_dict(), {
		"shape": {"id": "lightning", "points": 3},
		"ride": {"id": "fire", "points": 2},
	})
	var back := Infusion.innate(_SPARK)
	back.read_fields(inf.fields_to_dict())
	assert_eq(back.spent_on(&"lightning"), 3)
	assert_eq(back.spent_on(&"fire"), 2)


# --- a cast's bill: forged points only ---------------------------------------

func test_a_base_plan_bills_nothing() -> void:
	assert_eq(MeleeAttackPlan.new().element_bill().size(), 0)
	assert_eq(RangedAttackPlan.new().element_bill().size(), 0)


func test_a_spell_cast_as_authored_bills_nothing_for_its_built_in_ride() -> void:
	var ride := Infusion.innate_ride_of(_LIGHTNING_BOLT)
	assert_true(Infusion.is_element(ride), "fixture: Lightning Bolt carries a built-in ride")
	var plan := _cast_of(_LIGHTNING_BOLT)
	assert_gt(plan.infusion.load_of(_LIGHTNING_BOLT).get(ride, 0), 0, "fixture: and it is loaded")
	assert_eq(plan.element_bill().size(), 0, "a built-in ride is never billed")


func test_a_spell_cast_as_authored_bills_nothing_for_its_built_in_ice_shape() -> void:
	var spell := _ice_shaped_spell()
	var plan := _cast_of(spell)
	assert_eq(plan.infusion.shape_of(spell), &"ice", "fixture: the spell is Ice-shaped as authored")
	assert_gt(plan.infusion.shape_load(spell), 0, "fixture: and its shape is loaded")
	assert_eq(plan.element_bill().size(), 0, "a built-in shape is never billed")


func test_points_forged_on_the_built_in_ride_are_billed() -> void:
	var ride := Infusion.innate_ride_of(_LIGHTNING_BOLT)
	var plan := _cast_of(_LIGHTNING_BOLT)
	plan.set_ride(ride, 2)
	assert_eq(plan.element_bill(), {ride: 2} as Dictionary[StringName, int],
			"the forged points, not the built-in load under them")

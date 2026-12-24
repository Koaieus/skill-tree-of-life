class_name ElementFields
extends RefCounted

## The element points one attack forges: a **shape** element and a **ride**
## element, each with the points forged into it. Every attack mode that forges
## elements holds one on its plan. It stores the two fields, ships them and
## adds up their [method bill]; what a shape or a ride does is the plan's.
## `&""` or 0 = none.

## The most points [method read] takes into one field. A safety bound, not a
## tunable: far past any pool, so a bill it cuts is still unpayable, and small
## enough that two fields and a swing's temps sum without wrapping.
const MAX_READ_POINTS := 1 << 30

var shape_element: StringName = &""
var shape_points: int = 0
var ride_element: StringName = &""
var ride_points: int = 0


## True iff [param id] names an [Element] (`&"fire"`, `&"ice"`, `&"lightning"`).
static func is_element(id: StringName) -> bool:
	return not id.is_empty() and ElementRoster.shared().by_id(id) != null


## Forge [param points_in] of element [param id] as the shape; an empty id, an
## id that names no [Element] (an aspect never fills a field) or non-positive
## points clears it.
func set_shape(id: StringName, points_in: int) -> void:
	var on := is_element(id) and points_in > 0
	shape_element = id if on else &""
	shape_points = points_in if on else 0


## Forge [param points_in] of element [param id] as the ride; cleared as
## [method set_shape] is.
func set_ride(id: StringName, points_in: int) -> void:
	var on := is_element(id) and points_in > 0
	ride_element = id if on else &""
	ride_points = points_in if on else 0


## The shape's [Element], or null when none is forged.
func forged_shape() -> Element:
	return ElementRoster.shared().by_id(shape_element) if shape_points > 0 else null


## Forged points on [param element]: the shape's if it is that element plus the
## ride's if it is.
func spent_on(element: StringName) -> int:
	var out := 0
	if shape_points > 0 and shape_element == element:
		out += shape_points
	if ride_points > 0 and ride_element == element:
		out += ride_points
	return out


## What these fields cost, element id to forged points: one line per element a
## field names ([method spent_on], so a shape and a ride of one element sum),
## no zero lines. The form [method ElementPool.can_pay] and
## [method ElementPool.pay] take.
func bill() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for element: StringName in [shape_element, ride_element]:
		var points := spent_on(element)
		if points > 0:
			out[element] = points
	return out


## The two fields as wire/memory form: `"shape"` and `"ride"`, each
## `{id, points}`, each only when set.
func to_dict() -> Dictionary:
	var d := {}
	if shape_points > 0:
		d["shape"] = {"id": String(shape_element), "points": shape_points}
	if ride_points > 0:
		d["ride"] = {"id": String(ride_element), "points": ride_points}
	return d


## Read [method to_dict]'s form back, through the two setters: an absent or
## non-element entry leaves its field clear, as non-positive points do. Points
## past [constant MAX_READ_POINTS] are read as that many.
func read(d: Dictionary) -> void:
	var shape: Dictionary = d.get("shape", {}) as Dictionary
	var ride: Dictionary = d.get("ride", {}) as Dictionary
	set_shape(StringName(shape.get("id", "")), mini(int(shape.get("points", 0)), MAX_READ_POINTS))
	set_ride(StringName(ride.get("id", "")), mini(int(ride.get("points", 0)), MAX_READ_POINTS))

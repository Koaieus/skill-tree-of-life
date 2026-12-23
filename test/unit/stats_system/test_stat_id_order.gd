extends GutTest

## Stat ids are listed in the order of their text. A [StringName] sorts by its
## interned pointer, a fact of one process, so a host's snapshot and a peer's
## would list one board differently. The ids here are first interned in a
## shuffled order: pointer order can follow neither mint order nor text order.

const COUNT := 48
const PARENT := &"_order_parent"

var _minted: Array[StringName] = []
var _want: Array[String] = []


func before_each() -> void:
	_minted.clear()
	_want.clear()
	_register(PARENT, [])
	for i in COUNT:
		# 29 is coprime to COUNT: a permutation, neither ascending nor descending.
		var id := StringName("_order_%02d" % ((i * 29 + 5) % COUNT))
		_register(id, [PARENT])
		_minted.append(id)
		_want.append(String(id))
	_want.sort()
	var by_pointer: Array[StringName] = _minted.duplicate()
	by_pointer.sort()
	assert_ne(by_pointer.map(func(id: StringName) -> String: return String(id)), _want,
			"fixture: pointer order is not text order in this process")


func after_each() -> void:
	for id in _minted:
		StatRegistry.unregister_def(id)
	StatRegistry.unregister_def(PARENT)


func _register(id: StringName, parents: Array[StringName]) -> void:
	var def := StatDef.new()
	def.id = id
	def.parent_ids = parents
	StatRegistry.register_def(def)


func _board() -> StatBoard:
	var board := StatBoard.new()
	for id in _minted:
		board.ensure_facet(id)
	return board


func _texts(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in ids:
		if String(id) in _want:
			out.append(String(id))
	return out


func test_a_boards_ids_are_listed_by_text() -> void:
	var board := _board()
	assert_eq(_texts(board.get_dynamic_stat_ids()), _want, "the minted ids")
	assert_eq(_texts(board.get_stat_ids()), _want, "every live id")


func test_the_wire_form_is_written_by_text() -> void:
	assert_eq(_texts(_board().to_dict().keys()), _want, "a snapshot's rows")


func test_the_registry_walks_its_defs_by_text() -> void:
	assert_eq(_texts(StatRegistry.children_of(PARENT)), _want, "the parent edges are accepted in id order")


func test_the_residency_report_is_by_text() -> void:
	var homeless := StatRegistry.check_residency()
	assert_push_error_count(COUNT + 1, "each throwaway def lives nowhere, the parent too")
	assert_eq(_texts(homeless), _want, "the ids that live nowhere")

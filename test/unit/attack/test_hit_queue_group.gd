extends GutTest

## What [method HitQueue.group] answers: every hit of one `schedule_index` in
## land order, landed or not, plus the rest of its last head's landing. The
## order is the one the crit stream is drawn in, so each case compares the
## whole list. The last test bounds the cost of asking once per index.

const _MANY := 4000
const _BUDGET_MS := 250.0


func _hit(schedule_index: int, hit_key: int = 0, is_head: bool = false) -> HitInstance:
	var h := HitInstance.new()
	h.schedule_index = schedule_index
	h.hit_key = hit_key
	h.is_head = is_head
	return h


func _queue(hits: Array[HitInstance]) -> HitQueue:
	return HitQueue.over(hits)


## Compares by identity and reports positions in [param all], which read better
## than object ids.
func _assert_group(queue: HitQueue, schedule_index: int, all: Array[HitInstance],
		expected: Array[HitInstance], text: String) -> void:
	var got: Array = queue.group(schedule_index).map(
			func(h: HitInstance) -> int: return all.find(h))
	var want: Array = expected.map(func(h: HitInstance) -> int: return all.find(h))
	assert_eq(got, want, text)


func test_every_hit_of_the_index_in_land_order_landed_or_not() -> void:
	var a := _hit(0)
	var b := _hit(1)
	var c := _hit(1)
	var d := _hit(1)
	# Filed out of land order: the queue sorts.
	var all: Array[HitInstance] = [b, c, a, d]
	var queue := _queue(all)
	_assert_group(queue, 1, all, [b, c, d], "nothing handed out")
	queue.next()
	queue.next()
	_assert_group(queue, 1, all, [b, c, d], "one of the group handed out")
	queue.next()
	queue.next()
	_assert_group(queue, 1, all, [b, c, d], "all of the group handed out")


func test_hits_of_other_indexes_are_left_out() -> void:
	var a := _hit(0)
	var b := _hit(1)
	var c := _hit(2)
	var all: Array[HitInstance] = [a, b, c]
	var queue := _queue(all)
	_assert_group(queue, 0, all, [a], "first index")
	_assert_group(queue, 1, all, [b], "middle index")
	_assert_group(queue, 2, all, [c], "last index")


func test_the_tail_is_the_last_heads_rows_up_to_the_next_head() -> void:
	var early := _hit(0, 4, true)
	var head := _hit(0, 5, true)
	var r1 := _hit(1, 5)
	var r2 := _hit(2, 5)
	var next_head := _hit(3, 5, true)
	var after := _hit(4, 5)
	var all: Array[HitInstance] = [early, head, r1, r2, next_head, after]
	var expected: Array[HitInstance] = [early, head, r1, r2]
	_assert_group(_queue(all), 0, all, expected, "asked before the group is handed out")
	# The drain asks with a hit in hand, and may have read past the group.
	for handed_out in [1, 2, 3, 6]:
		var queue := _queue(all.duplicate())
		for _i in handed_out:
			queue.next()
		_assert_group(queue, 0, all, expected, "asked with %d handed out" % handed_out)


func test_a_keyless_head_has_no_tail() -> void:
	var head := _hit(0, 0, true)
	var r := _hit(1, 0)
	var all: Array[HitInstance] = [head, r]
	_assert_group(_queue(all), 0, all, [head], "a key of 0 matches nothing")


func test_a_hit_of_another_key_ends_the_tail() -> void:
	var head := _hit(0, 5, true)
	var r := _hit(1, 5)
	var other := _hit(2, 6)
	var late := _hit(3, 5)
	var all: Array[HitInstance] = [head, r, other, late]
	_assert_group(_queue(all), 0, all, [head, r], "the run of the key is broken")


func test_a_pushed_hit_of_the_index_comes_before_the_tail() -> void:
	var head := _hit(0, 5, true)
	var own := _hit(0, 5)
	var r := _hit(1, 5)
	var pushed := _hit(0)
	var all: Array[HitInstance] = [head, own, r]
	var queue := _queue(all)
	queue.next()
	queue.push(pushed)
	_assert_group(queue, 0, all, [head, own, pushed, r], "own hits, pushed hit, tail")


## The late hit lands at the cursor, so the tail is read from behind it.
func test_a_hit_pushed_at_a_passed_index_is_in_its_index_group() -> void:
	var head := _hit(0, 5, true)
	var b := _hit(1, 5)
	var c := _hit(2, 5)
	var late := _hit(0)
	var all: Array[HitInstance] = [head, b, c]
	var queue := _queue(all)
	queue.next()
	queue.next()
	queue.push(late)
	_assert_group(queue, 0, all, [head, late, c], "unlanded, away from its group")
	assert_same(queue.next(), late, "it lands next")
	_assert_group(queue, 0, all, [head, late, c], "landed, away from its group")
	_assert_group(queue, 1, all, [b], "the index between them is untouched")


func test_an_index_no_hit_holds_is_empty() -> void:
	var all: Array[HitInstance] = [_hit(0), _hit(2)]
	var queue := _queue(all)
	assert_eq(queue.group(1).size(), 0, "a gap")
	assert_eq(queue.group(9).size(), 0, "past the end")
	var none: Array[HitInstance] = []
	assert_eq(_queue(none).group(0).size(), 0, "an empty queue")


## Keyed heads, so every call also looks up where its tail would start.
func test_asking_once_per_index_does_not_walk_the_queue_each_time() -> void:
	var all: Array[HitInstance] = []
	for i in _MANY:
		all.append(_hit(i, i + 1, true))
	var queue := _queue(all)
	var hits := 0
	var start := Time.get_ticks_usec()
	for i in _MANY:
		hits += queue.group(i).size()
	var ms := (Time.get_ticks_usec() - start) / 1000.0
	gut.p("%d group calls: %.1f ms" % [_MANY, ms])
	assert_eq(hits, _MANY, "each index answers its one hit")
	assert_lt(ms, _BUDGET_MS, "%d group calls inside the budget" % _MANY)

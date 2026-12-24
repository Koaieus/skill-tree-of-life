class_name HitQueue
extends RefCounted

## The open worklist [method OutcomeApplier.drain] lands from (#1797): the
## unlanded hits of one walk in land order, and a cursor at the next to land.
##
## Land order is `(schedule_index, insertion order)` — the structural key, never
## [member HitInstance.arrival_time] (#543 D2; see
## [method OutcomeApplier.in_arrival_order]); [method OutcomeApplier.drain]
## then holds a beat's aspect riders behind its other hits (ADR 0092). It is also the order the crit
## stream is drawn in ([method CritRoll.decide] runs inside each landing), so
## what this queue yields next is a determinism fact, not a style.
##
## [b]Open[/b]: a landing may [method push] more hits while the queue drains. A
## pushed hit joins the unlanded tail by the same key — after every unlanded
## hit of its own `schedule_index` and before the first of a greater one — and
## never ahead of the cursor: a hit pushed with an index the drain has already
## passed lands next. [HitGather] pushes a beat's copies (#1798).

## The record every hit that lands belongs to — the outcome's
## [member AttackOutcome.hits], by reference. [method push] appends here too,
## so the record keeps every hit that landed.
var record: Array[HitInstance] = []
## The hits in land order: [code][0, _cursor)[/code] already handed out,
## [code][_cursor, size)[/code] the unlanded tail, sorted by the land key.
var _order: Array[HitInstance] = []
var _cursor: int = 0
## `schedule_index` -> [code]Array[HitInstance][/code]: that index's hits in land
## order, landed or not. A hit is filed under the index it is queued with, so its
## `schedule_index` must not change while the queue lives
## ([method OutcomeSchedule.compile] writes it, and runs outside any drain).
var _groups: Dictionary = {}
## `schedule_index` -> the place in [member _order] just after the last hit of
## that index [method next] handed out. A handed-out hit never moves.
var _handed_ends: Dictionary = {}


## A queue over [param hits][code][from..][/code], in
## [method OutcomeApplier.in_arrival_order]; [param hits] is the record a
## [method push] appends to. [param from] > 0 is a spell wave: the hits before
## it landed with an earlier wave.
static func over(hits: Array[HitInstance], from: int = 0) -> HitQueue:
	var queue := HitQueue.new()
	queue.record = hits
	queue._order = OutcomeApplier.in_arrival_order(hits.slice(from))
	for hit in queue._order:
		queue._file(hit)
	return queue


func has_next() -> bool:
	return _cursor < _order.size()


## The next hit to land; moves the cursor past it.
func next() -> HitInstance:
	var hit := _order[_cursor]
	_cursor += 1
	_handed_ends[hit.schedule_index] = _cursor
	return hit


## Append [param hit] to the record and slot it into the unlanded tail by
## `(schedule_index, insertion order)`. A pushed hit is the newest entry, so
## it goes after every unlanded hit with an index no greater than its own.
func push(hit: HitInstance) -> void:
	record.append(hit)
	var at := _cursor
	while at < _order.size() and _order[at].schedule_index <= hit.schedule_index:
		at += 1
	_order.insert(at, hit)
	_file(hit)


## Every hit of [param schedule_index] in land order, landed or not, plus the
## rest of its last head's landing: the hits [HitGather] gathers, read at the
## group's first landing, before any of it lands. Ranged and melee compile one
## index per hit, so an arrow's riders sit in later groups; they still belong
## to its hit — the hits after the head that share its non-zero
## [member HitInstance.hit_key], up to the next head. Their own groups then
## hold no fresh head and gather nothing.
func group(schedule_index: int) -> Array[HitInstance]:
	var out: Array[HitInstance] = []
	if not _groups.has(schedule_index):
		return out
	out.append_array(_groups[schedule_index])
	var head: HitInstance = null
	for i in range(out.size() - 1, -1, -1):
		if out[i].is_head:
			head = out[i]
			break
	if head == null or head.hit_key == 0:
		return out
	for i in range(_end_of(schedule_index), _order.size()):
		var hit := _order[i]
		if hit.is_head or hit.hit_key != head.hit_key:
			break
		out.append(hit)
	return out


## Add [param hit] to its index's list. Appending keeps land order: a pushed hit
## lands after every hit of its own index already queued.
func _file(hit: HitInstance) -> void:
	if not _groups.has(hit.schedule_index):
		var fresh: Array[HitInstance] = []
		_groups[hit.schedule_index] = fresh
	_groups[hit.schedule_index].append(hit)


## The place in [member _order] just after the last hit of [param schedule_index],
## an index the queue holds: found by bisection when that hit is in the unlanded
## tail, which is sorted by index, else where [method next] left it.
func _end_of(schedule_index: int) -> int:
	var low := _cursor
	var high := _order.size()
	while low < high:
		var mid := (low + high) >> 1
		if _order[mid].schedule_index <= schedule_index:
			low = mid + 1
		else:
			high = mid
	if low > _cursor and _order[low - 1].schedule_index == schedule_index:
		return low
	return _handed_ends[schedule_index]

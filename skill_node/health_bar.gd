@tool
class_name HealthBar
extends ProgressBar

## Node combat health bar — shows the SkillNode's per-node HP pool (max vs
## current). Its show rule is a [ReadoutGate] (id `HEALTH_BAR`; AUTO wants
## `hp < max`, hover counts); an unallocated node has no pool, so no mode shows
## it. The status blips riding it answer to their own gate (`STATUS_BLIPS`).
## The pool/owner subscriptions are bound in a [SubBag] only while the bar is on
## screen ([method SubBag.now] repaints before the fade-in, so it never shows a
## stale fill); always-on listeners stay node-local. `@tool`, so `modulate` and
## `value` are baked in the scene. See docs/domain/node-hp.md "HealthBar".

const _DMG_DURATION  := 0.18
const _HEAL_DURATION := 0.45

enum NumbersPlacement { INSIDE, ABOVE }

const _COLOR_FULL := Color(0.18, 0.79, 0.17, 1.0)
const _COLOR_MID  := Color(1.0, 0.65, 0.0,  1.0)
const _COLOR_LOW  := Color(1.0, 0.22, 0.22, 1.0)

## Whether an unhovered, damaged bar also carries its numbers under AUTO.
## Tentative, easy to change.
@export var numbers_when_damaged: bool = false:
	set(v):
		numbers_when_damaged = v
		_sync()
## Where the numbers sit. Tentative, easy to change.
@export var numbers_placement: NumbersPlacement = NumbersPlacement.ABOVE:
	set(v):
		numbers_placement = v
		_push_numbers_look()
@export_range(6, 24, 1) var numbers_font_size: int = 9:
	set(v):
		numbers_font_size = v
		_push_numbers_look()
## Fine placement, on top of [member numbers_placement].
@export var numbers_offset: Vector2 = Vector2.ZERO:
	set(v):
		numbers_offset = v
		_push_numbers_look()

var _fill_style: StyleBoxFlat = null
## The `current / max` text child; drawn only while the numbers are shown.
var _numbers: HpNumbers = null
## The numbers' own gate (`HP_NUMBERS`): rides the bar, never shows without it.
var _numbers_gate: ReadoutGate = null
var _policy_watched: ReadoutPolicy = null
var _watched_graph: Graph = null
## Bar shown AND the numbers' gate shown; the child rides the gate's fade by
## alpha alone and is only repainted while this holds.
var _numbers_on: bool = false
var _pool: PoolStat = null
var _skill_node: SkillNode = null
## The show rule ([ReadoutGate]); owns this bar's `modulate.a`.
var _gate: ReadoutGate = null
## The status blips' gate: fades [member _overlay] alone, always wanted, so
## only `STATUS_BLIPS` OFF (or fog) takes them off a shown bar.
var _blips_gate: ReadoutGate = null
## The one door both tweens come through; a test sets `clock.manual` and steps.
var clock := TweenClock.new()
var _value_tween: Tween = null
## The owner whose entity-level [signal Entity.node_health_cap_changed] this bar
## subscribes to *while shown* (#660). The node pool's own `value_changed` no
## longer fires when the OWNER's `node_health` baseline moves — the cap is
## derived on read — so a visible bar hears it once, from the entity, and an
## invisible one does not hear it at all.
var _cap_source: Entity = null
## The show-scoped subscriptions. Everything in here is connected by
## [method _bind_live] and dropped by [method _release]; nothing outside those
## two methods connects to the pool or the entity.
var _subs := SubBag.new()
## Whether [member _subs] currently holds the live bindings. Guards the
## re-entrancy [method SubBag.now] introduces — its synchronous first call lands
## in [method _on_current_changed], which re-enters [method _sync].
var _bound: bool = false
## The node's own status rows ([StatusOverlay]); bound to the node's
## [NodeCombat], so it never shows the owner's rows.
@onready var _overlay: StatusOverlay = get_node_or_null(^"StatusOverlay")
## The node's free-standing Catalyst layer (a [StatusOverlay] in
## [enum StatusOverlay.Layer] CATALYST, outside this bar's fade); bound beside
## [member _overlay] to the same rows.
@export var catalyst_layer: StatusOverlay


## Whether the bar is on screen: its gate shows it and it has a pool to show.
func is_shown() -> bool:
	return _pool != null and _gate != null and _gate.is_shown()


## The integer pair the numbers read: both round UP through [HitPoints.whole]
## (the HP-to-int door), so a live node never reads 0 and current never
## exceeds max.
static func numbers_text(current: float, max_hp: float) -> String:
	var top := int(HitPoints.whole(max_hp))
	var cur := mini(int(HitPoints.whole(current)), top)
	return "%d / %d" % [maxi(cur, 0), top]


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	_numbers = HpNumbers.new()
	_numbers.name = "HpNumbers"
	_numbers.mouse_filter = MOUSE_FILTER_IGNORE
	_numbers.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_numbers, false, Node.INTERNAL_MODE_BACK)
	_push_numbers_look()

	var existing := get_theme_stylebox("fill")
	_fill_style = existing.duplicate() if existing is StyleBoxFlat else StyleBoxFlat.new()
	add_theme_stylebox_override("fill", _fill_style)

	_skill_node = owner as SkillNode
	if _skill_node == null:
		return

	_gate = ReadoutGate.new(self, ReadoutPolicy.HEALTH_BAR, _skill_node, clock)
	_gate.shown_changed.connect(_sync.unbind(1))
	_numbers_gate = ReadoutGate.new(_numbers, ReadoutPolicy.HP_NUMBERS, _skill_node, clock)
	_numbers_gate.shown_changed.connect(_sync.unbind(1))
	if _overlay != null:
		_blips_gate = ReadoutGate.new(_overlay, ReadoutPolicy.STATUS_BLIPS, _skill_node, clock)
		_blips_gate.set_wants(true)
		# Born shown, not faded in: the overlay only ever rides this bar's fade.
		_overlay.modulate.a = 1.0 if _blips_gate.is_shown() else 0.0
	# No pool until the deferred owner pass: off screen even if born shown.
	_sync()
	_skill_node.owner_changed.connect(_on_owner_changed, CONNECT_DEFERRED)
	# The sprout trigger, and the reason an undamaged node needs no pool
	# subscription: node-LOCAL, one listener, no entity fan-out.
	_skill_node.damaged.connect(_on_node_hp_event)
	_skill_node.healed.connect(_on_node_hp_event)

	# Deferred so SkillNode._ready() (parent) runs first — it creates the
	# node_board and refills combat health during _refresh_hp_binding.
	_on_owner_changed.call_deferred()


## Re-target at whichever `node_health` pool and owner this node now has. The
## live bindings are released first: they point at the *previous* pool/entity,
## and [method _sync] re-sprouts against the new pair if the bar is
## still meant to be on screen.
func _on_owner_changed() -> void:
	if _skill_node == null:
		return
	_release()
	_watch_policy()
	if _overlay != null:
		_overlay.bind(_skill_node.get_combat(), _skill_node.statuses_changed)
	if catalyst_layer != null:
		catalyst_layer.bind(_skill_node.get_combat(), _skill_node.statuses_changed)
	var allocated := _skill_node.is_allocated()
	_pool = _skill_node.node_board.get_stat(&"node_health") as PoolStat \
			if allocated and _skill_node.node_board != null else null
	_cap_source = _skill_node.owned_by if allocated else null
	_sync()


# ── Show-scoped bindings ────────────────────────────────────────────────────

## Connect the live sources and paint once, atomically ([method SubBag.now] —
## a read-then-subscribe done as two steps leaves a gap in which the pool can
## move, and the bar would fade in showing the value from before it).
##
## `current_changed` carries the fill; `value_changed` carries a NODE-LOCAL cap
## move; [signal Entity.node_health_cap_changed] carries an owner-baseline cap
## move. The last one is why this bag exists.
func _bind_live() -> void:
	if _bound or _pool == null:
		return
	_bound = true
	_subs.on(_pool.current_changed, _on_current_changed)
	if _cap_source != null:
		_subs.on(_cap_source.node_health_cap_changed, _on_max_changed)
	# Last, and via `now()`: every connect above is already in place, so its
	# zero-arg synchronous call is a first paint with no gap in front of it.
	_subs.now(_pool.value_changed, _on_max_changed)


## Drop every show-scoped subscription. Idempotent, and safe against a freed
## pool or entity ([SubBag] delegates that tolerance to [BindScope]).
func _release() -> void:
	if not _bound:
		return
	_bound = false
	_subs.clear()


# ── Pool signal handlers ────────────────────────────────────────────────────

## The node's combat HP moved. Damage snaps down fast, healing eases back up —
## the tween is pure animation over a value the model has already committed to,
## and gates nothing.
##
## The emitted value is ignored in favour of a fresh read: [method SubBag.now]
## invokes this with no arguments at all, and the pool is the authority either
## way (see the [SubBag] class doc).
func _on_current_changed(_new_current: Variant = null) -> void:
	if _pool == null:
		return
	var hp := float(_pool.current)
	if not visible or is_zero_approx(modulate.a):
		# The bar is off screen (a sprout's first paint): snap rather than
		# tween. Tweening from a stale fill IS the visible pop.
		_kill_value_tween()
		value = hp
	elif hp < value:
		_tween_value(hp, _DMG_DURATION, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	else:
		_tween_value(hp, _HEAL_DURATION, Tween.EASE_IN_OUT, Tween.TRANS_CUBIC)
	_sync()
	_paint_numbers()


## The cap moved — from a node-local modifier (the pool's own `value_changed`)
## or from the owner's baseline ([signal Entity.node_health_cap_changed]).
##
## Re-reads `current` as well, and must: this pool stores DAMAGE TAKEN
## ([method PoolStat.stores_missing]), so a cap move IS a current move, and no
## `current_changed` accompanies it.
func _on_max_changed() -> void:
	if _pool == null:
		return
	max_value = _pool.value
	_sync_overlay()
	_on_current_changed()
	_paint_numbers()


# ── Visibility ──────────────────────────────────────────────────────────────

## Node-local damage/heal announcement. While the bar is released this is the
## only thing that can wake it; while it is bound it is redundant with
## `current_changed` and costs one no-op pass.
func _on_node_hp_event(_amount: float = 0.0, _source: HitInstance = null) -> void:
	_sync()


## The single place that reconciles the gate with the live bindings, so on
## screen and subscribed can never disagree: pushes AUTO's reason (`hp < max` —
## a depleted node reads as an empty bar, not no bar), then binds while shown
## and releases while hidden. Runs again on every [signal ReadoutGate.shown_changed].
##
## No pool is no content: `visible` goes false, so even ON shows nothing.
func _sync() -> void:
	if _gate == null:
		return
	_gate.set_wants(_pool != null and float(_pool.current) < _pool.value)
	if is_shown():
		_bind_live()
	else:
		_release()
	# After the bind: a born-shown bar's first paint lands while still hidden.
	visible = _pool != null
	_sync_numbers()


## Numbers show iff the bar shows AND the numbers' own gate does. Its AUTO
## reason: the health bar forced `ON`, or a damaged bar with
## [member numbers_when_damaged]; hover is the gate's own.
func _sync_numbers() -> void:
	if _numbers == null or _numbers_gate == null:
		return
	var policy := _watched_policy()
	var bar_on := policy != null and policy.mode_of(ReadoutPolicy.HEALTH_BAR) == ReadoutPolicy.Mode.ON
	var damaged: bool = _pool != null and float(_pool.current) < _pool.value
	_numbers_gate.set_wants(bar_on or (numbers_when_damaged and damaged))
	var on := is_shown() and _numbers_gate.is_shown()
	_numbers_on = on
	if on:
		_paint_numbers()


## Whether the numbers are on screen (bar shown and the numbers' gate shown).
func numbers_shown() -> bool:
	return _numbers_on


## The string the numbers currently carry.
func numbers_label() -> String:
	return _numbers.text() if _numbers != null else ""


func _watched_policy() -> ReadoutPolicy:
	var graph := _skill_node.get_graph() if _skill_node != null else null
	return graph.get_readout_policy() if graph != null else null


## Follow the board's policy resource, so a mode flip re-reads the numbers'
## reason even when the bar's own show state did not move.
func _watch_policy() -> void:
	var graph := _skill_node.get_graph() if _skill_node != null else null
	if graph != _watched_graph:
		if _watched_graph != null and _watched_graph.readout_policy_changed.is_connected(_on_policy_swapped):
			_watched_graph.readout_policy_changed.disconnect(_on_policy_swapped)
		_watched_graph = graph
		if _watched_graph != null:
			_watched_graph.readout_policy_changed.connect(_on_policy_swapped)
	var policy := _watched_policy()
	if policy == _policy_watched:
		return
	if _policy_watched != null and _policy_watched.changed.is_connected(_sync_numbers):
		_policy_watched.changed.disconnect(_sync_numbers)
	_policy_watched = policy
	if _policy_watched != null:
		_policy_watched.changed.connect(_sync_numbers)


func _on_policy_swapped() -> void:
	_watch_policy()
	_sync_numbers()


func _paint_numbers() -> void:
	if _numbers == null or _pool == null or not _numbers_on:
		return
	_numbers.set_text(numbers_text(float(_pool.current), _pool.value))


func _push_numbers_look() -> void:
	if _numbers != null:
		_numbers.set_look(numbers_placement == NumbersPlacement.ABOVE, numbers_font_size, numbers_offset)


# ── Value tween ─────────────────────────────────────────────────────────────

func _kill_value_tween() -> void:
	if _value_tween:
		_value_tween.kill()
		_value_tween = null


func _tween_value(target: float, duration: float,
		_ease: Tween.EaseType, trans: Tween.TransitionType) -> void:
	_kill_value_tween()
	_value_tween = clock.tween(self)
	_value_tween.tween_property(self, "value", target, duration) \
			.set_ease(_ease).set_trans(trans)


# ── Color by ratio (connected via value_changed signal in scene) ────────────

func _on_value_changed(new_value: float) -> void:
	_sync_overlay()
	if _fill_style == null:
		return
	var ratio_ := new_value / max_value if max_value > 0.0 else 0.0
	if ratio_ <= 0.25:
		_fill_style.bg_color = _COLOR_LOW
	elif ratio_ <= 0.65:
		_fill_style.bg_color = _COLOR_MID
	else:
		_fill_style.bg_color = _COLOR_FULL


## The overlay's band ends at the fill the bar is DRAWING — the tweened
## `value`, so it rides the damage tween instead of leading it.
func _sync_overlay() -> void:
	if _overlay != null:
		_overlay.set_fill(value, max_value)


## The numbers' one small child: paints the string itself, so there is no
## `Label` per bar, and is repainted only while the bar and its numbers are shown.
class HpNumbers extends Control:
	var _text := ""
	var _above := true
	var _size := 9
	var _shift := Vector2.ZERO

	func set_text(t: String) -> void:
		if t == _text:
			return
		_text = t
		queue_redraw()

	func text() -> String:
		return _text

	func set_look(above: bool, font_size: int, shift: Vector2) -> void:
		_above = above
		_size = font_size
		_shift = shift
		queue_redraw()

	func _draw() -> void:
		if _text.is_empty():
			return
		var font := ThemeDB.fallback_font
		var w := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_CENTER, -1, _size)
		var y := -3.0 if _above else (size.y + font.get_ascent(_size) - font.get_descent(_size)) * 0.5
		var pos := Vector2((size.x - w.x) * 0.5, y) + _shift
		# Plain text, no HDR lift: a shadow keeps it legible over the bar.
		draw_string(font, pos + Vector2(1, 1), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color(0, 0, 0, 0.8))
		draw_string(font, pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color.WHITE)

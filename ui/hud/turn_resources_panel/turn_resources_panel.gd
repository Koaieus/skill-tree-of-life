@tool
class_name TurnResourcesPanel
extends Control
## Left column, third card (#110): Action/Dealloc/Move as segmented
## [PoolGauge] "battery" cells + the Skill Points [CompositeBarGauge] with
## legend + wound-heal sliver. The big "to-spend" number glows only when > 0
## (mostly 0 — all invested, per design).
##
## NOTE: the design's flex-wrap (late-game high-max pools tiling into rows)
## isn't implemented — each pool is one PoolGauge with cell_count == max,
## which reads fine up to the current stock caps (AP/DP/Move all <= ~5).
## Revisit with an HFlowContainer of PoolGauge strips if a run ever pushes
## a cap high enough to make single-row cells illegible.
##
## Below them one row per [ElementRoster] element, in roster order: its badge, a
## [PoolGauge] of what its pool has banked, that number, and "+N", the count a
## turn start adds. The two do not bound each other: 1 beside "+3" is 4 next
## turn. The gauge's preview band is the part of "+N" the cap lets in; a "+N"
## that will bank nothing draws inert. The points an armed attack will take draw
## held back until its launch, the number saying what that leaves, or how many
## are short.
## Each has a row of its own because ten cells side by side fall under
## [GaugeDensity]'s floor and would draw as smooth bars.
##
## Root stays a plain Control; [method _get_minimum_size] forwards from
## "Margin" so a Container parent (HudRoot's LeftColumnSlot) sees this
## card's real size instead of the (0,0) a plain Control reports by
## default. See attributes_panel.gd for the identical pattern + writeup.

## Per-bucket "info line" shown in [member _sp_detail] on
## [signal CompositeBarGauge.segment_hovered] — sleek stand-in for a
## floating tooltip: the legend row already carries the labels/colors, so
## hover just brightens the matching entry and fills in one extra
## descriptive line rather than spawning a separate popup widget.
const _BUCKET_DESC := {
	CompositeBarGauge.Bucket.TO_SPEND: "Unspent — ready to allocate a node.",
	CompositeBarGauge.Bucket.ALLOCATED: "Locked into currently-owned nodes.",
	CompositeBarGauge.Bucket.WOUNDED: "Lost to a forced deallocation — heals over time.",
	CompositeBarGauge.Bucket.STAKED: "Committed to a node's raised allocation cap.",
}

## Font size of an element row's two numbers, the points banked and the "+N".
## Tentative.
@export_range(8, 24) var element_number_font_px := 12:
	set(v):
		element_number_font_px = v
		if is_node_ready():
			_dress_element_rows()
## Alpha of the next income's band over the element's tint. Tentative.
@export_range(0.0, 1.0, 0.01) var element_income_preview_alpha := 0.25:
	set(v):
		element_income_preview_alpha = v
		if is_node_ready():
			_dress_element_rows()
## Space above the element rows, added on top of the card's own separation, so
## they do not read as part of Move. Tentative.
@export_range(0, 32) var element_rows_gap_px := 8:
	set(v):
		element_rows_gap_px = v
		if is_node_ready():
			_dress_element_rows()

@onready var _margin: MarginContainer = %Margin
@onready var _ap_gauge: PoolGauge = %APGauge
@onready var _dp_gauge: PoolGauge = %DPGauge
@onready var _mp_gauge: PoolGauge = %MPGauge
## The element rows, `Badge` / `Gauge` / `Banked` / `Income` each, paired with
## [member ElementRoster.elements] by place.
@onready var _element_pools: Container = %ElementPools
@onready var _element_pools_gap: MarginContainer = %ElementPoolsGap
@onready var _sp_bar: CompositeBarGauge = %SPBar
@onready var _sp_to_spend_value: Label = %SPToSpendValue
@onready var _sp_wound_heal_label: Label = %WoundHealLabel
@onready var _sp_wound_heal_progress: ProgressBar = %Progress
@onready var _sp_detail: Label = %SPDetailLabel

@onready var _legend_labels: Dictionary[int, Label] = {
	CompositeBarGauge.Bucket.TO_SPEND: %ToSpendLabel,
	CompositeBarGauge.Bucket.ALLOCATED: %AllocatedLabel,
	CompositeBarGauge.Bucket.WOUNDED: %WoundedLabel,
	CompositeBarGauge.Bucket.STAKED: %StakedLabel,
}

var _board: StatBoard
var _input_ctl: PlayerInputController
var _legend_base_alpha: Dictionary[int, float] = {}
var _mp_base_glow: Color = Color(0, 0, 0, 0)
## Everything this panel connects to the CURRENT hero's pools, released as a
## unit when `bind` re-points at a different board (#459 hot-seat handover).
var _binds := BindScope.new()


func _get_minimum_size() -> Vector2:
	var margin := get_node_or_null(^"%Margin") as MarginContainer
	return margin.get_combined_minimum_size() if margin != null else Vector2.ZERO


func _ready() -> void:
	_margin.minimum_size_changed.connect(update_minimum_size)
	for bucket in _legend_labels:
		_legend_base_alpha[bucket] = _legend_labels[bucket].modulate.a
	_sp_wound_heal_progress.max_value = 1.0
	if _sp_bar != null:
		_sp_bar.segment_hovered.connect(_on_segment_hovered)
		_sp_bar.segment_unhovered.connect(_on_segment_unhovered)
	if _mp_gauge != null:
		_mp_base_glow = _mp_gauge.glow_color
	_dress_element_rows()


func bind(board: StatBoard) -> void:
	_binds.release()
	_board = board
	if _board == null:
		return
	_bind_cells(_ap_gauge, _board.action_points)
	_bind_cells(_dp_gauge, _board.deallocation_points)
	_bind_cells(_mp_gauge, _board.movement_points)
	_bind_element_pools()
	_bind_skill_points(_board.skill_points)


## Wired by [HudRoot] (#118) so the Move battery itself lights up while a core
## move is being targeted — colocated feedback on the existing bar rather
## than a second standalone widget (the old [ContextPanel]'s [CoreMoveBody]
## rendered its own separate MP bar; this reacts on the one that's already
## on-screen instead). Its armed attack is what the element rows show as held
## back; the panel is re-bound when the controller moves.
func bind_input_ctl(input_ctl: PlayerInputController) -> void:
	if input_ctl != _input_ctl:
		_input_ctl = input_ctl
		bind(_board)
	if input_ctl != null and not input_ctl.core_move_targeting_changed.is_connected(_on_core_move_targeting_changed):
		input_ctl.core_move_targeting_changed.connect(_on_core_move_targeting_changed)


func _on_core_move_targeting_changed(source: SkillNode) -> void:
	if _mp_gauge == null:
		return
	_mp_gauge.glow_color = Color(1.0, 1.0, 1.0, 0.9) if source != null else _mp_base_glow


func _bind_cells(gauge: PoolGauge, pool: PoolStat) -> void:
	if gauge == null or pool == null:
		return
	gauge.min_value = 0.0
	var surplus_gauge := gauge as SurplusPoolGauge
	var surplus_pool := pool as SurplusPoolStat
	var sync := func():
		gauge.max_value = float(pool.value)
		gauge.subdivisions = roundi(pool.value)
		gauge.current = float(pool.current)
		# DP/MP carry a transient surplus bin (#152) shown as trailing cells.
		if surplus_gauge != null and surplus_pool != null:
			surplus_gauge.surplus = float(surplus_pool.surplus)
	_binds.link(pool.current_changed, sync.unbind(1))
	_binds.link(pool.value_changed, sync)
	if surplus_pool != null:
		_binds.link(surplus_pool.surplus_changed, sync)
	# The first paint is a BIND, not a spend: snapped, so a hot-seat handover to
	# a hero with fewer points doesn't ignite the difference as if it had just
	# been spent. Every later sync runs off a pool signal and is free to spark.
	gauge.begin_snap()
	sync.call()
	gauge.end_snap()


## What an element row shows whatever its pool holds: its element's badge and
## tints, and the knobs. What follows the pool is [method _paint_element_row]'s.
func _dress_element_rows() -> void:
	_element_pools_gap.add_theme_constant_override(&"margin_top", element_rows_gap_px)
	var elements := ElementRoster.shared().elements
	for i in mini(elements.size(), _element_pools.get_child_count()):
		var identity := elements[i].identity
		var row := _element_pools.get_child(i)
		(row.get_node(^"Badge") as IdentityBadge).identity = identity
		var gauge := row.get_node(^"Gauge") as PoolGauge
		gauge.fill_color = identity.tint
		gauge.glow_color = Color(identity.tint, gauge.glow_color.a)
		gauge.preview_color = Color(identity.tint, element_income_preview_alpha)
		_size_number(row.get_node(^"Banked") as Label, ["00 → 00", "00 short"])
		_size_number(row.get_node(^"Income") as Label, ["+00"])


## [param label] at the knob's font size, never narrower than any of
## [param widest], so the rows' gauges stay one length whatever their numbers.
func _size_number(label: Label, widest: Array[String]) -> void:
	label.add_theme_font_size_override(&"font_size", element_number_font_px)
	var font := label.get_theme_font(&"font")
	var width := 0.0
	for text in widest:
		width = maxf(width, font.get_string_size(
				text, HORIZONTAL_ALIGNMENT_LEFT, -1, element_number_font_px).x)
	label.custom_minimum_size.x = ceilf(width)


## Each element row to the board's pool ([member Element.pool]) and count
## ([member Element.stat]), and to the attack armed against that pool.
func _bind_element_pools() -> void:
	var elements := ElementRoster.shared().elements
	var stack := _input_ctl.armed_stack if _input_ctl != null else null
	var battle := _input_ctl.battle_system if _input_ctl != null else null
	for i in mini(elements.size(), _element_pools.get_child_count()):
		var row := _element_pools.get_child(i) as Control
		var pool := _board.get_stat(elements[i].pool.id) as PoolStat
		var count := _board.get_stat(elements[i].stat.id)
		_bind_cells(row.get_node(^"Gauge") as PoolGauge, pool)
		if pool == null or count == null:
			continue
		# A lambda, not a `bind()`: the rows share the last two signals, and a
		# signal takes one method once whatever arguments are bound to it.
		var paint := func(): _paint_element_row(row, elements[i], pool, count)
		_binds.link(pool.current_changed, func(_current): paint.call())
		_binds.link(pool.value_changed, paint)
		_binds.link(count.value_changed, paint)
		# Fires on a plan armed, swapped or dropped as well as on an edit.
		if stack != null:
			_binds.link(stack.attack_plan_state_changed, paint)
		if battle != null:
			_binds.link(battle.in_flight_plan_changed, func(_plan): paint.call())
		paint.call()


## The one writer of what an element row says about its pool: both numbers and
## how lit they are, the held-back band, the next income's, the badge's tier, the
## tooltip.
func _paint_element_row(row: Control, element: Element, pool: PoolStat, count: Stat) -> void:
	var identity := element.identity
	var banked := int(pool.current)
	var cap := int(pool.value)
	var income := int(count.get_value())
	var bill := _bill_line(element.id())
	var number := row.get_node(^"Banked") as Label
	if bill != null and bill.pool_left < 0:
		_paint_number(number, "%d short" % -bill.pool_left, true, Emissive.HARMFUL, Emissive.VALUE)
	else:
		_paint_number(number, str(banked) if bill == null else "%d → %d" % [banked, bill.pool_left],
				banked > 0, identity.tint, Emissive.VALUE)
	_paint_number(row.get_node(^"Income") as Label, "+%d" % income,
			banked < cap and income > 0, identity.tint, Emissive.LABEL)
	var gauge := row.get_node(^"Gauge") as PoolGauge
	gauge.reserve = float(mini(bill.points, banked)) if bill != null else 0.0
	# The shader stops the band at the cap.
	gauge.preview_gain = float(income)
	(row.get_node(^"Badge") as IdentityBadge).emissive_tier = \
			Emissive.Tier.LABEL if banked > 0 or income > 0 else Emissive.Tier.INERT
	row.tooltip_text = _element_row_tooltip(identity.noun, banked, cap, income)


## What the armed attack holds back of [param element_id]'s pool, or null: none
## armed, not this hero's, nothing billed, or already paid. A launch pays while
## its plan is still armed; asked by attacker and mode, not by plan, since a
## client's own launch flies as a rebuilt copy.
func _bill_line(element_id: StringName) -> ReadoutLines.ReadoutLine:
	if _input_ctl == null or _input_ctl.armed_stack == null:
		return null
	var plan := _input_ctl.armed_stack.attack_plan()
	if plan == null or plan.attacker == null or plan.attacker.stat_board != _board:
		return null
	var battle := _input_ctl.battle_system
	var flying := battle.in_flight_plan if battle != null else null
	if flying != null and flying.mode == plan.mode and flying.attacker == plan.attacker:
		return null
	for line in ReadoutLines.pool_lines(plan):
		if line.aspect_id == element_id:
			return line
	return null


func _paint_number(label: Label, text: String, lit: bool, tint: Color, stops: float) -> void:
	label.text = text
	label.modulate = Emissive.at(tint, stops) if lit else Emissive.neutral(Emissive.INERT)


func _element_row_tooltip(noun: String, banked: int, cap: int, income: int) -> String:
	var held := "%s: %d banked of %d, " % [noun, banked, cap]
	if banked < cap:
		return held + "+%d at each turn start" % income
	if income > 0:
		return held + "full. +%d a turn is lost until some is spent" % income
	return held + "full."


func _bind_skill_points(sp: SkillPointStat) -> void:
	if _sp_bar == null or sp == null:
		return
	var sync := func():
		# Cap first: it re-scales the strip, and CompositeBarGauge rebases its
		# spark boundaries onto the new coordinate system when it moves. Buckets
		# after, so a level-up's extra points still ignite as points arriving.
		_sp_bar.subdivisions = roundi(sp.value)
		_sp_bar.set_buckets(float(sp.current), float(sp.wounded), float(sp.staked), float(sp.value))
		if _sp_to_spend_value != null:
			_sp_to_spend_value.text = str(int(sp.current))
			# #390 — "glows only when > 0" is VALUE-vs-INERT, not a static
			# alpha dimmer; alpha stays reserved for animated reveals.
			_sp_to_spend_value.modulate = Emissive.at(Color.WHITE, Emissive.VALUE) \
					if sp.current > 0 else Emissive.at(Color.WHITE, Emissive.INERT)
		_refresh_legend(sp)
		_refresh_wound_heal(sp)
	_binds.link(sp.current_changed, sync.unbind(1))
	_binds.link(sp.value_changed, sync)
	# A forced deallocation moves used -> wounded and touches NEITHER of the two
	# above (`used` is derived, `current` doesn't move), so without these the bar
	# simply never repainted on a wound — it sat on the last state some other
	# signal happened to push. `staked` is linked for the same reason, though
	# stake()/extract() do also move `current` today.
	_binds.link(sp.wounded_changed, sync)
	_binds.link(sp.staked_changed, sync)
	_binds.link(sp.wound_heal_progress_changed, func(_p): _refresh_wound_heal(sp))
	# First paint is a BIND, not points changing hands — see the same window on
	# the battery gauges above.
	_sp_bar.begin_snap()
	sync.call()
	_sp_bar.end_snap()


func _refresh_legend(sp: SkillPointStat) -> void:
	_set_legend_count(CompositeBarGauge.Bucket.TO_SPEND, int(sp.current))
	_set_legend_count(CompositeBarGauge.Bucket.ALLOCATED, int(sp.used))
	_set_legend_count(CompositeBarGauge.Bucket.WOUNDED, sp.wounded)
	_set_legend_count(CompositeBarGauge.Bucket.STAKED, sp.staked)


func _set_legend_count(bucket: int, count: int) -> void:
	var label: Label = _legend_labels.get(bucket)
	if label == null:
		return
	var noun: String = ["to-spend", "allocated", "wounded", "staked"][bucket]
	label.text = "%s %d" % [noun, count]


## Always visible — the heal rate is a stat the player wants to know even
## unwounded. The sliver tracks [member SkillPointStat.wound_heal_progress]
## (0..1 toward the next whole-SP heal); it holds full while there's
## nothing to heal (see that property's doc comment) instead of resetting.
func _refresh_wound_heal(sp: SkillPointStat) -> void:
	if _board == null:
		return
	var heal_rate: float = _board.wound_heal_per_turn.value if _board.wound_heal_per_turn != null else 0.0
	if _sp_wound_heal_label != null:
		var suffix := " · %d wounded" % sp.wounded if sp.wounded > 0 else ""
		_sp_wound_heal_label.text = "◷ wound heal %s/turn%s" % [_format_rate(heal_rate), suffix]
	if _sp_wound_heal_progress != null:
		_sp_wound_heal_progress.value = sp.wound_heal_progress


func _format_rate(rate: float) -> String:
	return str(int(rate)) if is_equal_approx(rate, roundf(rate)) else str(rate)


func _on_segment_hovered(bucket: int) -> void:
	for b in _legend_labels:
		var label := _legend_labels[b]
		label.modulate.a = 1.0 if b == bucket else _legend_base_alpha[b] * 0.4
	if _sp_detail != null:
		_sp_detail.text = _BUCKET_DESC.get(bucket, "")
		_sp_detail.modulate = Color(_legend_labels[bucket].modulate.r, _legend_labels[bucket].modulate.g, _legend_labels[bucket].modulate.b, 1.0)


func _on_segment_unhovered() -> void:
	for b in _legend_labels:
		_legend_labels[b].modulate.a = _legend_base_alpha[b]
	if _sp_detail != null:
		_sp_detail.modulate.a = 0.0

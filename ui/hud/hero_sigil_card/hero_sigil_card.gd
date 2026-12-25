@tool
class_name HeroSigilCard
extends MarginContainer

## Left column, top card: class emblem (ring + glyph), level tab in the top-right
## corner, name + class subtitle, the hero's element gains as
## [ElementGainPips], Health as a [PoolGauge]. The emblem ring spins
## in the hero's colour until they buy into the inner ring, then holds still as
## their build's segments. Also the floater-anchor origin
## ([member float_anchor]). XP lives in [XpTrack]; `XPRow` is hidden and UNBOUND.
## Root is a 0-margin MarginContainer so its minimum aggregates its children. A
## left click emits [signal ring_requested]; the root STOPs mouse, decoration IGNOREs.
## Hovering the card swells [EmblemHalo] round the portrait: the card is a button.
## See docs/domain/hud-widgets.md

## The player clicked the card: open the ring for the bound hero.
signal ring_requested

@onready var _emblem_ring: EmblemRing = %EmblemRing
@onready var _hover_halo: EmblemHalo = %HoverHalo
@onready var _emblem_glyph: Label = %EmblemGlyph
@onready var _sigil_glyph: SigilGlyph = %SigilGlyph
@onready var _level_badge: Label = %LevelBadge
@onready var _name_label: Label = %NameLabel
@onready var _class_label: Label = %ClassLabel
## What each element pays the hero a turn; the banked points are never here.
@onready var _gain_pips: ElementGainPips = %GainPips
@onready var _health_gauge: PoolGauge = %HealthGauge
@onready var _health_caption: Label = %HealthCaption
## The hero's entity-hosted status rows over the health gauge.
@onready var _health_overlay: StatusOverlay = %StatusOverlay
## Unspent inner-ring points; hidden at zero.
@onready var _ring_badge: Label = %RingBadge

## World/UI-space anchor floaters rise from (stat gains, wounds, level-ups).
## A plain [Node2D] child works as a [FloaterRequest.target] unmodified —
## CanvasItem global transforms compose across the Control/Node2D boundary,
## so this resolves to screen pixels exactly like the Control it sits in.
@onready var float_anchor: Node2D = %FloatAnchor

## Radians/sec the emblem ring spins. Time-uniform driven (not gated to
## runtime-only) so it animates in the editor too, per the @tool contract.
@export_range(0.0, 2.0, 0.01) var emblem_spin_speed: float = 0.35

## Smallest sweep a bought-into aspect takes on the emblem rim. Tentative.
@export_range(0.0, 90.0, 1.0) var min_arc_deg: float = 20.0
## Empty arc between two rim segments. Tentative.
@export_range(0.0, 30.0, 0.5) var arc_gap_deg: float = 6.0

## Seconds the portrait's hover halo takes to swell in or out. Tentative.
@export_range(0.0, 1.0, 0.01) var hover_fade_s: float = 0.12

## Seconds the ring badge's scale-pop lasts when a ring point is minted.
## Tentative, easy to change.
@export_range(0.05, 3.0, 0.05) var badge_pulse_s: float = 0.6

## The level's ring rules, set by [method HudRoot.bind_systems]; null (a bare
## card, a HUD fixture) leaves the rim plain. Setting it rebuilds.
var ring_system: RingSystem:
	set(v):
		ring_system = v
		if is_node_ready():
			_refresh_silhouette()

var _entity: Entity
## The level the badge is currently showing. Driven by [XpTrack]'s gauge beats
## (via [method show_level]), not by the model — `stat_board.level` is already
## final while the XP bar is still replaying the cascade that got there.
var _shown_level: int = 1

## Everything this card connects to the CURRENT hero's pools, released as a
## unit when `bind` re-points at a different hero (#459 hot-seat handover).
var _binds := BindScope.new()
var _badge_tween: Tween
var _hover_tween: Tween
var _hot := false


func _ready() -> void:
	set_process(true)
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_set_hot.bind(true))
	mouse_exited.connect(_on_mouse_exited)


func _on_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		ring_requested.emit()


## A child that stops the mouse (the health gauge) reports as an exit while the
## pointer is still on the card; only a real leave cools the halo.
func _on_mouse_exited() -> void:
	if not Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()):
		_set_hot(false)


## Whether the card is showing its hover reaction.
func is_hot() -> bool:
	return _hot


func _set_hot(on: bool) -> void:
	if on == _hot or _hover_halo == null:
		return
	_hot = on
	if _hover_tween != null:
		_hover_tween.kill()
	if hover_fade_s <= 0.0:
		_hover_halo.strength = 1.0 if on else 0.0
		return
	_hover_tween = create_tween()
	_hover_tween.tween_property(_hover_halo, ^"strength", 1.0 if on else 0.0, hover_fade_s)


func _process(delta: float) -> void:
	if _emblem_ring != null and _emblem_ring.arcs.is_empty():
		_emblem_ring.rotation += delta * emblem_spin_speed


func bind(entity: Entity) -> void:
	_binds.release()
	_entity = entity
	_gain_pips.bind_board(_entity.stat_board if _entity != null else null)
	# Above the null check on purpose: null is a real argument here (level
	# teardown, or a handover to nobody), and letting go of the hero has to let
	# go of their colour too — otherwise the departed hero's tint stays on the
	# emblem.
	_apply_entity_tint(_entity.color if _entity != null else Color(0, 0, 0, 0))
	if _entity == null:
		_health_overlay.bind(null)
		_show_ring_points(0)
		_refresh_silhouette()
		return

	_name_label.text = _entity.display_name
	_class_label.text = _entity.core_class.display_name if _entity.core_class != null else "Allround"
	var sigil: Sigil = _entity.core_class.sigil if _entity.core_class != null else null
	_sigil_glyph.sigil = sigil
	_sigil_glyph.visible = sigil != null
	_emblem_glyph.visible = sigil == null  # fallback glyph for classes with no sigil authored
	show_level(_entity.level)
	_refresh_silhouette()
	_binds.link(_entity.ring_changed, _refresh_silhouette)

	var board := _entity.stat_board
	if board == null:
		return
	# `core_healing` is health's per-turn companion (D-25) — same "incoming next
	# turn" band XP already renders, which is exactly why D-25 chose an
	# integer heal over a sub-1 sliver: zero new UI.
	_bind_pool(_health_gauge, _health_caption, board.health, board.core_healing)
	_bind_health_overlay(board.health)
	_bind_ring_badge(board.ring_points)


## The badge follows the pool's `current` (what is left to spend), and pops on a
## mint for THIS hero.
func _bind_ring_badge(pool: PoolStat) -> void:
	if pool == null:
		_show_ring_points(0)
		return
	var refresh := func() -> void:
		_show_ring_points(int(pool.current))
	refresh.call()
	_binds.link(pool.current_changed, refresh.unbind(1))
	_binds.link(pool.value_changed, refresh)
	_binds.link(Events.ring_point_minted, _on_ring_point_minted)


func _show_ring_points(count: int) -> void:
	if _ring_badge == null:
		return
	_ring_badge.visible = count > 0
	_ring_badge.text = str(count)


func _on_ring_point_minted(entity: Entity) -> void:
	if entity != _entity or _ring_badge == null:
		return
	if _badge_tween != null:
		_badge_tween.kill()
	_ring_badge.scale = Vector2.ONE * 1.5
	_badge_tween = create_tween()
	_badge_tween.tween_property(_ring_badge, ^"scale", Vector2.ONE, badge_pulse_s) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Rebuild the emblem rim's segments from the bound hero's `ring_spent`. A
## segmented rim sits unrotated so its first segment starts at 12 o'clock.
func _refresh_silhouette() -> void:
	if _emblem_ring == null:
		return
	var table: RingTable = ring_system.table() if ring_system != null else null
	var arcs: Array[RingArc] = []
	if _entity != null and table != null:
		arcs = RingSilhouette.arcs(
				RingSilhouette.entries(table, _entity.ring_spent), min_arc_deg, arc_gap_deg)
	_emblem_ring.arcs = arcs
	if not arcs.is_empty():
		_emblem_ring.rotation = 0.0


## Paint the whole portrait — ring, sigil, fallback glyph — in the bound hero's
## [member Entity.color], which is what makes the card read as *this* hero's in
## a hot-seat handover (#459). A zero-alpha `tint` means "nobody bound" and
## every mark returns to its authored fallback.
##
## Identity arrives here as plain LDR sRGB; each mark decides its own emissive
## tier (the ring lifts to VALUE, the sigil stays at its authored weight), so no
## caller ever hand-picks an HDR float. See `.claude/rules/hdr-color.md`.
func _apply_entity_tint(tint: Color) -> void:
	if _emblem_ring != null:
		_emblem_ring.entity_tint = tint
	if _sigil_glyph != null:
		_sigil_glyph.entity_tint = tint
	if _emblem_glyph != null:
		if tint.a > 0.0:
			_emblem_glyph.add_theme_color_override(&"font_color", Emissive.tint(tint, Emissive.VALUE))
		else:
			_emblem_glyph.remove_theme_color_override(&"font_color")


## Set the level shown on the corner tab. Wired by [HudRoot] to
## [signal XpTrack.level_display_changed] so the badge bumps on the gauge's beat
## rather than the instant the model levelled — and still corrects itself for a
## level granted outside the XP pool, which crosses no cap and beats nothing.
func show_level(level: int) -> void:
	_shown_level = level
	if _level_badge != null:
		_level_badge.text = str(_shown_level)


## The status overlay over the health gauge reads the ENTITY's rows against
## `health`. A smooth gauge draws its model value at once, so the pool is the
## drawn fill here.
func _bind_health_overlay(pool: PoolStat) -> void:
	_health_overlay.bind(_entity.get_combat(), _entity.statuses_changed)
	var fill := func() -> void:
		_health_overlay.set_fill(float(pool.current), float(pool.value))
	fill.call()
	_binds.link(pool.current_changed, fill.unbind(1))
	_binds.link(pool.value_changed, fill)


## #504: every gauge follows its pool directly. The `health` pool used to need
## an [Entity] alongside it, to read a `shown_health` view field that lagged the
## model; under design B the pool itself moves on the beat clock, so one path
## serves every pool gauge alike.
func _bind_pool(gauge: PoolGauge, caption: Label, pool: PoolStat, per_turn: ScalarStat) -> void:
	if gauge == null or pool == null:
		return
	gauge.min_value = 0.0
	gauge.begin_snap()
	gauge.max_value = float(pool.value)
	gauge.current = float(pool.current)
	gauge.end_snap()
	gauge.preview_gain = float(per_turn.value) if per_turn != null else 0.0
	# Tweened, not hard-cut (#317) — and `animate_to` deliberately only tweens
	# *gains*, so a wound still snaps down and leaves its drain trail behind.
	var animate := func():
		gauge.animate_to(float(pool.current), float(pool.value))
	_binds.link(pool.current_changed, animate.unbind(1))
	_binds.link(pool.value_changed, animate)
	if per_turn != null:
		_binds.link(per_turn.value_changed, func(): gauge.preview_gain = float(per_turn.value))
	if caption != null:
		var refresh_caption := func():
			var cur: float = float(pool.current)
			if per_turn != null and float(per_turn.value) > 0.0:
				caption.text = "%s/%s (+%s/t)" % [NumFmt.num(cur), NumFmt.num(float(pool.value)), NumFmt.num(float(per_turn.value))]
			else:
				caption.text = "%s/%s" % [NumFmt.num(cur), NumFmt.num(float(pool.value))]
		_binds.link(pool.current_changed, refresh_caption.unbind(1))
		_binds.link(pool.value_changed, refresh_caption)
		if per_turn != null:
			_binds.link(per_turn.value_changed, refresh_caption)
		refresh_caption.call()

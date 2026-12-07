@tool
class_name SlabRow
extends Control

## One line of text rendered as its own mini slab — a single Label on a [SlabPanel]
## tinted by the colour the caller hands it. The content-agnostic half of
## [ModSlabRow] (an inherited scene that only resolves text and tint from a
## [StatModifier]). Sizes to its label, which does NOT autowrap (no width->height
## cycle). Reveal via [method set_progress]; owns no Tween and renders correctly
## the moment [method bind_text] is called. See docs/domain/tooltip-fan-units.md

## The slab's material (#1051). [constant PLAIN] is the clean neon slab;
## [constant HARMFUL] keeps the tint on the text but turns the slab itself
## wrong — a dark harmful wash and a soured stroke (the shader owns the look).
## [constant VOLATILE] is the same treatment in [constant Emissive.VOLATILE]:
## the modifier's stat can swing either way in the read it lands in.
## An enum, not a bool, so a further look is one entry and no re-pointing.
enum SlabStyle { PLAIN, HARMFUL, VOLATILE }

## The style the last [method bind_text] rendered. Read-only by contract —
## set it through [method bind_text].
var slab_style: SlabStyle = SlabStyle.PLAIN

## Scale the row starts at when [method set_progress]'s `t` is 0.
@export_range(0.5, 1.0, 0.01) var start_scale: float = 0.92

## Text colour mixes slab-tint → pure white: 0 = raw tint, 1 = full white.
## Full white is for the highest-emphasis rows; tint-leaning is the default.
@export_range(0.0, 1.0, 0.01) var text_tint_mix: float = 0.35:
	set(v):
		text_tint_mix = v
		_refresh_label_color()

## EV stops (see [Emissive]) the text is lifted by after the tint/white mix.
## Defaults to [constant Emissive.VALUE] — text was previously authored
## purely SDR (mix toward white, never past 1.0) and never cleared bloom
## threshold regardless of [member text_tint_mix].
@export_range(0.0, 3.0, 0.05) var text_glow_stops: float = Emissive.VALUE:
	set(v):
		text_glow_stops = v
		_refresh_label_color()

## Label inset in pixels, x = left/right and y = top/bottom — the margin around
## the text, and the vertical half is what [method _get_minimum_size] adds.
@export var padding: Vector2 = Vector2(8.0, 4.0):
	set(v):
		padding = v
		_apply_padding()

@onready var _slab: SlabPanel = %Slab
## Test-compat alias onto the same node: `test_mod_slab_row.gd` reads
## `_background.color` for the raw-tint contract, so the base [ColorRect]
## property is kept in sync with the shader's `tint_color` (it is inert under
## a ShaderMaterial — the shader is what renders).
@onready var _background: ColorRect = %Slab
@onready var _label: Label = %Label
@onready var _margin: MarginContainer = %MarginContainer


func _ready() -> void:
	_apply_padding()
	if _slab:
		_refresh_label_color()
		# Not about wrapping (this label never wraps — see the class doc):
		# a font or theme change alters the label's measured height, and
		# this row's minimum has to follow it.
		_label.resized.connect(update_minimum_size)
	if Engine.is_editor_hint():
		# Author-time: show the row fully revealed so its content is
		# witnessable while editing. Pure visual setup, safe under @tool
		# (mirrors FanPanel's / FanTrace's own editor-hint branch).
		set_progress(1.0)
		return
	# Rest state is t = 0 (#221 §4) — the caller drives the reveal, and it is
	# NOT a side effect of an entry call. Without this a freshly instantiated
	# row sits at full scale/alpha until something ticks it, so a consumer
	# animating 0 → 1 pops to full for a frame first. That is the exact bug
	# #293 closed for AddonItem; the row must not reintroduce it for bare
	# consumers like #306's toast.
	set_progress(0.0)


## Renders [param text] on a slab tinted [param tint], with the label colour
## derived from that tint via [member text_tint_mix] / [member text_glow_stops].
## [param style] picks the slab's material only — the tint, and so the text
## colour, is never swapped by it. The whole of what this row does —
## subclasses resolve the arguments.
func bind_text(text: String, tint: Color, style: SlabStyle = SlabStyle.PLAIN) -> void:
	_label.text = text
	_slab.tint_color = tint
	_background.color = tint
	slab_style = style
	_slab.harmful = 1.0 if style == SlabStyle.HARMFUL else 0.0
	_slab.volatile = 1.0 if style == SlabStyle.VOLATILE else 0.0
	_refresh_label_color()
	# New text is a different WIDTH (never a different number of lines — this
	# label does not wrap), so this row's minimum changes; recompute it now
	# and the parent container re-sorts on the next layout pass.
	update_minimum_size()


func _apply_padding() -> void:
	if _margin == null:
		return
	_margin.add_theme_constant_override(&"margin_left", int(padding.x))
	_margin.add_theme_constant_override(&"margin_right", int(padding.x))
	_margin.add_theme_constant_override(&"margin_top", int(padding.y))
	_margin.add_theme_constant_override(&"margin_bottom", int(padding.y))
	update_minimum_size()


## Text colour = tint mixed [member text_tint_mix] toward pure white.
func _refresh_label_color() -> void:
	if _label == null or _slab == null:
		return
	var mixed := _slab.tint_color.lerp(Color.WHITE, text_tint_mix)
	_label.add_theme_color_override("font_color", Emissive.at(mixed, text_glow_stops))


## The row is exactly its label plus the scene's vertical insets — height is
## content-driven (#343). The label is single-line, so this is one line's
## height plus insets and nothing here depends on the row's own width, which
## is what keeps the stack cycle-free (#588). Width is left to the container.
func _get_minimum_size() -> Vector2:
	if _label == null:
		return Vector2.ZERO
	return Vector2(0.0, _label.get_minimum_size().y + padding.y * 2.0)


## Applies the fan reveal at clock position `t` (0..1): cubic ease-out driving
## scale (start_scale → 1.0) and fade (0 → 1). Matches [method FanPanel.set_progress].
func set_progress(t: float) -> void:
	var eased := Easing.out_cubic(clampf(t, 0.0, 1.0))
	scale = Vector2.ONE * lerpf(start_scale, 1.0, eased)
	var m := modulate
	m.a = eased
	modulate = m

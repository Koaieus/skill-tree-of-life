@tool
class_name LaunchAttackButton
extends Button

## Commits the current attack plan. Enabled-and-visible by UIRoot iff there's
## a plan and it [method AttackPlan.is_valid]; pressed routes to
## [method BattleSystem.launch_attack].
##
## As a FAB over the central viewport (per #28), the button hides entirely
## when there's nothing to launch — the affordance is its appearance, not
## its grey state. Enabled state lights up with a procedural fire shader.
##
## `@tool` so the Command Tray's melee body can be instanced live inside the
## melee sandbox tab — a non-@tool script makes its node a placeholder in the
## editor, and the tray's `set_enabled` / `pressed` wiring would throw
## (`.claude/rules/gdscript-pitfalls.md`). Purely visual either way.
##
## Material pipeline mirrors [AttackModeButton]: one [ShaderMaterial] on the
## bg [ColorRect], one on the [Label], both fed by the same `_push()` so
## param names match across shaders. Tweens drive `hovered` / `active` /
## `_disabled` smoothly so state changes don't snap.
##
## The label and the keycap share one row, `Content`. The width a host authors
## is a floor: [method _fit_width] widens the button to what that row needs.

const TEXT_SHADER := preload("res://ui/attack_mode_bar/attack_mode_button_text.gdshader")
const ANIMATION_TIME: float = 0.25

@export_color_no_alpha var tint: Color = Color(1.0, 0.55, 0.1)
@export_color_no_alpha var hot_color: Color = Color(1.0, 1.0, 0.7)
## How far a disabled button dims its label, as a share of what it dims its
## background by: at 1 the words sink into it. Tentative, easy to change.
@export_range(0.0, 1.0, 0.05) var disabled_text_dim: float = 0.6:
	set(value):
		disabled_text_dim = value
		_disabled = _disabled

var _text_mat := ShaderMaterial.new()
var _materials: Array[ShaderMaterial] = []

var _hover_tweener: Tween
var _active_tweener: Tween
var _disabled_tweener: Tween

@onready var color_rect: ColorRect = $ColorRect
@onready var label: Label = $Content/Label
@onready var _content: HBoxContainer = $Content
@onready var _bg_mat: ShaderMaterial = color_rect.material as ShaderMaterial


var hovered: float = 0.0:
	set(value):
		hovered = value
		_push("glow_strength", value)

var active: float = 0.0:
	set(value):
		active = value
		_push("active_strength", value)

var _disabled: float = 0.0:
	set(value):
		_disabled = value
		_push("disabled_strength", value)
		_text_mat.set_shader_parameter("disabled_strength", value * disabled_text_dim)

## Sole write-path for the button's enabled state. Mirrors to the engine's
## native `disabled` and drives the shader tweens. See AttackModeButton's
## comment on why this exists (direct `disabled =` writes bypass the tween).
var enabled: bool = true: set = set_enabled


func set_enabled(value: bool) -> void:
	enabled = value
	disabled = not value
	_tween_disabled(float(not value))
	_tween_active(1.0 if value else 0.0)


func _ready() -> void:
	# The editor's InputMap lacks project actions; an action-less Shortcut logs an error there.
	if not InputMap.has_action(&"ui_launch_attack"):
		shortcut = null
	update_label_text()
	_content.minimum_size_changed.connect(_fit_width)
	_fit_width()

	_text_mat.shader = TEXT_SHADER
	label.material = _text_mat
	_materials = [_bg_mat, _text_mat]

	_push("tint", tint)
	_push("hot_color", hot_color)
	_push("texture_size", size)
	enabled = not disabled    # snap GDScript var to .tscn-set Button.disabled


func _push(param: String, value: Variant) -> void:
	for mat in _materials:
		mat.set_shader_parameter(param, value)


func update_label_text() -> void:
	if not label: return
	if label.text != text:
		label.text = text


## Anchored content adds nothing to a [Button]'s own minimum, so the row's is
## written here. Never in the scene being edited: a save would bake it in.
func _fit_width() -> void:
	if is_part_of_edited_scene():
		return
	var needed := _content.get_combined_minimum_size().x + _content.offset_left - _content.offset_right
	custom_minimum_size.x = maxf(custom_minimum_size.x, needed)


func _process(_delta: float) -> void:
	_push("mouse_uv", get_local_mouse_position() / size)


func _tween_hover(to: float) -> void:
	if _hover_tweener: _hover_tweener.kill()
	_hover_tweener = create_tween()
	_hover_tweener.tween_property(self, "hovered", to, ANIMATION_TIME)


func _tween_active(to: float) -> void:
	if _active_tweener: _active_tweener.kill()
	_active_tweener = create_tween()
	_active_tweener.tween_property(self, "active", to, ANIMATION_TIME)


func _tween_disabled(to: float) -> void:
	if _disabled_tweener: _disabled_tweener.kill()
	_disabled_tweener = create_tween()
	_disabled_tweener.tween_property(self, "_disabled", to, ANIMATION_TIME)


func _on_mouse_entered() -> void:
	_tween_hover(1.0)


func _on_mouse_exited() -> void:
	_tween_hover(0.0)


func _on_resized() -> void:
	_push("texture_size", size)

@tool
class_name FusedPanel
extends ColorRect
## The house panel: dark fill with gradient, optional animated scanlines,
## per-edge glow, hairline border, sharp corner AA. One shader, two looks; the
## look is which packed scene a site instances (docs/domain/tooltip-fan.md):
## - `glass_panel.tscn` — calm navy gradient, no scanlines; the static UI.
## - `holo_panel.tscn` — teal fill + scanlines; the hover surfaces (tooltip
##   fan, spell tooltip, node inspector).
##
## Each look's constant uniforms (fill, gradient, scanlines, glow width,
## corner) live in ONE shared [ShaderMaterial] `.tres` —
## `glass_panel_material.tres` / `holo_panel_material.tres` — retuned in the
## inspector there. Every instance of a look shares that object, so a look
## batches into one draw call (`.claude/rules/rendering-performance.md`);
## never author an inline material on a skin node.
##
## Genuinely per-panel values (this node's rect [member ColorRect.size],
## [member glow], [member glow_edges], [member glow_energy], [member glow_color],
## [member border_color], [member border_width]) are exported here and ride
## `instance uniform` / `set_instance_shader_parameter`, so tinting one panel
## never breaks its look's batch.

## The look a bare `FusedPanel.new()` (no scene, no material) falls back to.
const GLASS_MATERIAL: ShaderMaterial = preload("res://ui/theme/glass_panel_material.tres")

# --- Edge glow (per-panel) ---

## How much of the glow stroke shows (0 = off). Animated at runtime — e.g.
## [FanPanel]'s idle pulse — so this has to be a live per-instance value, not
## a baked constant.
@export_range(0.0, 1.0, 0.01) var glow: float = 0.0:
	set(v):
		glow = v
		_push_instance(&"glow", v)

## Which borders the glow lights. Bit flags (Top=1, Right=2, Bottom=4,
## Left=8); default 15 = all four.
@export_flags("Top", "Right", "Bottom", "Left") var glow_edges: int = 15:
	set(v):
		glow_edges = v
		_push_instance(&"glow_edges", v)

## EV stops (see [Emissive]) that the shared material's `glow_color` is raised
## by before it's mixed into the border — the term #391 asked for so a panel's
## glow can clear the bloom pass's linear threshold instead of just reading as
## an SDR highlight. Defaults to [constant Emissive.VALUE].
@export_range(0.0, 3.0, 0.05) var glow_energy: float = Emissive.VALUE:
	set(v):
		glow_energy = v
		_push_instance(&"glow_energy", v)

## The glow's identity hue before [member glow_energy] raises it (#1771).
## A tinted site that wants an HDR value passes it through [method Emissive.at]
## (`.claude/rules/hdr-color.md`), never a raw channel above 1.0.
@export var glow_color: Color = Color(0.4, 0.95, 1.0, 1.0):
	set(v):
		glow_color = v
		_push_instance(&"glow_color", v)

# --- Border (per-panel, #1771) ---

## Hairline border stroke colour; its alpha is how strongly it shows.
@export var border_color: Color = Color(0.47, 0.55, 0.75, 0.16):
	set(v):
		border_color = v
		_push_instance(&"border_color", v)

## Hairline border stroke width in pixels (0 = no border).
@export_range(0.0, 8.0, 0.1) var border_width: float = 1.0:
	set(v):
		border_width = v
		_push_instance(&"border_width", v)


func _ready() -> void:
	if material == null:
		material = GLASS_MATERIAL
	resized.connect(_push_size)
	_push_size()
	_push_instance(&"glow", glow)
	_push_instance(&"glow_edges", glow_edges)
	_push_instance(&"glow_energy", glow_energy)
	_push_instance(&"glow_color", glow_color)
	_push_instance(&"border_color", border_color)
	_push_instance(&"border_width", border_width)


func _push_size() -> void:
	_push_instance(&"size", size)


## Per-panel values ride the instance-uniform interface — set on THIS
## CanvasItem, not on the shared look material — so panels sharing one look
## don't fight over one object's uniform state.
func _push_instance(param: StringName, value: Variant) -> void:
	set_instance_shader_parameter(param, value)


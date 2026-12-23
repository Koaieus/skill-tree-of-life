@tool
class_name TempUpgradeButton
extends PanelContainer
## One melee temp-upgrade card (#465): the addon's own glyph + name, painted in
## that addon kind's identity colour, in one of three visually distinct states.
##
## Replaces the `Button.new()` placeholder `MeleeBody._build_upgrade_buttons()`
## used to emit — **owner call 2026-08-29:** *"does button.new in code →
## definitely need a scene"* (`.claude/rules/scene-composition.md`).
##
## [b]Deliberately NOT a [ManageCard].[/b] The two are close — both are a
## tinted, toggleable tray card — but a Manage verb is either armed or not,
## while an upgrade has a third answer: [i]you cannot afford this right now[/i].
## That state is the one most worth making legible here, and folding it into
## `ManageCard` would grow a component five other call sites don't need.
## Merging them is filed as a follow-up on #465, to be judged once both exist.
##
## [b]Nothing here is a new colour.[/b] The glyph is the addon scene's authored
## [member SkillNodeAddon.icon] and the accent is [ActionPalette]'s entry for the
## catalog `id` — the same two reads [TempUpgradeMode] makes for the cursor
## badge, so the card the player presses and the badge that lands on their
## cursor a frame later are the same glyph in the same colour, for free.

signal pressed

## The three sentences this card can say. They are three, not two: the old code
## collapsed "out of blade budget", "not your turn" and "not selected" into
## `Button.disabled` and the theme's grey, which made them one thing.
enum State {
	## Affordable, not armed — clickable, at rest.
	AVAILABLE,
	## This is what your next graph click places.
	ARMED,
	## You cannot afford this right now. Reads as a COST problem rather than an
	## absence: the accent hue stays, drained, so the player can tell that
	## freeing a blade node would bring it back — not that the option is gone.
	UNAFFORDABLE,
}

@export var label_text: String = "":
	set(v):
		label_text = v
		if is_node_ready():
			_title.text = label_text

## The keycap that arms this card, e.g. "Z" — passed IN by
## [method MeleeBody._build_upgrade_buttons] off
## [method PlayerInputController.temp_upgrade_keycap] by catalog index (the
## InputMap binding of the arming action), never hardcoded here. Empty means "no key bound to this catalog slot", and the card
## then prints its bare name rather than an empty pair of brackets.
##
## Rendered as the shared corner [KeyChip] (`ui/common/key_chip.tscn`) — the
## SAME widget the mode tabs and the spell tiles carry, so the tray teaches one
## keycap grammar rather than three (owner call 2026-09-04). It replaced a
## trailing " (K)" in the title; the tooltip still spells the key out in words.
## Empty text hides the chip outright, so an unbound catalog slot shows an
## absence rather than an empty box.
@export var keycap: String = "":
	set(v):
		keycap = v
		if is_node_ready():
			_key_chip.text = keycap
			_restyle()

## The addon's authored glyph. Read off the addon scene by the caller, never
## looked up from a parallel table here (#664's established read).
@export var icon_texture: Texture2D = null:
	set(v):
		icon_texture = v
		if is_node_ready():
			_icon.texture = v

## This addon kind's identity colour, from [ActionPalette]. One colour means
## one addon kind everywhere in the melee panel — the spend pips and the
## blade-pip outlines already use it.
@export var accent: Color = Color.WHITE:
	set(v):
		accent = v
		if is_node_ready():
			_restyle()

## What the NEXT temp of this kind costs the swing
## ([method MeleeAttackPlan.next_temp_costs] — it escalates per placement): every
## currency it spends, listed in the tooltip so "unaffordable" is explicable
## rather than merely visible.
##
## Also painted on the card's face as its [b]price strip[/b]: one [PriceBadge]
## per entry, exactly the currencies listed — the card's authored minimum size
## (in the .tscn) is what keeps a one-badge and a three-badge card the same size.
## That width is a knob (tentative), capped from above: the melee row carries one
## card per catalog kind and must stay inside the tray (`test_melee_body_width.gd`).
@export var costs: Dictionary[StringName, int] = {&"blade_size": 1}:
	set(v):
		costs = v
		if is_node_ready():
			_rebuild_price_strip()
			_restyle()

## The blade-node currency's glyph on the price strip — the melee tab's own
## glyph, authored on the scene. Its hue is the `blade_size` stat's tint.
@export var blade_icon: Texture2D = null:
	set(v):
		blade_icon = v
		if is_node_ready():
			_rebuild_price_strip()

## Whether this card is the currently-armed upgrade. Tracked SEPARATELY from
## affordability so budget changes can never silently clear an arm — the arm is
## [PlayerInputController]'s to own, and this card only mirrors it.
@export var armed: bool = false:
	set(v):
		armed = v
		if is_node_ready():
			_restyle()

## Whether the plan has budget for this upgrade right now (which also folds in
## "it's not your turn" and "there is no plan" — all three mean the same thing
## to the player: not placeable this instant).
@export var affordable: bool = true:
	set(v):
		affordable = v
		if is_node_ready():
			_restyle()

## Derived, never assigned: the single enum a caller (or a test) reads to ask
## "what does this card say right now". [constant State.ARMED] wins over
## [constant State.UNAFFORDABLE] because the arm is what your next click does,
## and a card that is both should still read as selected while it explains why
## the click will not land.
var state: State:
	get:
		if armed:
			return State.ARMED
		return State.AVAILABLE if affordable else State.UNAFFORDABLE

@onready var _button: Button = %Button
@onready var _title: Label = %Title
@onready var _icon: TextureRect = %Icon
## Sized DOWN from the mode tabs' 12px (owner: *"legible enough yet not too big
## compared to the button they sit on"*) — this card is a ~34px-tall tile, not a
## 96px tab, so it takes [constant KeyChip.COMPACT_FONT_SIZE] and tighter
## padding, authored on the instance in the .tscn.
@onready var _key_chip: KeyChip = %KeyChip
@onready var _price_strip: HBoxContainer = %PriceStrip

const _PRICE_BADGE := preload("res://ui/common/price_badge.tscn")


func _ready() -> void:
	_button.pressed.connect(func() -> void: pressed.emit())
	_title.text = label_text
	_key_chip.text = keycap
	_icon.texture = icon_texture
	_rebuild_price_strip()
	_restyle()


## The price strip's badges, in strip order (blade first, then the rest) —
## what the card's face says it costs.
func price_badges() -> Array[PriceBadge]:
	var out: Array[PriceBadge] = []
	for child in _price_strip.get_children():
		if child is PriceBadge:
			out.append(child)
	return out


## One badge per [member costs] entry: `blade_size` first, then every other
## currency in dictionary order, wearing its [method _identity_of] glyph and hue;
## an id no roster knows gets a bare count.
## Old badges are freed synchronously so a reader never sees a stale strip.
func _rebuild_price_strip() -> void:
	for child in _price_strip.get_children():
		_price_strip.remove_child(child)
		child.free()
	var blades: int = costs.get(&"blade_size", 0)
	if blades > 0:
		var def := StatRegistry.get_def(&"blade_size")
		_add_badge(blade_icon, def.tint_color if def != null else Color.WHITE, blades)
	for id in costs:
		if id == &"blade_size":
			continue
		var identity := _identity_of(id)
		_add_badge(identity.icon if identity != null else null,
			identity.tint if identity != null else Color.WHITE, costs[id])


## Who currency [param id] belongs to: the [Element] whose pool pays it, else the
## [Aspect] whose stat caps it, else null.
static func _identity_of(id: StringName) -> Identity:
	var element := ElementRoster.shared().for_stat(id)
	if element != null:
		return element.identity
	var aspect := AspectRoster.shared().for_stat(id)
	return aspect.identity if aspect != null else null


func _add_badge(glyph: Texture2D, hue: Color, amount: int) -> void:
	var badge := _PRICE_BADGE.instantiate() as PriceBadge
	badge.icon = glyph
	badge.tint = hue
	badge.count = amount
	_price_strip.add_child(badge)


## Repaint for the current [member state]. Three visually separate treatments,
## none of them Godot's default `disabled` grey:
##
## - ARMED — filled with the accent, a full-weight accent border, and the title
##   lifted one [constant Emissive.VALUE] stop so the selected card is the only
##   thing in the row that actually blooms.
## - AVAILABLE — a whisper of accent fill, a half-strength border, off-white
##   title. Reads as "clickable, at rest".
## - UNAFFORDABLE — no fill at all and a dashed-thin border, everything faded
##   through alpha while KEEPING the accent hue. The colour identity survives,
##   the substance doesn't: a cost problem, not a missing option.
func _restyle() -> void:
	if _title == null:
		return
	if _key_chip != null:
		# The chip rides the card's own accent, so an armed/unaffordable card
		# and its keycap can never disagree about which upgrade this is.
		_key_chip.accent = accent
	var sb := StyleBoxFlat.new()
	sb.corner_radius_top_left = 9
	sb.corner_radius_top_right = 9
	sb.corner_radius_bottom_right = 9
	sb.corner_radius_bottom_left = 9
	sb.content_margin_left = 11.0
	sb.content_margin_right = 11.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0

	match state:
		State.ARMED:
			sb.bg_color = Color(accent.r, accent.g, accent.b, 0.30)
			sb.set_border_width_all(2)
			sb.border_color = accent
			_title.modulate = Emissive.at(accent, Emissive.VALUE)
			_icon.modulate = Emissive.at(accent, Emissive.LABEL)
			self_modulate = Color.WHITE
		State.AVAILABLE:
			sb.bg_color = Color(accent.r, accent.g, accent.b, 0.07)
			sb.set_border_width_all(1)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
			_title.modulate = Color(0.86, 0.90, 0.95)
			_icon.modulate = accent
			self_modulate = Color.WHITE
		State.UNAFFORDABLE:
			sb.bg_color = Color(0, 0, 0, 0)
			sb.set_border_width_all(1)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.22)
			_title.modulate = Color(accent.r, accent.g, accent.b, 0.40)
			_icon.modulate = Color(accent.r, accent.g, accent.b, 0.28)
			self_modulate = Color.WHITE

	add_theme_stylebox_override(&"panel", sb)
	if _button != null:
		# The overlay Button is `flat` with no text of its own, so toggling
		# `disabled` here can never surface the engine's grey — it only stops
		# the click. Every pixel the player sees comes from _restyle().
		_button.disabled = state == State.UNAFFORDABLE
		_button.button_pressed = armed
	tooltip_text = "%s — costs %s%s%s" % [
		label_text, _cost_text(),
		"" if keycap.is_empty() else "\nPress %s to arm it." % keycap,
		"\nNot enough budget right now." if state == State.UNAFFORDABLE else "",
	]


## "2 blade nodes · 1 poison aspect · 1 Fire pool point" — blade_size first, then
## every other currency: an element by its name, in points of its pool; the rest
## by stat id, spaced.
func _cost_text() -> String:
	var parts: PackedStringArray = []
	var blades: int = costs.get(&"blade_size", 0)
	if blades > 0:
		parts.append("%d blade node%s" % [blades, "" if blades == 1 else "s"])
	for id in costs:
		if id == &"blade_size":
			continue
		var element := ElementRoster.shared().for_stat(id)
		if element != null and element.identity != null:
			parts.append("%d %s pool point%s" % [costs[id], element.identity.noun,
					"" if costs[id] == 1 else "s"])
		else:
			parts.append("%d %s" % [costs[id], String(id).replace("_", " ")])
	return " · ".join(parts)

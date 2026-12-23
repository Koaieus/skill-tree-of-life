@tool
class_name FloaterDirector
extends Node2D

## Translates domain facts on the [Events] bus into [FloaterRequest]s and hands
## them to its [FloatingNumberLayer] renderer. The ONLY thing that knows both
## domain meaning AND the floater-style API — domain objects know neither, the
## renderer knows only the latter.
##
## Lives under Graph/ (shares graph world coords); the renderer is its child and
## an implementation detail. Composition: see floater_director.tscn.

## The renderer this director drives (its own child, wired in the scene).
@export var renderer: FloaterToasterManager
## Injected by the composing scene. When set, a floater anchored at a SkillNode
## the player can't see is suppressed (fog). Null → no gating (headless tests /
## fog-less dev sandboxes). This "should it show" policy is the director's, so
## the renderer stays free of any vision dependency.
@export var vision_system: VisionSystem = null

## Injected by the composing scene: the source of [signal
## AllocationSystem.channel_ended], which floats an aborted channel's reason
## at its node. Null → no channel floaters.
@export var allocation_system: AllocationSystem = null:
	set = _set_allocation_system


## #91/#108 — when set, entity-level toasts (wound/heal, XP gain) for THIS
## entity render at [member player_anchor] (the Hero Sigil Card's FloatAnchor)
## instead of the world-space core. A plain Node2D works unmodified as a
## [FloaterRequest.target]: the anchor lives under the HUD's CanvasLayer while
## the toaster is world-space, and [method FloaterToaster._on_target_moved]
## maps between the two canvases — copying `global_position` across is NOT
## valid and was a real placement bug. AI entities have no HUD card, so they
## keep rising from their core.
##
## Stat-modifier-gain floaters are the deliberate exception (#306): the modifier
## pulse (`AllocationVFX._launch_modifier_pulse`) already flies node → core in
## world space, and [GainedModifierToast] now owns "you just got these" at the
## sigil. Redirecting the pulse's landing floater there too just teleported it
## across canvases (rendering behind the opaque Hero Sigil Card, since the
## world layer draws under the HUD's CanvasLayer) on top of being visually
## redundant. So [method _on_stat_modifier_changed] always targets the core,
## player or not — see [method _emit_at_entity]'s `route_to_player_anchor` arg.
@export var player: Entity = null

## The blade sweep cue: the suffix a damage floater carries when its contact
## was sped up by Heat ([member HitInstance.sweep_factor] above 1) or slowed by
## Cold (below 1), in the matching [method FloaterStyles.sweep] tint. Tentative.
@export var sweep_fast_text: String = "FAST"
@export var sweep_slow_text: String = "SLOW"
@export var player_anchor: Node2D = null

const FloaterStyles := preload("res://ui/floating_number_layer/floater_styles.gd")

## Player-facing text per [signal Events.node_action_denied] reason string.
## The reasons are minted by [method AllocationSystem.stake_denial] /
## [method AllocationSystem.extract_denial] / [method AllocationSystem.cancel_channel_denial] (emitted by [PlayerInputController],
## alongside its allocate and deallocate sites) and by [PlayerInputController.request_temp_upgrade_at]. This
## table is the single place a raw reason becomes words; an unmapped reason
## toasts nothing (better silent than snake_case on screen), so a new reason
## minted without a row here is a missing translation, not a crash.
const _DENIAL_TEXTS := {
	"allocate_denied_unreachable": "OUT OF REACH",
	"deallocate_denied": "CAN'T DEALLOCATE",
	"stake_denied_not_owned": "NOT YOURS",
	"stake_denied_channelling": "EXTRACTING",
	"stake_denied_at_ceiling": "STAKE AT MAX",
	"stake_denied_not_adjacent": "OUT OF REACH",
	"stake_denied_no_sp": "NEED 1 SP",
	"stake_denied": "CAN'T STAKE",
	"extract_denied_not_owned": "NOT YOURS",
	"extract_denied_channelling": "STAKING",
	"extract_denied_at_floor": "NOTHING TO EXTRACT",
	"extract_denied_addon_overflow": "TOO MANY ADDONS",
	"extract_denied_not_adjacent": "OUT OF REACH",
	"extract_denied_no_dp": "NEED 1 DP",
	"extract_denied_no_staked_sp": "NO STAKED SP",
	"extract_denied": "CAN'T EXTRACT",
	"cancel_denied_not_owned": "NOT YOURS",
	"cancel_denied_idle": "NOT CHANNELLING",
	"cancel_denied": "CAN'T CANCEL",
	"temp_upgrade_denied_slot_full": "SLOT FULL",
	"temp_upgrade_denied_budget": "NO BLADE BUDGET",
	"temp_upgrade_denied_aspect": "NEEDS ASPECT",
	"temp_upgrade_denied_pool": "NO ELEMENT POINTS",
	"spell_denied_no_caster": "GEEN CASTER",
}

## Player-facing text per [signal AllocationSystem.channel_ended] reason. A
## landed channel floats nothing — its step is the rim pulse's flash.
const _CHANNEL_END_TEXTS := {
	&"leash": "LEASH BROKEN",
	&"ownership": "CHANNEL LOST",
	&"cancelled": "CANCELLED",
}


func _ready() -> void:
	# #504: the damage NUMBER reads the model, same as the HP bar and the tint.
	# It used to ride a separate `damage_shown` emitted by each VFX coordinator
	# on its own timer, because model mutation happened at t=0 and would have
	# floated the number over a node the projectile hadn't reached. Under design
	# B the hit LANDS at its `arrival_time`, so `skill_node_damaged` already
	# fires on the beat — and one clock cannot drift from itself.
	Events.skill_node_damaged.connect(_on_skill_node_damaged)
	Events.skill_node_healed.connect(_on_skill_node_healed)
	Events.entity_cascade_charged.connect(_on_entity_cascade_charged)
	Events.entity_healed.connect(_on_entity_healed)
	Events.entity_xp_gained.connect(_on_entity_xp_gained)
	Events.stat_modifier_changed.connect(_on_stat_modifier_changed)
	Events.node_action_denied.connect(_on_node_action_denied)
	Events.ui_action_denied.connect(_on_ui_action_denied)


# --- Domain intake → render request -----------------------------------------

func _on_skill_node_damaged(node: SkillNode, amount: float, source: HitInstance) -> void:
	if node == null or amount <= 0.0 or not _node_visible(node):
		return
	var tier := _crit_tier(source)
	var sweep := source.sweep_factor if source != null else 1.0
	var cue := ""
	if sweep > 1.0:
		cue = sweep_fast_text
	elif sweep < 1.0:
		cue = sweep_slow_text
	_emit(node, _damage_text(amount, tier), FloaterStyles.damage(tier),
			cue, FloaterStyles.sweep(sweep > 1.0) if not cue.is_empty() else null)


## Crit rank of the hit behind a damage announcement, or 0 for a normal hit.
##
## [param source] is the [HitInstance] that reached [method SkillNode.take_damage],
## or null — turn regen and scripted damage carry none. Hence the null
## check before the property read.
##
## Reads [member HitInstance.crit_tier] rather than just [member
## HitInstance.is_crit] so the toast escalates on the same field
## `ui/vfx/projectile/projectile.gd` escalates its `_on_crit` visual by — one
## classifier of crit-ness, not two that can disagree. `is_crit` still gates it,
## because the tier is a stacking count and the flag is the decision.
static func _crit_tier(source: HitInstance) -> int:
	if source != null and source.is_crit:
		return maxi(source.crit_tier, 1)
	return 0


## A crit earns a "!" (a second one once several crit sources stacked on the
## hit) — cheap, universally read, and it survives colour-blind viewing, which
## is the one thing none of the crit registers do on their own.
static func _damage_text(amount: float, crit_tier: int) -> String:
	var text := NumFmt.num(amount)
	if crit_tier <= 0:
		return text
	return text + "!".repeat(mini(crit_tier, 2))


## Every heal floats the same way (#504) — an attack heal used to be held back
## here and re-announced by the coordinator on `heal_shown`, but a heal now
## lands on its own `arrival_time` exactly like a hit, so there is nothing left
## to distinguish it from turn regen or a heal aura.
func _on_skill_node_healed(node: SkillNode, amount: float, _source: HitInstance) -> void:
	if node == null or amount <= 0.0 or not _node_visible(node):
		return
	_emit(node, "+%s" % NumFmt.num(amount), FloaterStyles.node_heal())


## One merged toast per forced-dealloc cascade: the HP chip in the node-damage
## style, the wound as a small suffix in the wound tint. A cascade that chips
## nothing (`dealloc_damage` 0) floats the wound span alone as the main text.
func _on_entity_cascade_charged(entity: Entity, chip: int, wound: int) -> void:
	var wound_text := "+%d W" % wound if wound > 0 else ""
	if chip <= 0:
		_spawn_at_core(entity, wound_text, FloaterStyles.entity_wound())
		return
	_spawn_at_core(entity, _damage_text(chip, 0), FloaterStyles.damage(),
		wound_text, FloaterStyles.entity_wound())


func _on_entity_healed(entity: Entity, amount: int) -> void:
	_spawn_at_core(entity, "-%d WOUNDS" % amount, FloaterStyles.entity_heal())
	_spawn_at_core(entity, "+%d SP" % amount, FloaterStyles.entity_heal())


## XP gained — kill rewards and the per-turn income alike. An AI's rises from
## its core (and is fog-gated there).
##
## The PLAYER gets nothing here (#317): their XP feedback is the delta chip on
## the XP gauge itself ([XpDeltaChip]). A toast flying off the Hero Sigil anchor
## was narrating a number the eye was already on, and it competed with the
## gauge's own level-up replay. NPCs keep the core toast — they have no gauge.
##
## No hit flash: XP is a reward, not something happening *to* the core, and the
## per-turn income would strobe every core on the board once a turn.
func _on_entity_xp_gained(entity: Entity, amount: float) -> void:
	if amount <= 0.0 or entity == player:
		return
	_emit_at_entity(entity, "+%s XP" % NumFmt.num(amount), FloaterStyles.xp_gain())


## #70/#79 — a stat modifier became visible on an entity. Render its op-aware
## contribution (e.g. "+10 Strength") at the core, styled by binding + gain/loss.
## Always the world-space core, even for the player (#306) — see the
## `player_anchor` docstring's "deliberate exception".
func _on_stat_modifier_changed(
		entity: Entity, modifier: StatModifier, binding: ModifierBinding.Kind, added: bool) -> void:
	if entity == null or modifier == null or entity.core_location == null:
		return
	var def := StatRegistry.get_def(modifier.stat_id)
	var text := modifier.format()
	var tint: Color = def.tint_color if def != null else Color.WHITE
	_emit_at_entity(entity, text, FloaterStyles.for_modifier(tint, binding, added), false)


## A gated verb was refused. The node already buzzes (#89's shake, generalized
## #404 — [PlayerInputController._on_node_action_denied]); this adds the WHY as
## a short toast at the refused node, so "it shook" never has to stand in for
## "you're out of SP" or "it's out of reach". Fog-gated like any
## node-targeted intake; an unmapped reason stays silent (see [_DENIAL_TEXTS]).
func _on_node_action_denied(node: SkillNode, reason: String) -> void:
	if node == null or not _node_visible(node):
		return
	_emit(node, _denial_text(reason), FloaterStyles.denied())


## A HUD-widget-targeted verb was refused (#743) — the [signal
## Events.ui_action_denied] sibling of [method _on_node_action_denied]. Same
## reason table, same [method _denial_text], but no [method _node_visible] fog
## gate (a HUD button the player is looking at is never fogged) and the
## harsher [method FloaterStyles.denied_alert] register — this path exists for
## refusals the player caused by directly clicking a widget, which reads as
## more of an alarm than a board-side gate bump.
func _on_ui_action_denied(anchor: Node2D, reason: String) -> void:
	if not is_instance_valid(anchor):
		return
	_emit(anchor, _denial_text(reason), FloaterStyles.denied_alert())


static func _channel_end_text(reason: StringName) -> String:
	return _CHANNEL_END_TEXTS.get(reason, "") as String


## A channel closed without landing: float why at its node, in the deny
## register, fog-gated like every node-targeted intake. Never reads
## [param _previous_owner] — the owner may already be gone.
func _on_channel_ended(node: SkillNode, _previous_owner: Entity, reason: StringName) -> void:
	if node == null or not _node_visible(node):
		return
	_emit(node, _channel_end_text(reason), FloaterStyles.denied())


func _set_allocation_system(value: AllocationSystem) -> void:
	if allocation_system != null and allocation_system.channel_ended.is_connected(_on_channel_ended):
		allocation_system.channel_ended.disconnect(_on_channel_ended)
	allocation_system = value
	if allocation_system != null and not allocation_system.channel_ended.is_connected(_on_channel_ended):
		allocation_system.channel_ended.connect(_on_channel_ended)


static func _denial_text(reason: String) -> String:
	return _DENIAL_TEXTS.get(reason, "") as String


# --- Helpers ----------------------------------------------------------------

func _emit(target: Node2D, text: String, style: FloaterStyle,
		suffix_text: String = "", suffix_style: FloaterStyle = null) -> void:
	if renderer == null or text.is_empty():
		return
	var req := FloaterRequest.new()
	req.target = target
	req.text = text
	req.style = style
	req.suffix_text = suffix_text
	req.suffix_style = suffix_style
	renderer.spawn(req)


## Flash the core itself so the number isn't the only signal — a wound/heal feels
## like an event happening to the core, not just a number popping up nearby —
## then route the actual toast to [method _resolve_target] (Hero Sigil Card
## anchor for the bound player, core for everyone else).
func _spawn_at_core(entity: Entity, text: String, style: FloaterStyle,
		suffix_text: String = "", suffix_style: FloaterStyle = null) -> void:
	if _emit_at_entity(entity, text, style, true, suffix_text, suffix_style):
		entity.core_location.play_hit_flash()


## Route one entity-level fact to wherever that entity's toasts belong: the Hero
## Sigil Card anchor for the bound player, its world-space core for everyone
## else — where the fog gate also applies (a toast on a core you can't see would
## leak the AI's position). [param route_to_player_anchor] lets a caller opt out
## of the sigil redirect even for the player (stat-modifier gains, #306 — see
## the `player_anchor` docstring). Returns whether anything was actually shown,
## so a caller can keep an accompanying effect in step with it.
func _emit_at_entity(
		entity: Entity, text: String, style: FloaterStyle,
		route_to_player_anchor: bool = true,
		suffix_text: String = "", suffix_style: FloaterStyle = null) -> bool:
	if entity == null or entity.core_location == null:
		return false
	var core := entity.core_location
	var target := _resolve_target(entity, core, route_to_player_anchor)
	if target == core and not _node_visible(core):
		return false
	_emit(target, text, style, suffix_text, suffix_style)
	return true


func _resolve_target(entity: Entity, core: Node2D, route_to_player_anchor: bool) -> Node2D:
	if route_to_player_anchor and entity == player and is_instance_valid(player_anchor):
		return player_anchor
	return core


func _node_visible(node: SkillNode) -> bool:
	if vision_system == null:
		return true
	return vision_system.is_visible(node)

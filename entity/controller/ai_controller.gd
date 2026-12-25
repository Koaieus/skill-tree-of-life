class_name AIController
extends EntityController

## Minimum-viable NPC controller: no turn phases; it sequences its own actions
## within the single turn. Budget-driven: recon, growth, then an AP loop scoring
## ranged, magic (and `AiBladeRollout` melee) candidates. The AI emits commands
## through `_submit_and_wait`, never calls systems; Dormant Cores are scenery until
## a wall; each AI acts on its own fog (`AiRecon`).
## See docs/domain/ai-controller.md

## Every decision this AI makes on its turn (growth allocation, attack pick,
## or "nothing sensible") — ALWAYS, regardless of [member debug_trace]. No
## production listener yet; this is the seam a future HUD overlay or
## DebugClipboard fan connects to on the controller it was handed.
## [param summary] is a short human-readable description of the decision.
signal decided(summary: String)

const _DEFAULT_TURN_DELAY := 0.4

## No-run fallback base for [member rng]'s seed — `GameSession` may
## hold no live run at all (`dev_sandbox.tscn`, most unit fixtures). A fixed,
## distinctly-named constant, deliberately NOT [constant RunConfig
## .resolve_seed]'s own `1`: a real run can legitimately resolve to seed 1,
## and sharing the value would make "no run" and "a run that drew 1"
## indistinguishable while staring at a divergence. Never `randomize()` —
## reproducible is the whole point (tests/replays pin [member rng] directly).
const _NO_RUN_RNG_BASE_SEED := 823

## Two-tier gate for ranged + magic: a cheap ungated heuristic
## ([method AiCombatScorer.cheap_estimate]) ranks every candidate, and only
## the top K get a real gate-accurate [method AttackPlan.resolve] (the
## [code]EntityCombat.snapshot[/code] cost exists to budget). Mirrors
## [constant AiBladeRollout._FINALIST_COUNT]'s shape and value — the cost
## arithmetic that justified the whole approach assumed the same K across all
## three modes (`3 modes x 3 finalists x 11.58ms ~= 104ms`), so this stays in
## lockstep with melee's own constant rather than drifting to a tuned number
## nobody asked for (D2: "the worst has passed", not a millisecond target).
## The estimate is raw damage only, blind to the infusion a caster's capacity
## buys: within one spell and target, an estimate tie goes to the bigger fill
## cap (from FIGHTER up), the order pick_best's tie reads — never a wider K.
## Below this count, gating is a no-op — every candidate is both cheaply AND
## gate-accurately scored, identically to the earlier exhaustive behaviour.
const _CANDIDATE_GATE_K := 3
## Arrows a kill-sized volley carries BEYOND arrows-to-kill — the
## owner's "+ margin": a shadow-world resolve is exact for the seed it rolled,
## the live launch rolls its own, so one spare arrow covers a crit that does
## not repeat. Tuning: owner tunes (hub); never a per-target formula.
const KILL_MARGIN_ARROWS := 1
## The authored [AmmoType] roster a volley's composition follows — the AI has
## no composer (owner, 2026-09-18), so [method _compose_volley]'s loading
## order IS its composition policy.
const _AMMO_TYPES: AmmoTypeRoster = preload("res://attack/ammo/ammo_type_roster.tres")
## The temp upgrade a phantom clamp becomes at launch — a kind is its scene.
const _CLAMP_ADDON: PackedScene = preload("res://skill_node/addons/defs/clamp_addon.tscn")

## Attribute stat ids in class-attribute order — the ring spender's tie-break.
const _RING_SCHOOL_ORDER: Array[StringName] = [&"strength", &"dexterity", &"intelligence", &"constitution", &"perception", &"wisdom"]
## T1, then T2, then the keystone (tier 0).
const _RING_TIER_ORDER: Array[int] = [1, 2, 0]

## Diagnostic only (the "count it before trusting the arithmetic" ask) —
## how many candidates PASS 1 validated (cheaply) before the two-tier gate
## trimmed to [constant _CANDIDATE_GATE_K], and how many survived, for the
## LAST gather of each mode this turn. Read by
## `test/perf/bench_ai_turn.gd`'s candidate-count instrumentation; nothing in
## this class's own control flow reads them back.
var last_ranged_candidate_count: int = 0
var last_ranged_promoted_count: int = 0
var last_magic_candidate_count: int = 0
var last_magic_promoted_count: int = 0

## Synced from Settings.current.ai_turn_delay at _ready unless a caller
## already overrode it (tests set this explicitly before add_child, to a
## value other than the compile-time default, to control pacing/avoid
## take_turn recursion — see .claude/rules/turn-manager.md).
@export var turn_delay: float = _DEFAULT_TURN_DELAY
## The AI difficulty ladder. Each rung switches habits ON in
## [method AiCombatScorer.score] at the same x1 weight — a higher tier knows
## more tricks, it never weighs the same trick harder:
## BRAWLER raw EV (+ kill preference), every spell filled to its base cap;
## FIGHTER + cut-vertex, + overclock (each caster fills to its own capacity
## and an equal score on one target goes to the bigger cap); TACTICIAN
## + enemy-weak-point and self-shape risk; WARLORD + kill-XP ("hunts the rich
## kill"). The same int also drives the melee handle ladder
## ([method AiBladeRollout._propose_blade_selections]). Names are placeholders.
## One habit sits outside the scorer: from [member element_spend_tier] up every
## launch carries the element load its pools afford ([AiElementLoad]).
enum Tier { BRAWLER, FIGHTER, TACTICIAN, WARLORD }
const DEFAULT_TIER := Tier.TACTICIAN
## The controller's single behavior-shaping knob — see [enum Tier].
@export var ai_tier: Tier = DEFAULT_TIER
## The lowest [member ai_tier] that spends its element pools: from this rung up
## the attack the AI chose is launched with the largest reach and then the
## stacks its pools afford ([method _element_load]), unscored. Tentative, easy
## to change; it gates behaviour and draws nothing.
@export var element_spend_tier: Tier = Tier.FIGHTER
## Seeded off [code]GameSession.config.seed[/code] (owner 2026-09-10:
## "AI only runs by authority so option 1 should be fine even for
## multiplayer") mixed with a per-ENTITY discriminator — every AI on the
## board sharing the bare run seed would draw the identical sequence, so
## e.g. requirement 6's `rng.randi_range(ai_tier, ai_tier + 1)` would pick the
## same handle length for every AI on turn 1. Null sentinel: [method _ready]
## seeds a real one unless a caller already set one (tests set this
## explicitly before add_child, exactly as they already do for
## [member turn_delay]). Never [method RandomNumberGenerator.randomize] —
## reproducible is the point.
## Plain var, not `@export`: RandomNumberGenerator is RefCounted, not a
## Resource/Node/built-in, and `@export` only accepts those. Tests set it
## the same way regardless — directly, before `add_child`.
var rng: RandomNumberGenerator = null
## Verbose `print_rich` trace of candidate scoring / chosen action to the
## console. [signal decided] fires regardless of this toggle —
## this only gates the local console sink.
@export var debug_trace: bool = false
## The AI's three system deps, set by whoever builds the controller
## (the level's composition root in production; a test wires bare ones).
## Nothing is discovered: a missing [member command_applier] or
## [member battle_system] means the AI warns and idles through that step.
##
## There is deliberately no `allocation_system_override` any more: the
## AI no longer holds a reference it could mutate the world through — every
## allocation goes out as a [Command].
@export var command_applier: CommandApplier = null
@export var battle_system: BattleSystem = null
## Supplies [AiCombatScorer]'s kill-XP preview (what WARLORD hunts). Null = no
## preview, so every tier below WARLORD scores the same.
@export var loot_system: LootSystem = null


func _ready() -> void:
	super._ready()
	if turn_delay == _DEFAULT_TURN_DELAY:
		turn_delay = Settings.current.ai_turn_delay
	Settings.changed.connect(_on_settings_changed)
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = _resolve_rng_seed()


func _on_settings_changed(key: StringName, value: Variant) -> void:
	if key == &"ai_turn_delay":
		turn_delay = value


## The run seed (or [constant _NO_RUN_RNG_BASE_SEED] with no live run) mixed
## with a per-entity discriminator, so every AI on the board draws its own
## sequence rather than the one shared stream `GameSession.config.seed` would
## give them all. The discriminator must be STABLE and REPRODUCIBLE — the same
## on every machine and across a reload of the same run — so it is never
## `entity_id` (minted by entry order into `entities_container`, the same
## per-process-order trap `.claude/rules/graph.md` calls out for accessors)
## and never `get_instance_id()`. [member Entity.core_location]'s
## [method Graph.get_stable_id] is: one core per entity, and procgen assigns
## starting nodes deterministically off the same resolved seed. Falls back to
## [member Entity.display_name] for a coreless fixture entity (most unit
## tests) — good enough there since nothing in a fixture asks two same-named
## entities to roll independently in the same test.
func _resolve_rng_seed() -> int:
	var base := GameSession.config.seed \
			if GameSession.is_active() else _NO_RUN_RNG_BASE_SEED
	var discriminator := ""
	if entity != null:
		if entity.core_location != null and entity.navigator != null \
				and entity.navigator.graph != null:
			discriminator = "core:%d" % entity.navigator.graph.get_stable_id(entity.core_location)
		else:
			discriminator = "name:%s" % entity.display_name
	return hash("%d:%s" % [base, discriminator])


func take_turn() -> void:
	# A non-authority peer never originates mutations (the non-authority-never-originates
	# contract, already enforced for SkillDustAddon's claim flow — see
	# CommandApplier.is_authority) — and the AI's decisions are
	# real submissions, so a MIRROR peer's own copy of this controller would
	# decide and submit independently of the host's AI the instant its local
	# TurnManager hands this entity the turn (which a mirrored EndTurnCommand
	# does). Bail before the decision loop runs at all: this entity's turn
	# crosses the wire as the authority's commands, never ours.
	var applier := command_applier
	if applier != null and not applier.is_authority:
		return

	# Opening beat so the handover reads. NPC v1 never voluntarily deallocates.
	await _wait()
	if not _continue():
		return

	await _spend_ring_points()

	var visible_enemies := AiRecon.visible_enemy_nodes(entity)
	var saw_hostile := not visible_enemies.is_empty()

	# Spend all available SP on frontier growth, fog-aware or not — the
	# fog short-circuit only gates the ATTACK step below.
	visible_enemies = await _spend_skill_points(visible_enemies)
	saw_hostile = saw_hostile or not visible_enemies.is_empty()

	# Only NOW is "boxed in" a fact: the question is whether growth has run out
	# of board, so it has to be asked after growth has taken everything it can.
	# A capped NPC unlocks Dormant Cores for the rest of this turn —
	# they stay scenery for everyone else, see [method AiRecon.is_ai_target].
	var was_capped := _refresh_dormant_core_stance()
	if was_capped:
		var unlocked := AiRecon.visible_enemy_nodes(entity)
		# Announce only when the stance actually revealed something. Being
		# boxed in by real enemies is the common case and says nothing about
		# dormant cores — a decide line there would be noise, and it is what
		# the parity golden would read as drift.
		if unlocked.size() > visible_enemies.size():
			_decide("growth-capped — %d dormant core(s) unlocked as targets" \
					% (unlocked.size() - visible_enemies.size()))
		visible_enemies = unlocked
		saw_hostile = saw_hostile or not visible_enemies.is_empty()

	if not saw_hostile:
		_decide("no visible hostile — growth only")
		_end_turn()
		return

	# Attack loop: score every ranged/magic/melee candidate against every
	# visible hostile, execute the best, re-evaluate — the board changed (a
	# dent, a kill), so re-running recon + enumeration each pass is what makes
	# dent-then-finish fall out naturally instead of needing special-casing.
	#
	# Two economies: melee and magic cost AP; a volley costs
	# 0 AP and spends arrows + per-leaf shots + a volley at its target instead. So the
	# loop runs while EITHER can still act — at 0 AP only ranged is gathered —
	# and the owner's fire-to-kill / reload policy (owner, 2026-09-18) sits
	# in front of the pick: *"fires min(shots_left, arrows-to-kill + margin)
	# per target, greedy over scored targets, never single-shots, reloads when
	# stock < Σ shots_left and no kill is on the table."* The sizing lives in
	# [method _gather_ranged_candidates]; the reload-vs-fire order is here.
	if entity.stat_board != null:
		var ap: PoolStat = entity.stat_board.action_points
		var reload_stalled := false
		while _continue():
			visible_enemies = AiRecon.visible_enemy_nodes(entity)
			if visible_enemies.is_empty():
				break
			var has_ap := ap != null and ap.available() > 0
			var best := _best_attack_candidate(visible_enemies, not has_ap)
			# A kill on the table fires first; otherwise a due reload (1 AP)
			# tops the quiver up BEFORE the chip volley, so the chip is as
			# large as the leaves can carry. Bounded: each reload spends AP, and
			# one refused (or with no applier to take it) spends none and would
			# be due again, so it stops the reloading for the turn.
			var no_kill_volley := best == null \
					or (best.mode == BattleSystem.AttackMode.RANGED and not best.is_kill)
			if no_kill_volley and not reload_stalled and _reload_is_due():
				if await _reload():
					await _wait()
					continue
				reload_stalled = true
				continue
			if best == null:
				_decide("no reachable attack this turn")
				break
			# BattleSystem.launch_attack() has bail-outs (insufficient AP for
			# outcome.ap_cost) that return WITHOUT deducting
			# anything or clearing the plan — _execute_candidate still reports
			# true since it awaited the call. Without this guard the loop would
			# re-enumerate, re-pick the same candidate, and spin forever
			# (synchronously, at turn_delay = 0). Break on no observed progress
			# — AP for melee/magic, the volleys at the target for ranged — instead of
			# trusting the return value alone.
			var ap_before: float = ap.current if ap != null else 0.0
			var volleys_before := entity.volleys_at(best.target)
			if not await _execute_candidate(best):
				_decide("attack execution failed: %s" % best.trace)
				break
			var ap_now: float = ap.current if ap != null else 0.0
			if ap_now >= ap_before and entity.volleys_at(best.target) <= volleys_before:
				_decide("attack committed but nothing was spent — stopping: %s" % best.trace)
				break
			_decide(best.trace)
			await _wait()

	# A cleared Dormant Core frees the node it held, and the SP the growth loop
	# above couldn't spend is still banked — so a capped NPC walks through the
	# door it just opened THIS turn rather than next. Only reachable when the
	# unlock fired: an uncapped NPC left the growth loop with nothing to buy.
	if was_capped:
		visible_enemies = await _spend_skill_points(visible_enemies)

	_end_turn()


## Spend every available SP on frontier growth, returning the enemy list as of
## the last allocation — territory changes each pass, so recon is re-run (a new
## leaf can put a previously-out-of-range hostile in vision). Returns rather
## than mutates: reassigning the parameter would not reach the caller.
##
## Runs twice per turn — once before the attack step, once after, so
## a Dormant Core cleared for being in the way is walked through on the same
## turn. Idempotent when there is nothing to buy: the first `_try_allocate_frontier`
## returns false and the loop breaks.
func _spend_skill_points(visible_enemies: Array[SkillNode]) -> Array[SkillNode]:
	if entity.stat_board == null:
		return visible_enemies
	var sp: SkillPointStat = entity.stat_board.skill_points
	if sp == null:
		return visible_enemies
	# Un-inlined loop: the allocation suspends until the applier has
	# applied it, and `await` cannot live inside a `while` condition.
	while sp.current > 0 and _continue():
		if not await _try_allocate_frontier(visible_enemies):
			break
		await _wait()
		visible_enemies = AiRecon.visible_enemy_nodes(entity)
	return visible_enemies


## The NPC inner-ring spender, run at turn start: the highest school's sector
## — T1 on both aspects, then T2 on both, then the keystone — among the cells
## buyable right now, one [SpendRingCellCommand] per cell (adjacency moves
## after every buy, so the candidates are re-asked each time). Schools rank by
## the entity's attribute value, ties by [constant _RING_SCHOOL_ORDER]. When
## nothing in the top sector is buyable, the rest stays banked.
func _spend_ring_points() -> void:
	var table := _ring_table()
	var pool: PoolStat = entity.stat_board.ring_points if entity != null and entity.stat_board != null else null
	if table == null or pool == null:
		return
	var school := _ring_school()
	while pool.available() > 0:
		var pick := _pick_ring_cell(table, school)
		if pick == &"" or pool.available() < table.cell(pick).cost:
			return
		_decide("ring — %s" % pick)
		# Queued like any other command: await its verdict before re-asking
		# adjacency for the next pick.
		if not await _submit_and_wait(SpendRingCellCommand.new(entity.entity_id, pick)):
			return


func _ring_table() -> RingTable:
	if command_applier == null or command_applier.ring_system == null:
		return null
	return command_applier.ring_system.table()


## The attribute this entity is highest in; the first of
## [constant _RING_SCHOOL_ORDER] wins a tie.
func _ring_school() -> StringName:
	var best := &""
	var best_value := -INF
	for id in _RING_SCHOOL_ORDER:
		var stat := entity.stat_board.get_stat(id)
		if stat != null and float(stat.get_value()) > best_value:
			best = id
			best_value = float(stat.get_value())
	return best


func _pick_ring_cell(table: RingTable, school: StringName) -> StringName:
	var buyable := table.buyable(entity.ring_spent)
	for tier in _RING_TIER_ORDER:
		for cell_name in buyable:
			var c := table.cell(cell_name)
			if c.tier == tier and c.sector != null and c.sector.id == school:
				return cell_name
	return &""


## Re-decide, for this turn only, whether Dormant Cores are worth this NPC's AP
## — true iff it is growth-capped ([method AiRecon.is_growth_capped]). Returns
## the capped verdict; the stance itself lands on
## [member Entity.ai_growth_capped], which is where both halves of the
## AI target filter read it (list building AND swing valuation — see
## [method AiRecon.is_ai_target]).
##
## Always ASSIGNS rather than only setting on true: the flag must not outlive
## the turn that earned it, or an NPC that broke out once keeps shooting
## scenery forever.
func _refresh_dormant_core_stance() -> bool:
	var capped := AiRecon.is_growth_capped(entity)
	entity.ai_growth_capped = capped
	return capped


## Hand the turn back, as an [EndTurnCommand] rather than a direct
## [method TurnManager.end_turn] — the clock is a mutation like any other.
## Not awaited: it is the last thing this turn does, and the applier
## running the next entity's turn inside it is exactly the shape the queue is
## built for. Still gated on [method _continue] — an AI that died mid-turn
## must not end someone else's.
func _end_turn() -> void:
	if _continue():
		_submit(EndTurnCommand.new(entity.entity_id))


## Emits [signal decided] unconditionally, and mirrors it to the
## console when [member debug_trace] is on. The single seam both channels
## go through.
func _decide(summary: String) -> void:
	decided.emit(summary)
	if debug_trace:
		print_rich("[AIController] %s: %s" % [entity.display_name, summary])


func _try_allocate_frontier(visible_enemies: Array[SkillNode]) -> bool:
	var graph := _graph_or_null()
	if graph == null:
		return false
	var candidate := _pick_frontier_node(visible_enemies)
	if candidate == null:
		return false
	return await _submit_and_wait(
			AllocateCommand.new(entity.entity_id, graph.get_stable_id(candidate)))


## Frontier = unowned node adjacent to a node this entity already owns.
## Scored via [method AiCombatScorer.score_frontier] — directional-toward-
## enemies + a tactical-enable bonus for a pick that turns a near-miss ranged
## kill into a landed one (acceptance: tactical-leaf-for-near-miss-kill).
## No visible enemies -> first match, there's nothing to score against yet.
func _pick_frontier_node(visible_enemies: Array[SkillNode]) -> SkillNode:
	var graph := entity.navigator.graph if entity.navigator != null else null
	if graph == null:
		return null
	var frontier := AiRecon.frontier_nodes(entity)
	if frontier.is_empty():
		return null
	if visible_enemies.is_empty():
		return frontier[0]
	var near_miss := AiCombatScorer.near_miss_targets(entity, visible_enemies)
	var best: SkillNode = null
	var best_score := -INF
	for candidate in frontier:
		var s := AiCombatScorer.score_frontier(candidate, entity, visible_enemies, near_miss)
		if s > best_score:
			best_score = s
			best = candidate
	return best


## Every ranged + magic + melee candidate against every visible hostile,
## scored via [AiCombatScorer].
## [param ranged_only]: at 0 AP a magic or melee candidate could still
## outscore a volley, get picked, bail in `launch_attack` and end the loop
## with the volley unfired — so out of AP, only the 0-AP mode is enumerated.
func _best_attack_candidate(visible_enemies: Array[SkillNode], ranged_only: bool = false) -> AiCombatScorer.ScoredCandidate:
	var candidates: Array[AiCombatScorer.ScoredCandidate] = []
	candidates.append_array(_gather_ranged_candidates(visible_enemies))
	if not ranged_only:
		candidates.append_array(_gather_magic_candidates(visible_enemies))
		candidates.append_array(_gather_melee_candidates(visible_enemies))
	return AiCombatScorer.pick_best(candidates)


## Owner (2026-09-18): the AI *"reloads when stock < Σ shots_left and no kill
## is on the table"* — the kill half is the caller's; this is the stock half,
## plus what makes the AP worth it: the entity can pay ([method Entity
## .can_reload]) and the mint would grow the stock ([method _reload_has_room]).
## Stock is [method _covering_stock]. Σ shots_left is over every firing
## position the entity holds, not one target's reaching subset — the question
## is "could my leaves fire more than I carry", whoever the target is.
func _reload_is_due() -> bool:
	if entity == null or entity.stat_board == null or not entity.can_reload():
		return false
	var quiver := entity.stat_board.arrows as Quiver
	if quiver == null or not _reload_has_room(quiver):
		return false
	var stock := _covering_stock(quiver)
	var probe := RangedAttackPlan.new()
	probe.attacker = entity
	var shots := 0
	for leaf in probe.get_firing_positions():
		shots += leaf.shots_left()
	return stock < shots


## The arrows [param quiver] can put in a volley: every arrow held, plain and
## special — but 0 when scouts are all there is, since [method
## _gather_ranged_candidates] offers no volley of scouts alone.
func _covering_stock(quiver: Quiver) -> int:
	return quiver.total_stock() if _stocks_a_non_scout(quiver) else 0


func _stocks_a_non_scout(quiver: Quiver) -> bool:
	for t in _AMMO_TYPES.types:
		if not t.is_scout() and quiver.stock_of(t.id) > 0:
			return true
	return false


## Whether a reload would grow [method _covering_stock], read off [method
## Entity.reload_yield] before the AP is paid: some minted type has room in its
## bin — plain arrows below capacity, a special below its own [member
## AmmoType.max_stock] (ADR 0041: specials bank outside capacity, so a full plain
## quiver is not a full quiver). A minted scout counts only beside a non-scout
## already in stock.
func _reload_has_room(quiver: Quiver) -> bool:
	var scouts_count := _stocks_a_non_scout(quiver)
	var mint := entity.reload_yield()
	for id in mint:
		var t := _AMMO_TYPES.by_id(id)
		if t == null or (t.is_scout() and not scouts_count):
			continue
		if quiver.room_for(id, t.max_stock) > 0:
			return true
	return false


## Submit a [ReloadCommand] and report whether it grew [method _covering_stock] —
## the loop's progress signal. [method _reload_has_room] already promised the
## growth, so false means the command was not applied.
func _reload() -> bool:
	var quiver := entity.stat_board.arrows as Quiver
	var before: int = quiver.total_stock()
	var covering := _covering_stock(quiver)
	var ok := await _submit_and_wait(ReloadCommand.new(entity.entity_id))
	var after: int = quiver.total_stock()
	_decide("reload: %d → %d arrows" % [before, after])
	return ok and _covering_stock(quiver) > covering


## The typed composition of an [param n]-arrow volley from the live quiver.
## Loaded by priority: every special that is no scout
## ([method AmmoType.is_scout]) in roster `order`, then the base arrow, then
## scouts on the shots still free. Each bin contributes at most what it holds.
## Listed, and so fired and landed, in roster `order`. On the shipped roster
## that is the loading order too, so a smaller [param n] is a prefix of a
## larger one in landing order; the kill-sized re-compose relies on it.
func _compose_volley(n: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var counts: Dictionary = {}
	var quiver := entity.stat_board.arrows as Quiver
	if quiver == null or n <= 0:
		return list
	var roster := _AMMO_TYPES.sorted()
	var specials: Array[AmmoType] = []
	var scouts: Array[AmmoType] = []
	for t in roster:
		if t.is_scout():
			scouts.append(t)
		elif t.id != AmmoTypeRoster.BASE_ID:
			specials.append(t)
	var loading := specials + [_AMMO_TYPES.base_type()] + scouts
	var remaining := n
	for t: AmmoType in loading:
		var take := mini(remaining, quiver.stock_of(t.id))
		if take > 0:
			counts[t.id] = take
			remaining -= take
	# Fired in the roster's authored order: the AI keeps no card order.
	for t in roster:
		if counts.has(t.id):
			list.append({"type": t.id, "count": int(counts[t.id])})
	return list


## Whether [param volley] holds an arrow that is no scout. Scouts alone are no
## attack; a type that deals no damage but is no scout (blindness) is one.
func _holds_a_non_scout(volley: Array[Dictionary]) -> bool:
	for entry in volley:
		if not _AMMO_TYPES.by_id(entry.type).is_scout():
			return true
	return false


## Bounded melee rollout — see [AiBladeRollout] for the reach-bound rejection
## / steerable-proposal / two-tier-evaluation pipeline. Empty when the entity
## has no territory to pivot from or no candidate reaches a visible enemy.
func _gather_melee_candidates(visible_enemies: Array[SkillNode]) -> Array[AiCombatScorer.ScoredCandidate]:
	return AiBladeRollout.gather_melee_candidates(
			entity, visible_enemies, ai_tier, rng, loot_system)


## Two-tier gated: [method AttackPlan.is_valid] is the cheap PASS
## 1 — no shadow world, no snapshot (see [method AttackPlan.validate]) — so
## every reachable target is enumerated and cheaply ranked for free. It judges
## the largest volley [method _compose_volley] makes, the one PASS 2 resolves,
## never the plan's plain-arrow default; a volley of scouts alone is no
## candidate ([method _holds_a_non_scout]). Only the
## top [constant _CANDIDATE_GATE_K] then pay for the real
## [method AttackPlan.resolve] in PASS 2. `order.sort()` after the promotion
## restores fog-list order among the survivors: below the gate (the common
## case in every existing fixture — visible-enemy counts rarely exceed K) this
## is byte-for-byte the old exhaustive enumeration, same order, same scores.
func _gather_ranged_candidates(visible_enemies: Array[SkillNode]) -> Array[AiCombatScorer.ScoredCandidate]:
	var out: Array[AiCombatScorer.ScoredCandidate] = []
	var raw_damage: float = float(entity.stat_board.ranged_damage.value) \
			if entity.stat_board != null and entity.stat_board.ranged_damage != null else 0.0
	# No firing node is known at rank time: the entity board's pierce terms.
	var pierce: FoldTerms = null
	if entity.stat_board != null and entity.stat_board.armor_pierce != null:
		var none: Array[ModifierBins] = []
		pierce = entity.stat_board.armor_pierce.resolve_with(none)
	var reachable: Array[SkillNode] = []
	for target in visible_enemies:
		var plan := RangedAttackPlan.new()
		plan.attacker = entity
		plan.target = target
		plan.ammo = _compose_volley(plan.max_n())
		if plan.is_valid() and _holds_a_non_scout(plan.ammo):
			reachable.append(target)
	var order := AiBladeRollout.top_k_indices(
			reachable,
			func(a: SkillNode, b: SkillNode) -> bool:
				return AiCombatScorer.cheap_estimate(a, raw_damage, pierce) > AiCombatScorer.cheap_estimate(b, raw_damage, pierce),
			_CANDIDATE_GATE_K)
	last_ranged_candidate_count = reachable.size()
	last_ranged_promoted_count = order.size()
	order.sort()
	for i in order:
		var target := reachable[i]
		var plan := RangedAttackPlan.new()
		plan.attacker = entity
		plan.target = target
		# Size the volley to the kill: resolve the LARGEST volley the
		# leaves and quiver allow, read arrows-to-kill off that outcome, and
		# — when it kills with arrows to spare — re-resolve at kill + margin
		# so the scored outcome IS the launched one. No kill on the table:
		# fire everything (the chip is as large as it can be). Never one
		# arrow when more would do — "never single-shots".
		plan.ammo = _compose_volley(plan.max_n())
		var outcome := plan.resolve()
		var to_kill := AiCombatScorer.arrows_to_kill(outcome, target, entity)
		if to_kill > 0 and to_kill + KILL_MARGIN_ARROWS < plan.n():
			plan.ammo = _compose_volley(to_kill + KILL_MARGIN_ARROWS)
			outcome = plan.resolve()
		var c := AiCombatScorer.score(BattleSystem.AttackMode.RANGED, outcome, target, entity, ai_tier,
				0, loot_system)
		c.ammo = plan.ammo.duplicate(true)
		c.trace += " n=%d" % plan.n()
		out.append(c)
	return out


## Every (known spell x eligible casting source x visible hostile target)
## combination whose plan validates, via the shared `SpellTargetUnion` (enumeration
## only, never its pick). Fog is applied per caller; the range test stays
## necessary. Two-tier gated: PASS 1 enumerates, PASS 2 resolves the top-K.
## See docs/domain/ai-controller.md
func _gather_magic_candidates(visible_enemies: Array[SkillNode]) -> Array[AiCombatScorer.ScoredCandidate]:
	var out: Array[AiCombatScorer.ScoredCandidate] = []
	if entity.spellbook == null or entity.navigator == null:
		return out
	var spells := entity.spellbook.spells
	if spells.is_empty():
		return out
	var graph := entity.navigator.graph
	# Visible enemy -> its index in the fog list, built once for the whole
	# gather. Doubles as the fog membership test and as the sort key that
	# restores this function's candidate order — see the note above.
	var visible_order: Dictionary[SkillNode, int] = {}
	for i in visible_enemies.size():
		visible_order[visible_enemies[i]] = i

	# PASS 1 — identity only, no resolve. Each entry is
	# [SpellDef, SkillNode source, SkillNode target, float raw_damage];
	# raw_damage is the seed-hit formula's own un-mitigated input
	# (SpellResolver.impact_damage — a percent-basis spell's is its fraction),
	# constant per (spell, source) so it's read once per source, not once per
	# target.
	var pre: Array = []
	var pierce_by_source: Dictionary = {}
	for spell in spells:
		# The plan rides along for a non-NodeTargeting spell (an aimed one),
		# whose union walks Targeting.valid_targets and needs the attacker
		# from it; the NodeTargeting path never reads it.
		var asker := MagicAttackPlan.new()
		asker.attacker = entity
		asker.spell = spell
		var union := SpellTargetUnion.build(spell, entity, graph, asker)
		# `sources` and not `per_source`: the latter is keyed in gather_multi's
		# own order, while `sources` is a filtered subsequence of
		# get_mirrored_nodes — the order the earlier loop walked. It is also
		# already min_degree-filtered, so the ineligible sources that used to be
		# probed and then thrown away by is_valid() never enter the loop at all.
		for source in union.sources:
			# .get() and not targets_from(): this reads the row, and does not
			# need the defensive copy that view makes.
			var reachable: Dictionary = union.per_source.get(source, {})
			if reachable.is_empty():
				continue
			# Sorting the INDICES rather than the nodes keeps this a plain
			# integer sort with no comparator closure per source.
			var picked: Array[int] = []
			for candidate: SkillNode in reachable:
				var at: int = visible_order.get(candidate, -1)
				if at >= 0:
					picked.append(at)
			if picked.is_empty():
				continue
			picked.sort()
			var raw_damage := SpellResolver.impact_damage(spell, source)
			var probe := MagicAttackPlan.new()
			probe.attacker = entity
			probe.spell = spell
			probe.source = source
			var aimed := probe.is_aimed()
			for at in picked:
				var target := visible_enemies[at]
				# An aimed spell is aimed straight at the reachable node; the
				# node stays the candidate's scored target, never the plan's.
				var angle := _aim_at(source, target) if aimed else NAN
				if aimed:
					probe.aim_angle = angle
				else:
					probe.target = target
				if probe.is_valid():
					pre.append([spell, source, target, raw_damage, angle,
							_source_pierce(source, pierce_by_source), union.source_capacity.get(source, 0)])
				probe.target = null
				probe.aim_angle = NAN

	# PASS 2 — cheap-rank the WHOLE turn's magic candidates (across every
	# spell/source) and promote only the top K to a real resolve.
	# `order.sort()` restores PASS 1's own enumeration order among the
	# survivors: the characterization tests pin THAT order (fog order
	# within a source, source order within union.sources, spell order within
	# the spellbook), never cheap-score order.
	# The rank key is [estimate, tie group's first index, fill cap, index],
	# read once per entry. The estimate is raw-damage-only, so a tie group (one
	# estimate, spell and target) is ranked where its first member enumerates,
	# and inside it the bigger cap goes first: exactly the order pick_best's
	# same-spell, same-target tie reads, so the gate never cuts its winner for
	# a cast it would not pick. Below FIGHTER every fill is the base cap, so
	# the cap term is 0. The index makes the order total (sort_custom is not
	# stable).
	var keys: Array = []
	var group_first: Dictionary = {}
	for i in pre.size():
		var e: Array = pre[i]
		var estimate := AiCombatScorer.cheap_estimate(e[2], e[3], e[5])
		var first: int = group_first.get_or_add([estimate, e[0], e[2]], i)
		keys.append([estimate, first, e[6] if ai_tier >= Tier.FIGHTER else 0, i])
	var order := AiBladeRollout.top_k_indices(
			keys,
			func(a: Array, b: Array) -> bool:
				if a[0] != b[0]:
					return a[0] > b[0]
				if a[1] != b[1]:
					return a[1] < b[1]
				if a[2] != b[2]:
					return a[2] > b[2]
				return a[3] < b[3],
			_CANDIDATE_GATE_K)
	last_magic_candidate_count = pre.size()
	last_magic_promoted_count = order.size()
	order.sort()
	# The infusion is per (spell, cap), so it is picked once per pair here and
	# never per target: below FIGHTER every source fills to the spell's base
	# cap, from FIGHTER up each to its own capacity (the overclock habit).
	var infusions: Dictionary[SpellDef, Dictionary] = {}
	for i in order:
		var entry: Array = pre[i]
		var spell: SpellDef = entry[0]
		var cap: int = entry[6] if ai_tier >= Tier.FIGHTER else spell.capacity_at(spell.min_degree)
		var by_cap: Dictionary = infusions.get_or_add(spell, {})
		if not by_cap.has(cap):
			by_cap[cap] = AiInfusionPicker.pick(entity, spell, cap)
		var infusion: Dictionary[StringName, int] = by_cap[cap]
		var source: SkillNode = entry[1]
		var target: SkillNode = entry[2]
		var probe := MagicAttackPlan.new()
		probe.attacker = entity
		probe.spell = spell
		probe.source = source
		if probe.is_aimed():
			probe.aim_angle = entry[4]
		else:
			probe.target = target
		_apply_infusion(probe, infusion)
		var outcome := probe.resolve()
		var c := AiCombatScorer.score(BattleSystem.AttackMode.MAGIC, outcome, target, entity, ai_tier,
				0, loot_system)
		c.source_node = source
		c.spell = spell
		c.aim_angle = entry[4]
		c.infusion = infusion
		c.infusion_cap = cap
		out.append(c)
	return out


## The angle (radians) aiming from [param source] through [param node]'s
## centre — world positions, as [method AimedTargeting.seeds] crosses them.
static func _aim_at(source: SkillNode, node: SkillNode) -> float:
	return (node.global_position - source.global_position).angle()


## Spend [param picked] (`{concept id: points}`) on [param plan]'s cast.
func _apply_infusion(plan: MagicAttackPlan, picked: Dictionary) -> void:
	for id in picked:
		plan.set_infusion(id, picked[id])


## Arm [param plan] with the MAGIC [param candidate] exactly as it was scored:
## source, spell and the infusion it was scored with
## ([member AiCombatScorer.ScoredCandidate.infusion]), then the aim on an aimed
## spell or the target otherwise. Assigned directly — the candidate came out of
## the union already.
func _arm_magic_plan(plan: MagicAttackPlan, candidate: AiCombatScorer.ScoredCandidate) -> void:
	plan.source = candidate.source_node
	plan.spell = candidate.spell
	if plan.is_aimed():
		plan.aim_angle = candidate.aim_angle
	else:
		plan.target = candidate.target
	_apply_infusion(plan, candidate.infusion)


## The element load [param plan] is launched with: what the attacker's pools
## afford on it as they stand ([method AiElementLoad.pick]). Read once per
## launch, after the candidate's own fields are on the plan; the caller drops
## it again if the plan stops validating under it.
func _element_load(plan: AttackPlan) -> ElementFields:
	return AiElementLoad.pick(entity, plan)


## From [member element_spend_tier] up, put [method _element_load] on
## [param plan] and return its decide-line suffix,
## ` reach=<element>:<points> stacks=<element>:<points>`, each part only when
## the plan took it (a volley never takes a reach); `""` below the tier or
## with nothing loaded. The launch
## pays the bill ([method BattleSystem._commit]), not the AI.
func _load_elements(plan: AttackPlan) -> String:
	if ai_tier < element_spend_tier:
		return ""
	var load := _element_load(plan)
	if load == null or load.bill().is_empty():
		return ""
	_put_elements(plan, load)
	var on_plan := _elements_on(plan)
	var suffix := ""
	if on_plan.shape_points > 0:
		suffix += " reach=%s:%d" % [on_plan.shape_element, on_plan.shape_points]
	if on_plan.ride_points > 0:
		suffix += " stacks=%s:%d" % [on_plan.ride_element, on_plan.ride_points]
	return suffix


## Write [param load] on [param plan] through the plan's own doors: a cast's
## shape and ride, a volley's stacks (a volley takes no reach), a swing's
## reach (a swing takes no stacks). An unset field clears its door, so empty
## fields take the whole load off again.
static func _put_elements(plan: AttackPlan, load: ElementFields) -> void:
	if plan is MagicAttackPlan:
		var cast := plan as MagicAttackPlan
		cast.set_shape(load.shape_element, load.shape_points)
		cast.set_ride(load.ride_element, load.ride_points)
	elif plan is RangedAttackPlan:
		var volley := plan as RangedAttackPlan
		if load.ride_points > 0:
			volley.set_stacks(load.ride_element, load.ride_points)
		else:
			volley.clear_stacks()
	elif plan is MeleeAttackPlan:
		var swing := plan as MeleeAttackPlan
		if load.shape_points > 0:
			swing.set_reach(load.shape_element, load.shape_points)
		else:
			swing.clear_reach()


## The element fields [param plan] carries, read and never assigned.
static func _elements_on(plan: AttackPlan) -> ElementFields:
	if plan is MagicAttackPlan:
		return (plan as MagicAttackPlan).infusion.fields
	if plan is RangedAttackPlan:
		return (plan as RangedAttackPlan).effective_elements()
	if plan is MeleeAttackPlan:
		return (plan as MeleeAttackPlan).elements
	return ElementFields.new()


## Builds its OWN plan with [method BattleSystem.new_plan] and copies the scored
## candidate's target/source/spell onto it, rather than committing the throwaway
## plan [method _gather_ranged_candidates] / [method _gather_magic_candidates]
## scored against — and never through a seat's [ArmedStack], which holds the
## seated human's plan-in-progress: the AI neither arms, cancels nor reads it.
## A load that went on ([method _load_elements]) is appended to
## [param candidate]'s trace, the decide line.
func _execute_candidate(candidate: AiCombatScorer.ScoredCandidate) -> bool:
	var bs := battle_system
	if bs == null or candidate == null:
		return false
	var attack := bs.new_plan(candidate.mode, entity)
	match candidate.mode:
		BattleSystem.AttackMode.RANGED:
			var plan := attack as RangedAttackPlan
			plan.target = candidate.target
			# The N that was scored is the N that fires.
			plan.ammo = candidate.ammo.duplicate(true)
		BattleSystem.AttackMode.MAGIC:
			_arm_magic_plan(attack as MagicAttackPlan, candidate)
		BattleSystem.AttackMode.MELEE:
			var plan := attack as MeleeAttackPlan
			plan.source = candidate.source_node
			plan.blade_nodes = candidate.blade_nodes
			# The rollout ranked and resolved THIS direction; `new_plan` carries
			# no human sticky toggle, and this is what makes the swing the
			# scored one.
			plan.swing_cw = candidate.swing_cw
			# Arm the SAME handle the rollout scored —
			# a phantom clamp only ever existed to be scored
			# (`MeleeAttackPlan.ai_phantom_clamp_nodes`), so launching without
			# turning it into a real temp-upgrade addon would execute a floppier
			# blade than the one that won. Attached on THIS plan, directly — no
			# command (owner, 2026-08-21: AI is host-only, so direct calls are
			# fine).
			var clamp := _CLAMP_ADDON
			for node in candidate.clamp_nodes:
				plan.toggle_temp_upgrade(node, clamp)
		_:
			return false
	# The load goes on the attack as it was chosen and never costs the AI that
	# attack: a loaded plan that does not validate is launched without it.
	var loaded := _load_elements(attack)
	var valid := attack.is_valid()
	if not valid and not loaded.is_empty():
		_put_elements(attack, ElementFields.new())
		loaded = ""
		valid = attack.is_valid()
	if not valid:
		# Never launched, so its temp-upgrade addons would otherwise outlive it.
		attack.reset()
		return false
	candidate.trace += loaded
	# A plain call, and deliberately so: `launch_attack` IS the
	# routing — it builds the [LaunchAttackCommand], submits it, and awaits that
	# command's own `command_applied`. Building a command here instead would be
	# a second implementation of one verb. Composing the plan above is likewise
	# local composition, exactly what PlayerInputController does without a
	# command.
	#
	# Why this is not a hole in the "no direct mutating system call" grep —
	# **owner call 2026-08-21:** *"hmm well AI will only be ran by the host, so
	# to me it matters little how they do it, via a command or directly.
	# clients won't ever run AI controllers anyway."*
	await bs.launch_attack(attack)
	return true


# --- the one door out into the world ---------------------------------------

## Submit [param command] and suspend until the applier has actually applied
## it, returning the applier's own verdict — the AI's replacement for reading a
## gated system call's return value.
##
## Waiting is not optional: the next decision is scored against the board this
## command changes. Two arrival shapes, both handled by the same code:
##
## [b]Idle applier[/b] — [method CommandApplier.submit] drains synchronously, so
## `watch` has already fired by the time it returns and the loop never suspends.
## Identical to the direct call this replaced, which is what makes the parity
## test (test/unit/test_ai_command_parity.gd) hold.
##
## [b]Mid-drain[/b] — an AI turn started from inside an [EndTurnCommand]'s
## application, so [member CommandApplier.is_applying] is already true and this
## command is QUEUED behind it. Awaiting yields back up to that drain, which
## applies the command and resumes us from inside its own
## [signal CommandApplier.command_applied] emit. The queue is FIFO, so the
## command we are waiting on always arrives.
func _submit_and_wait(command: Command) -> bool:
	var applier := command_applier
	if applier == null or command == null:
		return false
	# An Array as the latch, not two locals: a lambda captures locals BY VALUE.
	var verdict: Array[bool] = [false, false] # [applied, success]
	var watch := func(applied: Command, ok: bool) -> void:
		if applied == command:
			verdict[0] = true
			verdict[1] = ok
	applier.command_applied.connect(watch)
	applier.submit(command)
	while not verdict[0] and applier.is_applying:
		await applier.command_applied
	applier.command_applied.disconnect(watch)
	return verdict[1]


## Fire-and-forget submit, for the one command whose verdict the AI has no use
## for: its own end-of-turn. Warns rather than silently no-opping when nothing
## is wired — an AI that cannot mutate is a wiring bug, not a pacifist.
func _submit(command: Command) -> void:
	var applier := command_applier
	if applier == null:
		push_warning("AIController: no CommandApplier wired; dropping '%s'" \
				% command.type_tag())
		return
	applier.submit(command)


# --- helpers ---------------------------------------------------------------

## Bail if the turn has already ended or the entity died mid-turn. Keeps the
## action sequence from racing on side effects. Reads the entity's own
## [member Entity.is_taking_turn], so a controller handed a turn mid-way
## (seat handover) continues it without ever having heard [signal Entity.turn_began].
func _continue() -> bool:
	return is_instance_valid(entity) and entity.is_taking_turn


func _wait() -> void:
	if turn_delay > 0.0:
		await get_tree().create_timer(turn_delay).timeout


## The board, reached through the entity's own navigator (the same route
## [method _pick_frontier_node] already uses). Needed to turn a picked
## [SkillNode] into the [member SkillNode.stable_id] a [Command] carries —
## reading `node.stable_id` directly is the trap [method Graph.get_stable_id]
## documents.
func _graph_or_null() -> Graph:
	return entity.navigator.graph if entity != null and entity.navigator != null else null


## The cast-from node's pierce for the cheap rank, resolved once per source
## (memoised in [param cache] by instance id).
static func _source_pierce(source: SkillNode, cache: Dictionary) -> FoldTerms:
	if source == null:
		return null
	var key := source.get_instance_id()
	if not cache.has(key):
		var none: Array[StatModifier] = []
		cache[key] = Mitigation.pierce_terms(source.get_combat(), true, none)
	return cache[key]

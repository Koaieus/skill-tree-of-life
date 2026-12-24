class_name AttackRecord
extends RefCounted

## The wire form of an attack: a POST-APPLY record of what each landing
## actually did, captured on the host as it applies its own [AttackOutcome]
## (owner decision 2026-08-21: record the effective result, never make a
## client re-derive it). A peer replays the recorded deltas through the same
## [OutcomeApplier] loop; it re-runs no gate and computes no number. Encoding
## is parallel arrays of scalars. See docs/domain/multiplayer-sync-model.md.

## Wire keys. Short because ~100 landings pay for every character, and
## namespaced by prefix so the flat hit arrays and the timeline arrays cannot
## be confused for one another.
const KEY_SEED := "seed"
const KEY_AP := "ap"
## Which arithmetic turns [constant KEY_HIT_STRUCT] into seconds — one per
## outcome, because an outcome is one mode. See [enum ScheduleEntry.Cadence].
const KEY_CADENCE := "cad"
## `resource_path` of the [PresentationTempo] the host compiled against, or ""
## for the shared default (#543 D3a). The SHAPE is authored content both peers
## already have on disk, so shipping the path — not the numbers — is what lets
## a peer reproduce the spell's identity while still folding in its OWN rate.
const KEY_TEMPO := "tempo"
const KEY_HIT_KIND := "h_kind"
const KEY_HIT_AMOUNT := "h_amt"
const KEY_HIT_TARGET := "h_tgt"
const KEY_HIT_ORIGIN := "h_org"
const KEY_HIT_ATTACKER := "h_atk"
## The landing's STRUCTURAL key (#543 D4) — a hop ordinal for magic, normalized
## position in the volley's distance span for ranged, normalized swing position
## for melee. [b]Seconds never cross the wire.[/b] Each peer runs
## [method OutcomeSchedule.compile] over this plus [constant KEY_CADENCE] and
## its own [member GameSettings.combat_time_scale], so two machines may play
## combat at different speeds and still land the identical sequence — safe only
## because ordering keys off [member HitInstance.schedule_index] and never off
## a float (#543 D2).
##
## [b]The win is semantic, not wire bytes:[/b] melee's structural parameter is
## genuinely [BladeSim] output a peer replays rather than re-runs, so this is
## still one float per hit, exactly the size the old `h_at` was.
const KEY_HIT_STRUCT := "h_key"
const KEY_HIT_FLAGS := "h_flags"
const KEY_HIT_CRIT_TIER := "h_crit"
## Per-hit HP bar numbers (#518). Distinct from [constant KEY_HIT_AMOUNT],
## which is the FLOATER's post-mitigation number and is allowed to differ on an
## overkill — see [member HitInstance.hp_before].
const KEY_HIT_HP_BEFORE := "h_hp0"
const KEY_HIT_HP_AFTER := "h_hp1"
const KEY_HIT_HP_MAX := "h_hpm"
## The blade vertex pop this landing caused, as the spiked defender's node id —
## 0 for the overwhelming majority of hits (#536). One int per hit rather than a
## flattened side list, because a landing pops at most one vertex.
## See [member HitInstance.popped_vertex] for why a cue is on the wire at all.
const KEY_HIT_POP := "h_pop"
## [member HitInstance.sweep_factor] per hit, a cue like [constant KEY_HIT_POP]:
## float64 so the floater reads the authority's number. Omitted when no hit
## swept a Heat or Cold node, so a column of 1.0s never rides the wire.
const KEY_HIT_SWEEP := "h_swp"
## [member HitInstance.blast_mark] per hit, as a 1-based index into the blast
## table below — 0 for every hit no blast stamped. An index rather than inline
## fields so the hits of one blast rebuild sharing ONE mark: the applier
## announces once per mark. A cue, like [constant KEY_HIT_POP].
const KEY_HIT_BLAST := "h_blast"
## The blast table, one row per distinct [BlastMark]: centre node id, reach,
## power, attacker entity id, and its rider [Identity] ids flattened with a
## per-mark count.
const KEY_BLAST_CENTRE := "b_ctr"
const KEY_BLAST_REACH := "b_rch"
const KEY_BLAST_POWER := "b_pow"
const KEY_BLAST_ATTACKER := "b_atk"
const KEY_BLAST_RIDER_COUNT := "b_ridc"
const KEY_BLAST_RIDER := "b_rid"
## Per blast row, the [member BlastMark.go_off] [Identity] id ("" for none);
## omitted when no row names one (#1798).
const KEY_BLAST_GO_OFF := "b_goff"
## Per blast row, the [member BlastMark.generation]; omitted when every row is
## generation 0 (#1799).
const KEY_BLAST_GENERATION := "b_gen"
## [member StatusInstance.def]'s `resource_path`, "" for every non-STATUS hit
## (#878). Same pattern as [constant KEY_TEMPO]/`_tempo_path` — the def is
## authored content both peers already have on disk, so shipping the path
## (never a live reference) is what lets a peer's [method rebuild] reproduce
## which status landed. [member StatusInstance.power] itself needs no new
## array: [constant KEY_HIT_AMOUNT] already carries every hit's
## `effective_amount`, and [method StatusInstance.land_on] writes `power`
## there at land time, so a status rides that array for free.
const KEY_HIT_STATUS_DEF := "h_sdef"
## [member HitInstance.ammo_type_id] per hit; the [AmmoType] resolves by id via
## [AmmoTypeRoster] where needed, the record carries only the id.
const KEY_HIT_AMMO_TYPE := "h_ammo"
## [member StatusInstance.host_kind] per hit (#996) — `0` (NODE) for every
## non-STATUS hit. The landed host is a resolved fact like `power_resolved`:
## a peer lands on the shipped host, never re-derives it from node HP.
const KEY_HIT_STATUS_HOST := "h_shost"
## [member HitInstance.hit_key] per hit, every kind — `0` for a keyless one
## (a bare arrow). A peer's coordinator finds an arrow's riders by it, and
## [method OutcomeApplier.drain] partitions released riders into payloads by it
## (with target and blast mark). Named for its first use.
const KEY_HIT_STATUS_KEY := "h_skey"
## Forced deallocations, flattened across ALL hits (#518) — one entry per
## cascaded node, plus [constant KEY_DEALLOC_COUNT] giving how many belong to
## each hit, in hit order. Same parallel-scalars discipline as the hit arrays:
## a spell can produce ~100 landings and a wide cascade under each.
const KEY_DEALLOC_COUNT := "d_n"
const KEY_DEALLOC_NODE := "d_node"
const KEY_DEALLOC_LEVEL := "d_lvl"
const KEY_DEALLOC_WOUND := "d_wnd"
const KEY_DEALLOC_CHIP := "d_chip"
## Presentation half of a [DeallocEntry] — the modifier names a client may
## toast as lost. Sliced by [constant KEY_DEALLOC_COUNT] like the rest, but
## with its OWN flat run: an entry can grant several modifiers or none, so the
## per-entry count lives inline in [constant KEY_DEALLOC_LABEL_COUNT].
## A peer that ignores both still ends in the identical world.
const KEY_DEALLOC_LABEL_COUNT := "d_lblc"
const KEY_DEALLOC_LABEL := "d_lbl"
## Spill per dealloc entry ([member DeallocEntry.spill]): a count per entry,
## then per transfer its receiver's stable_id (0 = burned), its def's
## resource_path and its amount. `from` is the entry's own node.
const KEY_SPILL_COUNT := "s_n"
const KEY_SPILL_TO := "s_to"
const KEY_SPILL_DEF := "s_def"
const KEY_SPILL_AMOUNT := "s_amt"
## Per transfer, the row key ([member StackTransfer.key]) as `var_to_str` — a
## camp-keyed def spills onto its own row, not the shared one.
const KEY_SPILL_KEY := "s_key"
const KEY_EVENT_BEAT := "e_beat"
const KEY_EVENT_VERB := "e_verb"
const KEY_EVENT_ORIGIN := "e_org"
const KEY_EVENT_TARGET := "e_tgt"
const KEY_EVENT_PRED := "e_pred"
## Ragged predecessor set (#542) — the same [constant KEY_DEALLOC_COUNT] /
## [constant KEY_DEALLOC_NODE] shape, flattened across ALL events:
## [constant KEY_EVENT_PRED_COUNT] gives how many predecessors converged on
## each event, in event order; [constant KEY_EVENT_PRED_ALL] is the flat run
## those counts slice back apart. [constant KEY_EVENT_PRED] above stays the
## single canonical predecessor — the VFX-origin reader that already existed
## keeps working unchanged.
const KEY_EVENT_PRED_COUNT := "e_predc"
const KEY_EVENT_PRED_ALL := "e_preda"
## Per-event render context the resolver computes and used to discard
## (#543 D6): the 0-based nth-strike-on-this-node index Reverberator reads, and
## a flag for the landings the walk ENDED at (Trail Blazer's junction slam).
## Structure, not seconds — a peer's visual must read the same values the
## host's did or the two pictures tell different stories.
const KEY_EVENT_VISIT := "e_visit"
const KEY_EVENT_TERMINAL := "e_term"
const KEY_EVENT_HITS := "e_hits"
## A melee fuse's gate flips (#1209): one count per [constant HitInstance.Kind.GATE_FLIP]
## hit, in hit order, slicing the flat pair arrays. Omitted when empty, so a
## fuse-less record is dict-identical to one captured before fuses existed.
const KEY_GATE_COUNT := "g_n"
const KEY_GATE_FROM := "g_from"
const KEY_GATE_TO := "g_to"
## A cleanse's clears ([CureInstance]): one count per [constant HitInstance.Kind.CURE]
## hit, in hit order, slicing the flat def-path / stacks-cleared arrays. The heal
## rides [constant KEY_HIT_AMOUNT]. Omitted when empty, like the gate columns.
const KEY_CURE_COUNT := "c_n"
const KEY_CURE_DEF := "c_def"
const KEY_CURE_CLEARED := "c_clr"
## Parallel to [constant KEY_CURE_DEF]: 1 where the clear comes off the core
## ([member CureInstance.on_core]). Full length or absent — absent iff no entry
## is a core clear, so a core-less record is dict-identical to an older one.
const KEY_CURE_CORE := "c_core"
## [member AttackOutcome.aim]: the cast-from node's stable id, and
## `[angle, length]` as float64 — empty on a node cast, which is how the far
## side tells "no aim" from an aim at angle 0. Both omitted at default.
## The sandpile settle each hit's beat ran ([member HitInstance.settle]): one
## count per hit slicing flat per-op columns — `from` / `to` stable ids (0 =
## null, a burned stack), def path, amount (stacks, or a burst's topples),
## row key, threshold (0 = a transfer, else a burst) and batch (one
## [SpreadApplier] call per run of equal batches). All omitted when no hit
## settled anything, so a topple-less record is dict-identical to an older one.
const KEY_SETTLE_COUNT := "t_n"
const KEY_SETTLE_FROM := "t_from"
const KEY_SETTLE_TO := "t_to"
const KEY_SETTLE_DEF := "t_def"
const KEY_SETTLE_AMOUNT := "t_amt"
const KEY_SETTLE_KEY := "t_key"
const KEY_SETTLE_THRESHOLD := "t_thr"
const KEY_SETTLE_BATCH := "t_bat"
const KEY_SETTLE_CORE := "t_core"
## Stage one's recorded terrain ([member HitInstance.terrain_ops], #1798): one
## count per hit slicing flat per-op columns, the node's stable id and its net
## t and Charge deltas. All omitted when no hit carries any, so a gather-less
## record is dict-identical to an older one.
const KEY_TERRAIN_COUNT := "tr_n"
const KEY_TERRAIN_NODE := "tr_node"
const KEY_TERRAIN_DT := "tr_dt"
const KEY_TERRAIN_DC := "tr_dc"
## The record's applied terrain amounts ([member HitInstance.terrain_sums]): one
## count per hit (0 or [constant TerrainBook.SIZE]) slicing one
## flat column. Telemetry only; omitted when no hit carries any.
const KEY_TERRAIN_SUM_COUNT := "tr_sn"
const KEY_TERRAIN_SUM := "tr_s"
## Stage one's recorded status-row changes ([member HitInstance.row_ops],
## #1799): one count per hit slicing flat per-op columns, the node's stable id,
## the def as its resource_path (as [member status_defs]) and the signed power
## change. All omitted when no hit carries any, so a record without one is
## dict-identical to an older one. The holder is not recorded: the gather only
## ever changes a node's row, so a rebuilt op's holder is
## [code]StatusInstance.HostKind.NODE[/code].
const KEY_ROW_COUNT := "rw_n"
const KEY_ROW_NODE := "rw_node"
const KEY_ROW_DEF := "rw_def"
const KEY_ROW_DELTA := "rw_d"
## Each row change's converted stacks (a Catalyst take's element id → stacks
## made, the op's fifth slot): one count per op, slicing flat element ids and
## stacks. Omitted when no op converted anything.
const KEY_ROW_CONV_COUNT := "rw_cn"
const KEY_ROW_CONV_ELEMENT := "rw_ce"
const KEY_ROW_CONV_STACKS := "rw_cs"
## A landing payload's reaction ([member StatusInstance.payload_deltas], on
## its first rider): one count per hit slicing flat per-delta columns, the def
## as its resource_path, the signed delta and the row key (`var_to_str`, as
## [constant KEY_SPILL_KEY]). The landing host is the payload riders' own
## (`KEY_HIT_STATUS_HOST`). All omitted when no hit carries any, so a record
## without one is dict-identical to an older one.
const KEY_PAYLOAD_COUNT := "pd_n"
const KEY_PAYLOAD_DEF := "pd_def"
const KEY_PAYLOAD_DELTA := "pd_d"
const KEY_PAYLOAD_KEY := "pd_key"
## Stage one's Ice cues ([member HitInstance.ice_cues]): one count per hit
## slicing flat per-cue columns, the node's stable id and its excess
## ([constant HitInstance.ICE_HELD] for a hold). A presentation cue like
## [constant KEY_HIT_POP]. All omitted when no hit carries any, so a cue-less
## record is dict-identical to an older one.
const KEY_ICE_COUNT := "ic_n"
const KEY_ICE_NODE := "ic_node"
const KEY_ICE_EXCESS := "ic_x"
## [member settle_core] bits: the op's `from` / `to` is the core pile of the
## entity standing on the recorded node, not the node itself.
const SETTLE_FROM_CORE := 1
const SETTLE_TO_CORE := 2
const KEY_AIM_ORIGIN := "a_org"
const KEY_AIM_GEOM := "a_geom"

## [constant KEY_HIT_FLAGS] bits.
const FLAG_GATED := 1
const FLAG_CRIT := 2
## An element rider stage one landed ([member HitInstance.staged], #1798): the
## replay skips it, its terrain riding the beat's recorded terrain ops.
const FLAG_STAGED := 4
## A shatter's burst ([method HitGather.burst], #1798): the replay lands it on
## the holder's pool through [method DotTick.mint], as the live landing did,
## never as damage on the node.
const FLAG_BURST := 8
## A go-off's copy or a break's extra landing ([member HitInstance.is_copy]):
## a peer's coordinator draws no arrow for it.
const FLAG_COPY := 16



## The wire form as COLUMNS: one typed packed array per hit / dealloc /
## event field, declared once in [method wire_fields] and walked by
## [WireFields] in both directions, so a key can no longer be written on one
## side and read differently on the other. [method capture] fills an instance
## and hands it to [method WireFields.to_dict]; [method rebuild] decodes one
## and unpacks it. The columns ARE the encoding the class note argues for —
## a record instance is a transient the two static entry points share, never
## something a caller holds.
var resolve_seed: int = 0
var ap_cost: int = 0
var cadence: int = 0
var tempo: String = ""
var kinds := PackedByteArray()
var amounts := PackedFloat64Array()
var targets := PackedInt32Array()
var origins := PackedInt32Array()
var attackers := PackedInt32Array()
## [member HitInstance.ammo_type_id] per hit — `""` for a non-arrow.
var ammo_types := PackedStringArray()
var structural := PackedFloat64Array()
var flags := PackedByteArray()
var crit_tiers := PackedInt32Array()
var hp_before := PackedFloat64Array()
var hp_after := PackedFloat64Array()
var hp_max := PackedFloat64Array()
var pops := PackedInt32Array()
var sweeps := PackedFloat64Array()
var blasts := PackedInt32Array()
var blast_centres := PackedInt32Array()
var blast_reach := PackedFloat64Array()
var blast_power := PackedInt32Array()
var blast_attackers := PackedInt32Array()
var blast_rider_counts := PackedInt32Array()
var blast_riders := PackedStringArray()
var blast_go_offs := PackedStringArray()
var blast_generations := PackedInt32Array()
var status_defs := PackedStringArray()
var status_hosts := PackedInt32Array()
var status_keys := PackedInt32Array()
## Flattened across all hits; `dealloc_counts` slices the run back apart.
var dealloc_counts := PackedInt32Array()
var dealloc_nodes := PackedInt32Array()
var dealloc_levels := PackedInt32Array()
var dealloc_wounds := PackedInt32Array()
var dealloc_chips := PackedFloat64Array()
var dealloc_label_counts := PackedInt32Array()
var dealloc_labels := PackedStringArray()
## Flattened across all dealloc entries; `spill_counts` slices it back apart.
var spill_counts := PackedInt32Array()
var spill_to := PackedInt32Array()
## The def as its resource_path — the same convention as [member status_defs]:
## `StatusDef.id` has no registry a rebuild could resolve it through.
var spill_defs := PackedStringArray()
var spill_amounts := PackedFloat64Array()
var spill_keys := PackedStringArray()
var beats := PackedInt32Array()
var verbs := PackedByteArray()
var event_origins := PackedInt32Array()
var event_targets := PackedInt32Array()
var preds := PackedInt32Array()
## Flattened across all events; `pred_counts` slices the run back apart —
## same discipline as the dealloc columns (#542).
var pred_counts := PackedInt32Array()
var pred_all := PackedInt32Array()
var visits := PackedInt32Array()
var terminals := PackedByteArray()
## Per event, the INDICES into [member kinds] & co. of the hits it carries.
var event_hits: Array[PackedInt32Array] = []
var gate_counts := PackedInt32Array()
var gate_from := PackedInt32Array()
var gate_to := PackedInt32Array()
var cure_counts := PackedInt32Array()
var cure_defs := PackedStringArray()
var cure_cleared := PackedFloat64Array()
var cure_core := PackedInt32Array()
var settle_counts := PackedInt32Array()
var settle_from := PackedInt32Array()
var settle_to := PackedInt32Array()
var settle_defs := PackedStringArray()
var settle_amounts := PackedFloat64Array()
var settle_keys := PackedStringArray()
var settle_thresholds := PackedInt32Array()
var settle_batches := PackedInt32Array()
var settle_core := PackedInt32Array()
var terrain_counts := PackedInt32Array()
var terrain_nodes := PackedInt32Array()
var terrain_dt := PackedInt32Array()
var terrain_dc := PackedInt32Array()
var terrain_sum_counts := PackedInt32Array()
var terrain_sums := PackedInt32Array()
var row_counts := PackedInt32Array()
var row_nodes := PackedInt32Array()
var row_defs := PackedStringArray()
var row_deltas := PackedFloat64Array()
var row_conv_counts := PackedInt32Array()
var row_conv_elements := PackedStringArray()
var row_conv_stacks := PackedInt32Array()
var payload_counts := PackedInt32Array()
var payload_defs := PackedStringArray()
var payload_deltas := PackedFloat64Array()
var payload_keys := PackedStringArray()
var ice_counts := PackedInt32Array()
var ice_nodes := PackedInt32Array()
var ice_excess := PackedInt32Array()
var aim_origin: int = 0
var aim_geom := PackedFloat64Array()


static func wire_fields() -> Array[WireFields.Field]:
	return [
		WireFields.Field.new(&"resolve_seed", TYPE_INT).as_key(KEY_SEED),
		WireFields.Field.new(&"ap_cost", TYPE_INT).as_key(KEY_AP),
		WireFields.Field.new(&"cadence", TYPE_INT).as_key(KEY_CADENCE),
		WireFields.Field.new(&"tempo", TYPE_STRING).as_key(KEY_TEMPO),
		WireFields.Field.new(&"aim_origin", TYPE_INT).as_key(KEY_AIM_ORIGIN).omitted_at_default(),
		WireFields.Field.new(&"aim_geom", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_AIM_GEOM).omitted_at_default(),
		WireFields.Field.new(&"kinds", TYPE_PACKED_BYTE_ARRAY).as_key(KEY_HIT_KIND),
		WireFields.Field.new(&"amounts", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_HIT_AMOUNT),
		WireFields.Field.new(&"targets", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_TARGET),
		WireFields.Field.new(&"origins", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_ORIGIN),
		WireFields.Field.new(&"attackers", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_ATTACKER),
		WireFields.Field.new(&"structural", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_HIT_STRUCT),
		WireFields.Field.new(&"flags", TYPE_PACKED_BYTE_ARRAY).as_key(KEY_HIT_FLAGS),
		WireFields.Field.new(&"crit_tiers", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_CRIT_TIER),
		WireFields.Field.new(&"hp_before", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_HIT_HP_BEFORE),
		WireFields.Field.new(&"hp_after", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_HIT_HP_AFTER),
		WireFields.Field.new(&"hp_max", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_HIT_HP_MAX),
		WireFields.Field.new(&"pops", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_POP),
		WireFields.Field.new(&"sweeps", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_HIT_SWEEP).omitted_at_default(),
		WireFields.Field.new(&"status_defs", TYPE_PACKED_STRING_ARRAY).as_key(KEY_HIT_STATUS_DEF),
		WireFields.Field.new(&"ammo_types", TYPE_PACKED_STRING_ARRAY).as_key(KEY_HIT_AMMO_TYPE),
		WireFields.Field.new(&"status_hosts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_STATUS_HOST),
		WireFields.Field.new(&"status_keys", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_STATUS_KEY),
		WireFields.Field.new(&"dealloc_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_DEALLOC_COUNT),
		WireFields.Field.new(&"dealloc_nodes", TYPE_PACKED_INT32_ARRAY).as_key(KEY_DEALLOC_NODE),
		WireFields.Field.new(&"dealloc_levels", TYPE_PACKED_INT32_ARRAY).as_key(KEY_DEALLOC_LEVEL),
		WireFields.Field.new(&"dealloc_wounds", TYPE_PACKED_INT32_ARRAY).as_key(KEY_DEALLOC_WOUND),
		WireFields.Field.new(&"dealloc_chips", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_DEALLOC_CHIP),
		WireFields.Field.new(&"dealloc_label_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_DEALLOC_LABEL_COUNT),
		WireFields.Field.new(&"dealloc_labels", TYPE_PACKED_STRING_ARRAY).as_key(KEY_DEALLOC_LABEL),
		WireFields.Field.new(&"spill_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SPILL_COUNT),
		WireFields.Field.new(&"spill_to", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SPILL_TO),
		WireFields.Field.new(&"spill_defs", TYPE_PACKED_STRING_ARRAY).as_key(KEY_SPILL_DEF),
		WireFields.Field.new(&"spill_amounts", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_SPILL_AMOUNT),
		WireFields.Field.new(&"spill_keys", TYPE_PACKED_STRING_ARRAY).as_key(KEY_SPILL_KEY),
		WireFields.Field.new(&"beats", TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_BEAT),
		WireFields.Field.new(&"verbs", TYPE_PACKED_BYTE_ARRAY).as_key(KEY_EVENT_VERB),
		WireFields.Field.new(&"event_origins", TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_ORIGIN),
		WireFields.Field.new(&"event_targets", TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_TARGET),
		WireFields.Field.new(&"preds", TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_PRED),
		WireFields.Field.new(&"pred_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_PRED_COUNT),
		WireFields.Field.new(&"pred_all", TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_PRED_ALL),
		WireFields.Field.new(&"visits", TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_VISIT),
		WireFields.Field.new(&"terminals", TYPE_PACKED_BYTE_ARRAY).as_key(KEY_EVENT_TERMINAL),
		WireFields.Field.new(&"event_hits", TYPE_ARRAY).of(TYPE_PACKED_INT32_ARRAY).as_key(KEY_EVENT_HITS),
		WireFields.Field.new(&"gate_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_GATE_COUNT).omitted_at_default(),
		WireFields.Field.new(&"gate_from", TYPE_PACKED_INT32_ARRAY).as_key(KEY_GATE_FROM).omitted_at_default(),
		WireFields.Field.new(&"gate_to", TYPE_PACKED_INT32_ARRAY).as_key(KEY_GATE_TO).omitted_at_default(),
		WireFields.Field.new(&"cure_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_CURE_COUNT).omitted_at_default(),
		WireFields.Field.new(&"cure_defs", TYPE_PACKED_STRING_ARRAY).as_key(KEY_CURE_DEF).omitted_at_default(),
		WireFields.Field.new(&"cure_cleared", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_CURE_CLEARED).omitted_at_default(),
		WireFields.Field.new(&"cure_core", TYPE_PACKED_INT32_ARRAY).as_key(KEY_CURE_CORE).omitted_at_default(),
		WireFields.Field.new(&"settle_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SETTLE_COUNT).omitted_at_default(),
		WireFields.Field.new(&"settle_from", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SETTLE_FROM).omitted_at_default(),
		WireFields.Field.new(&"settle_to", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SETTLE_TO).omitted_at_default(),
		WireFields.Field.new(&"settle_defs", TYPE_PACKED_STRING_ARRAY).as_key(KEY_SETTLE_DEF).omitted_at_default(),
		WireFields.Field.new(&"settle_amounts", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_SETTLE_AMOUNT).omitted_at_default(),
		WireFields.Field.new(&"settle_keys", TYPE_PACKED_STRING_ARRAY).as_key(KEY_SETTLE_KEY).omitted_at_default(),
		WireFields.Field.new(&"settle_thresholds", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SETTLE_THRESHOLD).omitted_at_default(),
		WireFields.Field.new(&"settle_batches", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SETTLE_BATCH).omitted_at_default(),
		WireFields.Field.new(&"settle_core", TYPE_PACKED_INT32_ARRAY).as_key(KEY_SETTLE_CORE).omitted_at_default(),
		WireFields.Field.new(&"terrain_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_TERRAIN_COUNT).omitted_at_default(),
		WireFields.Field.new(&"terrain_nodes", TYPE_PACKED_INT32_ARRAY).as_key(KEY_TERRAIN_NODE).omitted_at_default(),
		WireFields.Field.new(&"terrain_dt", TYPE_PACKED_INT32_ARRAY).as_key(KEY_TERRAIN_DT).omitted_at_default(),
		WireFields.Field.new(&"terrain_dc", TYPE_PACKED_INT32_ARRAY).as_key(KEY_TERRAIN_DC).omitted_at_default(),
		WireFields.Field.new(&"terrain_sum_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_TERRAIN_SUM_COUNT).omitted_at_default(),
		WireFields.Field.new(&"terrain_sums", TYPE_PACKED_INT32_ARRAY).as_key(KEY_TERRAIN_SUM).omitted_at_default(),
		WireFields.Field.new(&"row_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_ROW_COUNT).omitted_at_default(),
		WireFields.Field.new(&"row_nodes", TYPE_PACKED_INT32_ARRAY).as_key(KEY_ROW_NODE).omitted_at_default(),
		WireFields.Field.new(&"row_defs", TYPE_PACKED_STRING_ARRAY).as_key(KEY_ROW_DEF).omitted_at_default(),
		WireFields.Field.new(&"row_deltas", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_ROW_DELTA).omitted_at_default(),
		WireFields.Field.new(&"row_conv_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_ROW_CONV_COUNT).omitted_at_default(),
		WireFields.Field.new(&"row_conv_elements", TYPE_PACKED_STRING_ARRAY).as_key(KEY_ROW_CONV_ELEMENT).omitted_at_default(),
		WireFields.Field.new(&"row_conv_stacks", TYPE_PACKED_INT32_ARRAY).as_key(KEY_ROW_CONV_STACKS).omitted_at_default(),
		WireFields.Field.new(&"payload_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_PAYLOAD_COUNT).omitted_at_default(),
		WireFields.Field.new(&"payload_defs", TYPE_PACKED_STRING_ARRAY).as_key(KEY_PAYLOAD_DEF).omitted_at_default(),
		WireFields.Field.new(&"payload_deltas", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_PAYLOAD_DELTA).omitted_at_default(),
		WireFields.Field.new(&"payload_keys", TYPE_PACKED_STRING_ARRAY).as_key(KEY_PAYLOAD_KEY).omitted_at_default(),
		WireFields.Field.new(&"ice_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_ICE_COUNT).omitted_at_default(),
		WireFields.Field.new(&"ice_nodes", TYPE_PACKED_INT32_ARRAY).as_key(KEY_ICE_NODE).omitted_at_default(),
		WireFields.Field.new(&"ice_excess", TYPE_PACKED_INT32_ARRAY).as_key(KEY_ICE_EXCESS).omitted_at_default(),
		WireFields.Field.new(&"blasts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_HIT_BLAST).omitted_at_default(),
		WireFields.Field.new(&"blast_centres", TYPE_PACKED_INT32_ARRAY).as_key(KEY_BLAST_CENTRE).omitted_at_default(),
		WireFields.Field.new(&"blast_reach", TYPE_PACKED_FLOAT64_ARRAY).as_key(KEY_BLAST_REACH).omitted_at_default(),
		WireFields.Field.new(&"blast_power", TYPE_PACKED_INT32_ARRAY).as_key(KEY_BLAST_POWER).omitted_at_default(),
		WireFields.Field.new(&"blast_attackers", TYPE_PACKED_INT32_ARRAY).as_key(KEY_BLAST_ATTACKER).omitted_at_default(),
		WireFields.Field.new(&"blast_rider_counts", TYPE_PACKED_INT32_ARRAY).as_key(KEY_BLAST_RIDER_COUNT).omitted_at_default(),
		WireFields.Field.new(&"blast_riders", TYPE_PACKED_STRING_ARRAY).as_key(KEY_BLAST_RIDER).omitted_at_default(),
		WireFields.Field.new(&"blast_go_offs", TYPE_PACKED_STRING_ARRAY).as_key(KEY_BLAST_GO_OFF).omitted_at_default(),
		WireFields.Field.new(&"blast_generations", TYPE_PACKED_INT32_ARRAY).as_key(KEY_BLAST_GENERATION).omitted_at_default(),
	]


## Snapshot [param outcome] AFTER the host has applied it — every field this
## reads ([member HitInstance.effective_amount], the post-reclassification
## [member HitInstance.kind], #503's [member HitInstance.gated]) is filled in
## at land time, so calling this before [OutcomeApplier] has run records a
## volley of zeroes rather than an error.
##
## Amounts encode as float64, not float32: the peer's HP must land on exactly
## the host's number, and the acceptance test compares node HP directly.
static func capture(outcome: AttackOutcome, graph: Graph) -> Dictionary:
	var r := AttackRecord.new()
	r.resolve_seed = outcome.resolve_seed
	r.ap_cost = outcome.ap_cost
	r.cadence = int(outcome.cadence)
	r.tempo = _tempo_path(outcome)
	if outcome.aim != null:
		r.aim_origin = _id_of(outcome.aim.origin, graph)
		r.aim_geom = PackedFloat64Array([outcome.aim.angle, outcome.aim.length])
	# Index of each hit in the flat list, so the timeline can reference it.
	# Identity-keyed, because two landings on one node in one beat are
	# genuinely distinct hits with equal field values.
	var index_of: Dictionary = {}
	# BlastMark -> its 1-based row in the blast table.
	var blast_index: Dictionary = {}
	var any_settle := false
	for hit in outcome.hits:
		if not hit.settle.is_empty():
			any_settle = true
			break
	var any_swept := false
	for hit in outcome.hits:
		if hit.sweep_factor != 1.0:
			any_swept = true
			break
	var any_terrain := false
	for hit in outcome.hits:
		if not hit.terrain_ops.is_empty():
			any_terrain = true
			break
	var any_sums := false
	for hit in outcome.hits:
		if not hit.terrain_sums.is_empty():
			any_sums = true
			break
	var any_rows := false
	var any_converted := false
	for hit in outcome.hits:
		if not hit.row_ops.is_empty():
			any_rows = true
		for op: Array in hit.row_ops:
			if op.size() > 4 and not (op[4] as Dictionary).is_empty():
				any_converted = true
	var any_payload := false
	for hit in outcome.hits:
		if hit is StatusInstance and not (hit as StatusInstance).payload_deltas.is_empty():
			any_payload = true
			break
	var any_ice := false
	for hit in outcome.hits:
		if not hit.ice_cues.is_empty():
			any_ice = true
			break
	for i in outcome.hits.size():
		var hit := outcome.hits[i]
		index_of[hit] = i
		r.kinds.append(int(hit.kind))
		r.amounts.append(hit.effective_amount)
		r.targets.append(_id_of(hit.target, graph))
		r.origins.append(_id_of(hit.origin, graph))
		r.attackers.append(hit.attacker.entity_id if hit.attacker != null else 0)
		r.ammo_types.append(String(hit.ammo_type_id))
		r.structural.append(hit.structural_key)
		var f := 0
		if hit.gated:
			f |= FLAG_GATED
		if hit.is_crit:
			f |= FLAG_CRIT
		if hit.staged:
			f |= FLAG_STAGED
		if HitGather.is_burst(hit):
			f |= FLAG_BURST
		if hit.is_copy:
			f |= FLAG_COPY
		r.flags.append(f)
		r.crit_tiers.append(hit.crit_tier)
		r.hp_before.append(hit.hp_before)
		r.hp_after.append(hit.hp_after)
		r.hp_max.append(hit.hp_max)
		r.pops.append(_id_of(hit.popped_vertex, graph))
		if any_swept:
			r.sweeps.append(hit.sweep_factor)
		r.blasts.append(_capture_blast(r, hit.blast_mark, blast_index, graph))
		var status_hit := hit as StatusInstance
		r.status_defs.append(status_hit.def.resource_path if status_hit != null and status_hit.def != null else "")
		r.status_hosts.append(int(status_hit.host_kind) if status_hit != null else 0)
		r.status_keys.append(hit.hit_key)
		r.dealloc_counts.append(hit.deallocations.size())
		for e in hit.deallocations:
			# The id, never the reference (`.claude/rules/multiplayer-sync.md`).
			# `_id_of` forces the topology rebuild that mints a lazy stable_id,
			# so a node that was never asked a topology question still encodes
			# as itself rather than as 0.
			r.dealloc_nodes.append(_id_of(e.node, graph))
			r.dealloc_levels.append(e.allocation_level)
			r.dealloc_wounds.append(e.wound)
			r.dealloc_chips.append(e.chip)
			r.dealloc_label_counts.append(e.revoked_labels.size())
			r.dealloc_labels.append_array(e.revoked_labels)
			r.spill_counts.append(e.spill.size())
			for k in e.spill.size():
				var t := e.spill[k]
				var def := e.spill_defs[k] if k < e.spill_defs.size() else null
				r.spill_to.append(_id_of(t.to.real() if t != null and t.to != null else null, graph))
				r.spill_defs.append(def.resource_path if def != null else "")
				r.spill_amounts.append(t.amount if t != null else 0.0)
				r.spill_keys.append(var_to_str(t.key if t != null else true))
		if any_settle:
			_capture_settle(r, hit, graph)
		if any_terrain:
			r.terrain_counts.append(hit.terrain_ops.size())
			for op: Array in hit.terrain_ops:
				r.terrain_nodes.append(_id_of(op[0], graph))
				r.terrain_dt.append(int(op[1]))
				r.terrain_dc.append(int(op[2]))
		if any_sums:
			r.terrain_sum_counts.append(hit.terrain_sums.size())
			r.terrain_sums.append_array(hit.terrain_sums)
		if any_rows:
			r.row_counts.append(hit.row_ops.size())
			for op: Array in hit.row_ops:
				var def: StatusDef = op[2]
				r.row_nodes.append(_id_of(op[0], graph))
				r.row_defs.append(def.resource_path if def != null else "")
				r.row_deltas.append(float(op[3]))
				if any_converted:
					var conv: Dictionary = op[4] if op.size() > 4 else {}
					r.row_conv_counts.append(conv.size())
					for id: Variant in conv:
						r.row_conv_elements.append(String(id))
						r.row_conv_stacks.append(int(conv[id]))
		if any_payload:
			var deltas: Array = []
			if hit is StatusInstance:
				deltas = (hit as StatusInstance).payload_deltas
			r.payload_counts.append(deltas.size())
			for entry: Array in deltas:
				var pdef: StatusDef = entry[0]
				r.payload_defs.append(pdef.resource_path if pdef != null else "")
				r.payload_deltas.append(float(entry[1]))
				r.payload_keys.append(var_to_str(entry[2] if entry.size() > 2 else true))
		if any_ice:
			r.ice_counts.append(hit.ice_cues.size())
			for cue: Array in hit.ice_cues:
				r.ice_nodes.append(_id_of(cue[0], graph))
				r.ice_excess.append(int(cue[1]))
		var flip := hit as GateFlipInstance
		if flip != null:
			r.gate_counts.append(flip.gates.size())
			for g in flip.gates:
				r.gate_from.append(_id_of(g.from if g != null else null, graph))
				r.gate_to.append(_id_of(g.to if g != null else null, graph))
		var cure := hit as CureInstance
		if cure != null:
			r.cure_counts.append(cure.defs.size())
			for k in cure.defs.size():
				var cdef := cure.defs[k]
				r.cure_defs.append(cdef.resource_path if cdef != null else "")
				r.cure_cleared.append(cure.cleared[k] if k < cure.cleared.size() else 0.0)
				r.cure_core.append(cure.on_core[k] if k < cure.on_core.size() else 0)
	if not r.cure_core.has(1):
		r.cure_core = PackedInt32Array()
	for event in outcome.timeline:
		r.beats.append(event.beat)
		r.visits.append(event.visit_index)
		r.terminals.append(1 if event.is_terminal else 0)
		r.verbs.append(int(event.verb))
		r.event_origins.append(_id_of(event.origin, graph))
		r.event_targets.append(_id_of(event.target, graph))
		r.preds.append(_id_of(event.predecessor, graph))
		r.pred_counts.append(event.predecessors.size())
		for pred in event.predecessors:
			r.pred_all.append(_id_of(pred, graph))
		var refs := PackedInt32Array()
		for hit in event.hits:
			# A hit the event references but the flat list does not hold would
			# rebuild as a dangling index; drop it loudly rather than encode a
			# -1 the far side has to interpret.
			if index_of.has(hit):
				refs.append(index_of[hit])
			else:
				push_warning("AttackRecord: timeline hit is not in outcome.hits; dropped")
		r.event_hits.append(refs)
	return WireFields.to_dict(r)


## Rebuild a replayable [AttackOutcome] from [param d].
##
## The hits that come back are PLAIN [DamageInstance] / [HealInstance] — never
## the mode-specific subclasses. That is the whole point: [BladeDamageInstance]
## and [RangedHitInstance] exist to re-check a gate and re-read live offense at
## land time, and doing either on a peer is the re-simulation the sync model
## forbids. A recorded damage lands as [constant DamageInstance.Type.TRUE] so
## [Mitigation] passes the number through untouched (it was already mitigated
## on the host), and `crit_multiplier` comes back as 1.0 so [method
## CritRoll.apply] is a no-op on a number that already includes the crit.
## [member HitInstance.is_crit] and `crit_tier` still ride along, because the
## VFX layer reads them for emphasis.
## [param rate] is THIS MACHINE'S presentation rate for the actor whose attack
## this is — the multiplier [method OutcomeSchedule.compile] folds into every
## arrival time. Negative (the default) means "read the ambient
## [member GameSettings.combat_time_scale]", which is what every caller outside
## [method BattleSystem.apply_launch_command] wants. It is a parameter rather
## than an ambient read because the rate is a per-actor, per-machine decision
## (#819) and a record is pure data with no opinion about seats — see
## [method OutcomeSchedule.actor_rate], the one place that composes it.
static func rebuild(d: Dictionary, graph: Graph, rate: float = -1.0) -> AttackOutcome:
	var outcome := AttackOutcome.new()
	if d.is_empty():
		return outcome
	var r := WireFields.from_dict(AttackRecord, d) as AttackRecord
	outcome.resolve_seed = r.resolve_seed
	outcome.ap_cost = r.ap_cost
	outcome.cadence = r.cadence as ScheduleEntry.Cadence
	if r.aim_geom.size() == 2:
		var aim := AttackOutcome.Aim.new()
		aim.origin = _node_of(r.aim_origin, graph)
		aim.angle = r.aim_geom[0]
		aim.length = r.aim_geom[1]
		outcome.aim = aim
	# Second running offset: labels are a flat run over ENTRIES, not over hits,
	# so it advances independently of `dealloc_at`.
	var label_at := 0
	# Running offset into the flattened dealloc arrays, advanced by each hit's
	# own count. The counts array is what slices one flat run back into per-hit
	# groups; without it the entries would all belong to hit 0.
	var dealloc_at := 0
	# Running offset over the flattened spill transfers, advanced per entry.
	var spill_at := 0
	# Running offset over the flattened settle ops, advanced per hit.
	var settle_at := 0
	# Running offset over the flattened terrain ops, advanced per hit.
	var terrain_at := 0
	var sums_at := 0
	# Running offset over the flattened row changes, advanced per hit.
	var row_at := 0
	# Running offset over the flattened converted stacks, advanced per row op.
	var conv_at := 0
	# Running offset over the flattened payload deltas, advanced per hit.
	var payload_at := 0
	# Running offset over the flattened Ice cues, advanced per hit.
	var ice_at := 0
	# Running offsets for the gate-flip arrays: `flip_at` over flip hits,
	# `gate_at` over their flattened pairs.
	var flip_at := 0
	var gate_at := 0
	# Running offsets for the cure arrays: `cure_at` over cure hits,
	# `cure_entry_at` over their flattened (def, cleared) entries.
	var cure_at := 0
	var cure_entry_at := 0
	var marks := _rebuild_blasts(r, graph)
	for i in r.kinds.size():
		var gated := (r.flags[i] & FLAG_GATED) != 0
		var amount: float = 0.0 if gated else r.amounts[i]
		var hit: HitInstance
		if r.kinds[i] == int(HitInstance.Kind.HEAL):
			hit = HealInstance.new()
		elif r.kinds[i] == int(HitInstance.Kind.STATUS):
			var si := StatusInstance.new()
			var def_path: String = r.status_defs[i] if i < r.status_defs.size() else ""
			if not def_path.is_empty():
				if ResourceLoader.exists(def_path):
					si.def = load(def_path) as StatusDef
				else:
					push_warning("AttackRecord: status def %s not found on this machine" % def_path)
			# The authority's own `land_on` already folded potency and
			# resistance into this number (#963); the peer lands it flat.
			si.power = amount
			si.power_resolved = true
			# The landed host is a resolved fact too (#996): the peer lands on
			# the shipped host, never re-derives it from its own node HP.
			if i < r.status_hosts.size():
				si.host_kind = r.status_hosts[i] as StatusInstance.HostKind
			hit = si
		elif r.kinds[i] == int(HitInstance.Kind.ADDON_DESTROY):
			hit = AddonDestroyInstance.new()
		elif r.kinds[i] == int(HitInstance.Kind.EXERT):
			hit = ExertInstance.new()
		elif r.kinds[i] == int(HitInstance.Kind.CURE):
			# The authority planned these counts on the world its walk read;
			# the peer clears exactly them. A def this machine cannot load is
			# dropped loudly with its count, never cleared blind.
			var ci := CureInstance.new()
			var count := r.cure_counts[cure_at] if cure_at < r.cure_counts.size() else 0
			cure_at += 1
			for k in count:
				var path: String = r.cure_defs[cure_entry_at + k]
				if path.is_empty() or not ResourceLoader.exists(path):
					push_warning("AttackRecord: cured status %s not found on this machine" % path)
					continue
				var at := cure_entry_at + k
				ci.add(load(path) as StatusDef, r.cure_cleared[at],
						at < r.cure_core.size() and r.cure_core[at] != 0)
			cure_entry_at += count
			ci.heal = amount
			hit = ci
		elif r.kinds[i] == int(HitInstance.Kind.GATE_FLIP):
			# The pairs back to [Gate]s by identity on THIS board; a pair the
			# peer cannot resolve is dropped loudly rather than flipped blind.
			var flip := GateFlipInstance.new()
			var count := r.gate_counts[flip_at] if flip_at < r.gate_counts.size() else 0
			flip_at += 1
			for k in count:
				var a := _node_of(r.gate_from[gate_at + k], graph)
				var b := _node_of(r.gate_to[gate_at + k], graph)
				var gate := graph.gate_between(a, b) if graph != null and a != null and b != null else null
				if gate == null:
					push_warning("AttackRecord: fused gate %d-%d not found on this machine"
							% [r.gate_from[gate_at + k], r.gate_to[gate_at + k]])
					continue
				flip.gates.append(gate)
			gate_at += count
			hit = flip
		elif (r.flags[i] & FLAG_BURST) != 0:
			hit = HitGather.burst(amount)
		else:
			var di := DamageInstance.new()
			# Already mitigated on the host. TRUE is the one path
			# `Mitigation.apply` returns `raw.amount` from unchanged — the
			# alternative is re-applying armour to a post-armour number.
			di.type = DamageInstance.Type.TRUE
			hit = di
		# `basis` stays at its FLAT default on purpose: the authority's own
		# `land_on` already resolved a PERCENT_MAX coefficient into this number
		# (HitInstance.resolve_amount), and a peer must land it, not re-scale it.
		hit.amount = amount
		# The landing key, on every hit: a peer's coordinator finds an arrow's
		# riders by it, a peer's drain partitions released riders by it.
		if i < r.status_keys.size():
			hit.hit_key = r.status_keys[i]
		# The authority already decided every land-time gate; a replay never
		# re-reads ownership for a mask ([method HitInstance.rider_gated]).
		hit.land_resolved = true
		# Carried even when the replay lands nothing (gated, or mitigated to
		# zero on the host), so a VFX reader sees the host's number rather
		# than an empty one.
		hit.effective_amount = r.amounts[i]
		hit.crit_multiplier = 1.0
		hit.is_crit = (r.flags[i] & FLAG_CRIT) != 0
		hit.crit_tier = r.crit_tiers[i]
		if i < r.hp_before.size():
			hit.hp_before = r.hp_before[i]
			hit.hp_after = r.hp_after[i]
			hit.hp_max = r.hp_max[i]
		if i < r.pops.size():
			# 0 means "popped nothing", which `_node_of` already answers as null.
			hit.popped_vertex = _node_of(r.pops[i], graph)
		if i < r.sweeps.size():
			hit.sweep_factor = r.sweeps[i]
		if i < r.blasts.size() and r.blasts[i] > 0 and r.blasts[i] <= marks.size():
			hit.blast_mark = marks[r.blasts[i] - 1]
		# The cascade this landing caused, RECORDED. A peer applies exactly this
		# set instead of walking the defender's navigator for one — under the
		# filtered-delta model it may not hold the nodes that walk would visit,
		# and re-deriving is the one place `.claude/rules/multiplayer-sync.md`'s
		# "a peer replays a recorded result" was not literally true (#518).
		if i < r.dealloc_counts.size():
			var count := r.dealloc_counts[i]
			var entries: Array[DeallocEntry] = []
			for k in count:
				var at := dealloc_at + k
				var entry := DeallocEntry.new()
				entry.node_id = r.dealloc_nodes[at]
				entry.node = _node_of(entry.node_id, graph)
				entry.allocation_level = r.dealloc_levels[at]
				entry.wound = r.dealloc_wounds[at]
				entry.chip = r.dealloc_chips[at]
				if at < r.dealloc_label_counts.size():
					var label_count := r.dealloc_label_counts[at]
					entry.revoked_labels = r.dealloc_labels.slice(label_at, label_at + label_count)
					label_at += label_count
				if at < r.spill_counts.size():
					spill_at = _rebuild_spill(r, entry, spill_at, r.spill_counts[at], graph)
				entries.append(entry)
			hit.deallocations = entries
			dealloc_at += count
		if i < r.settle_counts.size():
			settle_at = _rebuild_settle(r, hit, settle_at, r.settle_counts[i], graph)
		if i < r.terrain_counts.size():
			for k in r.terrain_counts[i]:
				var at := terrain_at + k
				if at < r.terrain_dt.size():
					hit.terrain_ops.append([_node_of(r.terrain_nodes[at], graph),
							r.terrain_dt[at], r.terrain_dc[at]])
			terrain_at += r.terrain_counts[i]
		if i < r.terrain_sum_counts.size():
			var n := r.terrain_sum_counts[i]
			if n > 0 and sums_at + n <= r.terrain_sums.size():
				hit.terrain_sums = r.terrain_sums.slice(sums_at, sums_at + n)
			sums_at += n
		if i < r.row_counts.size():
			for k in r.row_counts[i]:
				var at := row_at + k
				if at < r.row_deltas.size():
					var path := r.row_defs[at]
					var def: StatusDef = null
					if not path.is_empty():
						if ResourceLoader.exists(path):
							def = load(path) as StatusDef
						else:
							push_warning("AttackRecord: row def %s not found on this machine" % path)
					var conv := {}
					if at < r.row_conv_counts.size():
						for c in r.row_conv_counts[at]:
							if conv_at + c < r.row_conv_stacks.size():
								conv[StringName(r.row_conv_elements[conv_at + c])] = \
										r.row_conv_stacks[conv_at + c]
						conv_at += r.row_conv_counts[at]
					hit.row_ops.append([_node_of(r.row_nodes[at], graph),
							StatusInstance.HostKind.NODE, def, r.row_deltas[at], conv])
			row_at += r.row_counts[i]
		if i < r.payload_counts.size():
			var psi := hit as StatusInstance
			for k in r.payload_counts[i]:
				var at := payload_at + k
				if psi == null or at >= r.payload_deltas.size():
					continue
				var path := r.payload_defs[at]
				if path.is_empty() or not ResourceLoader.exists(path):
					push_warning("AttackRecord: payload def %s not found on this machine" % path)
					continue
				psi.payload_deltas.append([load(path) as StatusDef, r.payload_deltas[at],
						str_to_var(r.payload_keys[at]) if at < r.payload_keys.size() else true])
			payload_at += r.payload_counts[i]
		if i < r.ice_counts.size():
			for k in r.ice_counts[i]:
				var at := ice_at + k
				if at < r.ice_excess.size():
					hit.ice_cues.append([_node_of(r.ice_nodes[at], graph), r.ice_excess[at]])
			ice_at += r.ice_counts[i]
		hit.staged = (r.flags[i] & FLAG_STAGED) != 0
		hit.is_copy = (r.flags[i] & FLAG_COPY) != 0
		hit.gated = gated
		hit.structural_key = r.structural[i]
		hit.target = _node_of(r.targets[i], graph)
		hit.origin = _node_of(r.origins[i], graph)
		hit.attacker = graph.get_by_entity_id(r.attackers[i]) if graph != null else null
		if i < r.ammo_types.size():
			hit.ammo_type_id = StringName(r.ammo_types[i])
		outcome.hits.append(hit)
	# Running offset into the flattened predecessor array, same shape as
	# `dealloc_at` above — advanced by each event's own count.
	var pred_at := 0
	for i in r.beats.size():
		var event := PropagationEvent.new()
		event.beat = r.beats[i]
		event.visit_index = r.visits[i] if i < r.visits.size() else 0
		event.is_terminal = i < r.terminals.size() and r.terminals[i] != 0
		event.verb = r.verbs[i] as PropagationEvent.Verb
		event.origin = _node_of(r.event_origins[i], graph)
		event.target = _node_of(r.event_targets[i], graph)
		event.predecessor = _node_of(r.preds[i], graph)
		if i < r.pred_counts.size():
			var count := r.pred_counts[i]
			var set: Array[SkillNode] = []
			for k in count:
				set.append(_node_of(r.pred_all[pred_at + k], graph))
			event.predecessors = set
			pred_at += count
		var refs: PackedInt32Array = r.event_hits[i] if i < r.event_hits.size() else PackedInt32Array()
		for index in refs:
			if index >= 0 and index < outcome.hits.size():
				# The SAME object, not a copy — [PropagationEvent]'s contract.
				event.hits.append(outcome.hits[index])
		outcome.timeline.append(event)
	# Seconds are minted HERE, on the peer, from the structure that just
	# crossed plus this machine's own rate (#543 D4) — never decoded, because
	# they were never encoded. One compile, so the applier's wait and the VFX
	# layer read the same schedule object rather than two agreeing copies.
	outcome.schedule = OutcomeSchedule.compile(outcome, _tempo_of(r.tempo), rate)
	return outcome


## The [PresentationTempo] a schedule was compiled against, as a path — "" when
## it is the shared default or when nothing compiled one, which is the same
## thing to the far side ([method OutcomeSchedule.compile] falls back to
## [method PresentationTempo.shared_default] on null).
static func _tempo_path(outcome: AttackOutcome) -> String:
	if outcome.schedule == null or outcome.schedule.tempo == null:
		return ""
	var path: String = outcome.schedule.tempo.resource_path
	return "" if path == PresentationTempo.DEFAULT_PATH else path


## Inverse of [method _tempo_path]. A path the peer cannot resolve (a build
## skew, a renamed `.tres`) degrades to the shared default rather than to no
## presentation at all — a spell that plays on the wrong CADENCE is a cosmetic
## bug; one that does not play is a lost turn.
static func _tempo_of(path: String) -> PresentationTempo:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as PresentationTempo


## [param mark]'s 1-based row in [param r]'s blast table, appending it on
## first sight; 0 for no mark. The per-hit index rides every record like
## `pops`; a blastless record omits only the table keys. The go-off column
## starts at the first row that names one, padding the rows before it with "",
## so a record of unnamed blasts writes no new key (#1798); the generation
## column the same way at the first row past generation 0, padding with 0
## (#1799).
static func _capture_blast(r: AttackRecord, mark: BlastMark, index: Dictionary, graph: Graph) -> int:
	if mark == null:
		return 0
	if index.has(mark):
		return index[mark]
	r.blast_centres.append(_id_of(mark.centre, graph))
	var named := String(mark.go_off.id) if mark.go_off != null else ""
	if not named.is_empty() and r.blast_go_offs.is_empty():
		r.blast_go_offs.resize(r.blast_centres.size() - 1)
	if not named.is_empty() or not r.blast_go_offs.is_empty():
		r.blast_go_offs.append(named)
	if mark.generation != 0 and r.blast_generations.is_empty():
		r.blast_generations.resize(r.blast_centres.size() - 1)
	if mark.generation != 0 or not r.blast_generations.is_empty():
		r.blast_generations.append(mark.generation)
	r.blast_reach.append(mark.reach)
	r.blast_power.append(mark.power)
	r.blast_attackers.append(mark.attacker.entity_id if mark.attacker != null else 0)
	r.blast_rider_counts.append(mark.riders.size())
	for rider in mark.riders:
		r.blast_riders.append(String(rider.id) if rider != null else "")
	index[mark] = r.blast_centres.size()
	return index[mark]


## The blast table back as one [BlastMark] per row, riders and the go-off
## resolved by id through [IdentityRoster] (authored content both peers hold).
## A row past the go-off column, or "" in it, names no go-off; a row past the
## generation column is generation 0.
static func _rebuild_blasts(r: AttackRecord, graph: Graph) -> Array[BlastMark]:
	var marks: Array[BlastMark] = []
	var roster := IdentityRoster.shared() \
			if not r.blast_riders.is_empty() or not r.blast_go_offs.is_empty() else null
	var rider_at := 0
	for k in r.blast_centres.size():
		var mark := BlastMark.new()
		mark.centre = _node_of(r.blast_centres[k], graph)
		mark.reach = r.blast_reach[k]
		mark.power = r.blast_power[k]
		mark.attacker = graph.get_by_entity_id(r.blast_attackers[k]) if graph != null else null
		if roster != null and k < r.blast_go_offs.size() and not r.blast_go_offs[k].is_empty():
			mark.go_off = roster.by_id(StringName(r.blast_go_offs[k]))
		if k < r.blast_generations.size():
			mark.generation = r.blast_generations[k]
		for n in r.blast_rider_counts[k]:
			var identity := roster.by_id(StringName(r.blast_riders[rider_at + n])) if roster != null else null
			if identity != null:
				mark.riders.append(identity)
		rider_at += r.blast_rider_counts[k]
		marks.append(mark)
	return marks


## Node -> wire id. Always through [method Graph.get_stable_id], never
## `node.stable_id`: node ids mint LAZILY, so a container-added or
## hand-authored node reads 0 until something forces a topology rebuild
## (`.claude/rules/multiplayer-sync.md`).
static func _id_of(node: SkillNode, graph: Graph) -> int:
	if node == null or graph == null or not is_instance_valid(node):
		return 0
	return graph.get_stable_id(node)


## Unpacks [param entry]'s recorded spill starting at [param at]; returns the
## offset past it. Slices are the receiving machine's live ones — a replay
## translates them into the world it lands in ([method CombatWorld.flush_removals]).
## A receiver this peer does not hold (fog) rebuilds as null and lands as burned
## here while the host transferred it — the same seam as a dealloc entry whose
## node the peer lacks.
static func _rebuild_spill(r: AttackRecord, entry: DeallocEntry, at: int, count: int,
		graph: Graph) -> int:
	var from: NodeCombat = entry.node.get_combat() if entry.node != null else null
	for k in count:
		var i := at + k
		if i >= r.spill_amounts.size():
			break
		var to_node := _node_of(r.spill_to[i], graph)
		var to: NodeCombat = to_node.get_combat() if to_node != null else null
		var path := r.spill_defs[i]
		var def: StatusDef = load(path) as StatusDef if not path.is_empty() else null
		var key: Variant = str_to_var(r.spill_keys[i]) if i < r.spill_keys.size() else true
		entry.spill.append(StackTransfer.new(from, to, r.spill_amounts[i], key))
		entry.spill_defs.append(def)
	return at + count


static func _capture_settle(r: AttackRecord, hit: HitInstance, graph: Graph) -> void:
	r.settle_counts.append(hit.settle.size())
	for op in hit.settle:
		var from = op.from if op != null else null
		var to = op.to if op != null else null
		r.settle_from.append(_id_of(_holder_node(from), graph))
		r.settle_to.append(_id_of(_holder_node(to), graph))
		r.settle_core.append((SETTLE_FROM_CORE if from is EntityCombat else 0)
				| (SETTLE_TO_CORE if to is EntityCombat else 0))
		r.settle_defs.append(op.def.resource_path if op != null and op.def != null else "")
		r.settle_amounts.append(op.amount if op != null else 0.0)
		r.settle_keys.append(var_to_str(op.key if op != null else true))
		r.settle_thresholds.append(op.threshold if op != null else 0)
		r.settle_batches.append(op.batch if op != null else 0)


## Unpacks [param hit]'s recorded settle starting at [param at]; returns the
## offset past it. A node this peer does not hold (fog) rebuilds as null — a
## burned transfer, a skipped burst — the [method _rebuild_spill] seam.
static func _rebuild_settle(r: AttackRecord, hit: HitInstance, at: int, count: int,
		graph: Graph) -> int:
	for k in count:
		var i := at + k
		if i >= r.settle_amounts.size():
			break
		var op := CombatWorld.SettleOp.new()
		var core := r.settle_core[i] if i < r.settle_core.size() else 0
		op.from = _holder_of(_node_of(r.settle_from[i], graph), core & SETTLE_FROM_CORE != 0)
		op.to = _holder_of(_node_of(r.settle_to[i], graph), core & SETTLE_TO_CORE != 0)
		var path := r.settle_defs[i]
		op.def = load(path) as StatusDef if not path.is_empty() else null
		op.key = str_to_var(r.settle_keys[i]) if i < r.settle_keys.size() else true
		op.amount = r.settle_amounts[i]
		op.threshold = r.settle_thresholds[i] if i < r.settle_thresholds.size() else 0
		op.batch = r.settle_batches[i] if i < r.settle_batches.size() else 0
		hit.settle.append(op)
	return at + count


## The node a settle holder is wired as: a node slice's real node, or a core
## pile's core node (the core cannot move mid-attack, so it names the same
## entity on every peer).
static func _holder_node(holder) -> SkillNode:
	if holder == null:
		return null
	if holder is EntityCombat:
		var core: NodeCombat = holder.core()
		return core.real() if core != null else null
	return holder.real()


## [method _holder_node]'s inverse: [param node]'s live slice, or with
## [param core] the live pile of the entity standing on it. Null when fogged.
static func _holder_of(node: SkillNode, core: bool):
	if node == null:
		return null
	if not core:
		return node.get_combat()
	return node.owned_by.get_combat() if node.owned_by != null else null


static func _node_of(id: int, graph: Graph) -> SkillNode:
	if id == 0 or graph == null:
		return null
	return graph.get_by_stable_id(id)

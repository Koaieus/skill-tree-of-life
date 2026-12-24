@tool
class_name BlastVFX
extends Node2D

## The board blast look, level-wide: on [signal Events.blast_landed] it plays
## one [member visual_scene] sized to the mark — or, when the mark's band holds
## an [EdgeGoOff], one [member arc_scene] — at the mark's centre node, and frees
## it when done. A repeat of a blast still on screen ([method key_for]) re-pulses
## its live visual instead ([member coalesce]). Bus-driven like the pop burst — the cue arrives on the mutation
## clock from [OutcomeApplier], on the authority and peers alike.

## The disc fill default, shared with the sandbox blast tab.
const DEFAULT_DISC_FILL := 0.22

## The one-shot per blast.
@export var visual_scene: PackedScene = preload("res://ui/vfx/blast_visual.tscn")
## The edge go-off's layer, played in place of the disc; its hops are the
## mark's level ([member BlastMark.power]).
@export var arc_scene: PackedScene = preload("res://ui/vfx/arc_layer.tscn")
## The layer a rider gets when its aspect authors none ([member Aspect.blast_layer]).
@export var rider_layer_scene: PackedScene = preload("res://ui/vfx/rider_blast_layer.tscn")
## Where a rider identity finds its aspect's bespoke layer; null = the shared roster.
@export var roster: AspectRoster = null
## Where a go-off's band finds its element; null = the shared [ElementRoster].
@export var element_roster: ElementRoster = null
## How opaque the filled disc under an element's blast ring is (Burning's disc
## reads as a disc). Tentative, easy to change.
@export_range(0.0, 1.0, 0.01) var element_disc_fill: float = DEFAULT_DISC_FILL
## One live visual per centre node, go-off and attacker: a repeat cue (each
## arrow of a volley sends one) re-pulses it. Off = one visual per mark.
## Tentative, easy to change.
@export var coalesce: bool = true
## Silences the ring (a headless harness, a cinematic).
@export var muted: bool = false
## Seconds between a cascade's generations (tentative, #1799): a disc whose
## go-off fired at generation g ([member BlastMark.generation]; ADR 0091 §1)
## plays g × this after its cue, so a chained node's disc fires visibly after
## its parent's. Read off the mark, so an observer replay staggers the same.
@export_range(0.0, 1.0, 0.01, "or_greater", "suffix:s") var generation_stagger: float = 0.12

## The visual on screen per blast ([method key_for]), by instance id; an entry
## goes when its visual leaves the tree.
var _live: Dictionary[String, int] = {}


func _ready() -> void:
	if not Events.blast_landed.is_connected(_on_blast_landed):
		Events.blast_landed.connect(_on_blast_landed)


func _on_blast_landed(mark: BlastMark) -> void:
	if muted or not plays_here(mark):
		return
	var delay := delay_for(mark)
	if delay <= 0.0 or not is_inside_tree():
		spawn(mark)
		return
	get_tree().create_timer(delay, false).timeout.connect(_on_stagger_elapsed.bind(mark))


## Whether [param mark]'s ring belongs to this board: under a [Graph] (a
## level, a sandbox world), only a mark centred on one of its nodes — the bus
## is global, and several live sandbox tabs each mount a board. Anywhere else
## (no Graph parent), every mark.
func plays_here(mark: BlastMark) -> bool:
	var board := get_parent() as Graph
	if board == null or mark == null or not is_instance_valid(mark.centre):
		return true
	return board.is_ancestor_of(mark.centre)


## A staggered ring's cue at its time: none if muted or out of the tree since.
func _on_stagger_elapsed(mark: BlastMark) -> void:
	if not muted and is_inside_tree():
		spawn(mark)


## How long after its cue [param mark]'s ring waits: its generation ×
## [member generation_stagger]; 0 at generation 0.
func delay_for(mark: BlastMark) -> float:
	return maxf(0.0, (mark.generation if mark != null else 0) * generation_stagger)


## What makes two marks one blast to the eye: the same centre node, go-off
## identity and attacker.
static func key_for(mark: BlastMark) -> String:
	return "%d|%s|%d" % [mark.centre.get_instance_id(),
			mark.go_off.id if mark.go_off != null else &"",
			mark.attacker.get_instance_id() if is_instance_valid(mark.attacker) else 0]


## The visual still playing [param mark]'s blast, or null: none, one already on
## its way out, or [member coalesce] off.
func _live_for(mark: BlastMark) -> Node2D:
	var id: int = _live.get(key_for(mark), 0) if coalesce else 0
	if not is_instance_id_valid(id):
		return null
	var visual := instance_from_id(id) as Node2D
	return visual if visual != null and not visual.is_queued_for_deletion() else null


## Seat [param visual] as [param mark]'s live one, until it leaves the tree.
func _latch(mark: BlastMark, visual: Node2D) -> void:
	if not coalesce:
		return
	var key := key_for(mark)
	var id := visual.get_instance_id()
	_live[key] = id
	visual.tree_exiting.connect(_unlatch.bind(key, id))


## Drop [param key]'s entry, unless a newer visual holds it.
func _unlatch(key: String, id: int) -> void:
	if _live.get(key, 0) == id:
		_live.erase(key)


## Play [param mark] with its rider layers: one arc layer when its band holds an
## [EdgeGoOff], else one ring. A repeat of a live blast re-pulses that ring and
## returns it, laying no more layers. Null for a mark with nothing to centre it on, or
## when an arc played (an [ArcLayer] is not a [BlastVisual]: [method spawn_arc]).
func spawn(mark: BlastMark) -> BlastVisual:
	if mark == null or not is_instance_valid(mark.centre):
		return null
	var elements := element_roster if element_roster != null else ElementRoster.shared()
	if is_edge(mark.go_off, elements):
		spawn_arc(mark, elements)
		return null
	var live := _live_for(mark) as BlastVisual
	if live != null:
		live.repulse(mark)
		return live
	if visual_scene == null:
		return null
	var visual := visual_scene.instantiate() as BlastVisual
	if visual == null:
		return null
	add_child(visual)
	visual.global_position = mark.centre.global_position
	visual.setup(mark)
	apply_look(visual, mark.go_off, elements, element_disc_fill)
	visual.companions = layers_for(mark.riders,
			roster if roster != null else AspectRoster.shared(), rider_layer_scene)
	visual.finished.connect(visual.queue_free)
	_latch(mark, visual)
	visual.play()
	return visual


## Play one arc layer for [param mark] instead of the disc: the element's colour,
## the mark's level as its hops (at least 1), one [member generation_stagger]
## per hop, and the rider layers, sized to the arc's extent. A repeat of a live arc re-pulses and returns it.
## Null when no arc scene is set.
func spawn_arc(mark: BlastMark, elements: ElementRoster) -> ArcLayer:
	if mark == null or not is_instance_valid(mark.centre) or arc_scene == null:
		return null
	var live := _live_for(mark) as ArcLayer
	if live != null:
		live.repulse(mark)
		return live
	var arc := arc_scene.instantiate() as ArcLayer
	if arc == null:
		return null
	add_child(arc)
	arc.global_position = mark.centre.global_position
	var look := look_for(mark.go_off, elements)
	arc.setup(mark.centre, maxi(mark.power, 1), look.tint if look != null else Emissive.NEUTRAL,
			mark.riders)
	arc.hop_stagger = generation_stagger
	arc.companions = layers_for(mark.riders,
			roster if roster != null else AspectRoster.shared(), rider_layer_scene)
	_latch(mark, arc)
	arc.play()
	return arc


## One layer scene per rider, in order: its aspect's authored
## [member Aspect.blast_layer], else [param generic] (a bare status, or an
## aspect with none).
static func layers_for(riders: Array[Identity], roster: AspectRoster, generic: PackedScene) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for identity in riders:
		var aspect := roster.by_id(identity.id) if roster != null and identity != null else null
		var bespoke := aspect.blast_layer if aspect != null else null
		out.append(bespoke if bespoke != null else generic)
	return out


## The element identity whose band holds [param go_off] (Fire for Burning), so
## a disc plays in its element's colour; null for a
## null go-off or a band no element holds: the visual keeps its scene default.
static func look_for(go_off: Identity, elements: ElementRoster) -> Identity:
	if go_off == null or elements == null:
		return null
	for element in elements.elements:
		if element == null:
			continue
		for band in element.bands:
			if band != null and band.identity != null and band.identity.id == go_off.id:
				return element.identity
	return null


## True iff the band [param go_off] names holds an [EdgeGoOff] (Lightning's
## Shocked), so the blast plays an arc layer instead of the disc. The bands are
## walked as [method look_for] walks them; false for a null go-off or a band no
## element holds.
static func is_edge(go_off: Identity, elements: ElementRoster) -> bool:
	if go_off == null or elements == null:
		return false
	for element in elements.elements:
		if element == null:
			continue
		for band in element.bands:
			if band != null and band.identity != null and band.identity.id == go_off.id:
				return band.go_off is EdgeGoOff
	return false


## Restyle [param visual] by the [GoOff] identity its mark names: the element's
## colour and a filled disc of [param fill] opacity, or the plain ring.
## The sandbox blast tab calls this too.
static func apply_look(visual: BlastVisual, go_off: Identity, elements: ElementRoster, fill: float) -> void:
	var look := look_for(go_off, elements)
	if look == null:
		return
	visual.identity = look
	visual.disc_fill = fill

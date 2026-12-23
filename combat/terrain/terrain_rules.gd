@tool
class_name TerrainRules
extends Resource

## The shared terrain knobs (`docs/domain/elements.md` § Terrain), one
## resource so every reader — the band function here, #1795's world-turn
## pass, #1796's display, #1798 — tunes from the same file. Never a const.

const PATH := "res://combat/terrain/terrain_rules.tres"

## T per point of GRAPH degree: a node of degree d is inert to terrain up to
## `t_per_degree × d` stacks and primes past it (owner, 2026-11-08: a leaf
## holds 2 of any element without effect, the third primes). Tentative knob.
@export_range(1, 8, 1) var t_per_degree: int = 2:
	set(value):
		t_per_degree = value
		emit_changed()


## The one instance, held once read: an unheld `load()` is freed with its last
## user, and the next call would read the file again. Every caller shares it, so
## a test that writes to the rules restores what it wrote.
static var _shared: TerrainRules = null


static func shared() -> TerrainRules:
	if _shared == null:
		_shared = load(PATH) as TerrainRules
	return _shared

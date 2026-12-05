class_name RingArc
extends RefCounted
## One segment of the hero emblem's rim: an aspect the entity has bought into
## and the arc it takes. Pure data, built by [method RingSilhouette.arcs].
## Angles are degrees clockwise from 12 o'clock.

var id: StringName = &""
## Hue and noun source.
var identity: Identity = null
## Sum of the aspect's bought cell tiers.
var value: int = 0
var start_deg: float = 0.0
var end_deg: float = 0.0


func sweep() -> float:
	return end_deg - start_deg


func contains(deg: float) -> bool:
	return deg >= start_deg and deg <= end_deg

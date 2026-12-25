class_name TrackSurface
extends StaticBody3D
## Static collision for one kind of ground. Karts read `surface` from the body
## their ground rays hit: under Jolt a ray does not say which triangle it hit,
## so each kind of ground is a body of its own (docs/decision-moteur-physique.md).

## Null means plain road.
@export var surface: SurfaceDef
## Road that holds karts against their weight (TrackSegment.stick: loops,
## walls, ceilings): karts judge its slope against their own up rather than
## the world's, lie flat on it, and it holds them as hard as their speed
## allows (Kart._stick_hold).
@export var sticky: bool = false


func _init() -> void:
	collision_layer = PhysicsLayers.WORLD
	collision_mask = 0

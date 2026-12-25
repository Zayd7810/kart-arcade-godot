class_name PhysicsLayers
extends RefCounted
## Collision layer bits, named in project.godot under [layer_names].

## Track geometry: ground, walls, ramps. Ground rays only look at this layer.
const WORLD: int = 1 << 0
## Karts. The physics engine never makes karts collide with each other: kart
## to kart contact is resolved by the simulation itself (step 2).
const KART: int = 1 << 1

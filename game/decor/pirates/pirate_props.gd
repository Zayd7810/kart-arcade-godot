class_name PirateProps
extends Node3D
## Pieces of the pirate island's kit set around the circuit: palms and rocks
## repeated by rules, barrels, crates and cannons in small heaps on the
## beach, and the two landmarks: the stone gate standing over the road after
## the start, the stranded galleon beside the jump. Display only: no
## collision, positions from the centre line and each piece's index alone.

const KIT := "res://decor/pirates/kenney/"
const PALMS: Array[String] = ["palm-bend", "palm-straight", "palm-detailed-bend", "palm-detailed-straight"]
const ROCKS: Array[String] = ["rocks-sand-a", "rocks-sand-b", "rocks-sand-c"]
const HEAP: Array[String] = ["barrel", "crate", "barrel", "crate-bottles", "barrel", "chest"]

## Palms along the beach, beyond the outer wall: spacing (m), and how far
## beyond the wall (m) they may stand.
const BEACH_PALM_STEP: float = 14.0
const BEACH_PALM_FROM: float = 3.0
const BEACH_PALM_TO: float = 13.0
## Palms and rocks on the inner grass, beyond where karts are brought back
## (m from the nearest road).
const INNER_STEP: float = 26.0
const INNER_CLEARANCE: float = 27.0
## Heaps of barrels and crates, and cannons, on the beach (m between).
const HEAP_STEP: float = 70.0
const CANNON_STEP: float = 55.0
const PALM_SCALE: float = 1.9
const VISIBLE_RANGE: float = 170.0

## Stone gate: distance along the loop, stone colours, glow inside.
const GATE_DISTANCE: float = 62.0
const GATE_STONES: int = 13
const STONE_COLOR := Color(0.62, 0.64, 0.68)
const RUNE_COLOR := Color(0.38, 0.4, 0.46)
const GATE_GLOW := Color(0.3, 0.85, 1.0)
## Stranded galleon: distance along the loop, how far out (m), its scale.
const SHIP_DISTANCE: float = 172.0
const SHIP_OUT: float = 26.0
const SHIP_SCALE: float = 3.2

var _scenes: Dictionary[String, PackedScene] = {}


## Builds the pieces of `track` (already built).
static func build(track: Track) -> PirateProps:
	var props := PirateProps.new()
	props.name = "Kit"
	props._add_beach_palms(track)
	props._add_inner_scenery(track)
	props._add_heaps(track)
	props._add_gate(track)
	props._add_galleon(track)
	return props


func _piece(kind: String) -> Node3D:
	if not _scenes.has(kind):
		_scenes[kind] = load(KIT + kind + ".glb") as PackedScene
	var node := _scenes[kind].instantiate() as Node3D
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).visibility_range_end = VISIBLE_RANGE
	return node


## Where the beach is: outside the wall, on the outside of the loop.
static func _beach_spot(track: Track, distance: float, beyond_wall: float) -> Vector3:
	var frame := track.path.frame_at(fposmod(distance, track.path.total_length))
	var outside := signf(track.wall_offsets().y)
	var reach := absf(track.wall_offsets().y)
	var side := Vector3(frame.basis.x.x, 0.0, frame.basis.x.z).normalized()
	var spot := frame.origin + side * outside * (reach + beyond_wall)
	spot.y = Track.GROUND_Y
	return spot


## Golden ratio steps: well spread, the same every time.
static func _spread(index: int) -> float:
	return fposmod(float(index) * 0.618034, 1.0)


func _place(kind: String, spot: Vector3, turn: float, size: float, group: String) -> Node3D:
	var node := _piece(kind)
	node.position = spot
	node.rotation.y = turn
	node.scale = Vector3.ONE * size
	node.name = "%s%d" % [group, get_child_count()]
	add_child(node)
	return node


func _add_beach_palms(track: Track) -> void:
	var reach := absf(track.wall_offsets().y)
	var count := int(track.path.total_length / BEACH_PALM_STEP)
	for k: int in count:
		var distance := float(k) * BEACH_PALM_STEP + 5.0 * _spread(k)
		var out := lerpf(BEACH_PALM_FROM, BEACH_PALM_TO, _spread(k + 7))
		var spot := _beach_spot(track, distance, out)
		if not _on_beach(track, spot, reach):
			continue
		var size := PALM_SCALE * (0.85 + 0.35 * _spread(k + 3))
		_place(PALMS[k % PALMS.size()], spot, TAU * _spread(k + 11), size, "Palmier")


## True when `spot` is on the island's beach: clear of every road and its
## wall, and the sea is not cut away there (no road straight out).
static func _on_beach(track: Track, spot: Vector3, reach: float) -> bool:
	return CartoonDecor._clear_of_roads(track, spot, reach + 0.5)


func _add_inner_scenery(track: Track) -> void:
	var path := track.path
	var inside := -signf(track.wall_offsets().y)
	var count := int(path.total_length / INNER_STEP)
	for k: int in count:
		var frame := path.frame_at(float(k) * INNER_STEP)
		var side := Vector3(frame.basis.x.x, 0.0, frame.basis.x.z).normalized()
		var out := INNER_CLEARANCE + 2.0 + 30.0 * _spread(k + 5)
		var spot := frame.origin + side * inside * out
		spot.y = Track.GROUND_Y
		if not CartoonDecor._clear_of_roads(track, spot, INNER_CLEARANCE - CartoonDecor.CLEARANCE):
			continue
		if k % 3 == 2:
			_place(ROCKS[k % ROCKS.size()], spot, TAU * _spread(k), 1.2 + 0.6 * _spread(k + 2), "Rocher")
		else:
			_place(PALMS[k % PALMS.size()], spot, TAU * _spread(k + 1),
					PALM_SCALE * (0.9 + 0.3 * _spread(k + 4)), "Palmier")


## Small heaps of barrels and crates against the fence, cannons on the beach
## pointing out to sea, rocks where the beach stops.
func _add_heaps(track: Track) -> void:
	var path := track.path
	var reach := absf(track.wall_offsets().y)
	var outside := signf(track.wall_offsets().y)
	var count := int(path.total_length / HEAP_STEP)
	for k: int in count:
		var distance := float(k) * HEAP_STEP + 30.0
		var frame := path.frame_at(distance)
		var along := Vector3(-frame.basis.z.x, 0.0, -frame.basis.z.z).normalized()
		for piece: int in 3:
			var spot := _beach_spot(track, distance, 4.6 + 1.3 * float(piece % 2)) \
					+ along * (1.4 * float(piece) - 1.4)
			if not _on_beach(track, spot, reach):
				continue
			var kind := HEAP[(k + piece) % HEAP.size()]
			_place(kind, spot, TAU * _spread(k * 3 + piece), 1.0, "Tas")
	count = int(path.total_length / CANNON_STEP)
	for k: int in count:
		var distance := float(k) * CANNON_STEP + 12.0
		var spot := _beach_spot(track, distance, 8.0)
		if not _on_beach(track, spot, reach):
			continue
		var frame := path.frame_at(distance)
		var seaward := Vector3(frame.basis.x.x, 0.0, frame.basis.x.z).normalized() * outside
		var cannon := _place("cannon-mobile" if k % 2 == 0 else "cannon", spot, 0.0, 1.5, "Canon")
		# The Kenney cannon points along +z.
		cannon.basis = Basis.looking_at(-seaward, Vector3.UP).scaled(Vector3.ONE * 1.5)


## Arch of carved stone blocks over the road, standing on both sides beyond
## the shoulders, a ring of blue light inside it.
func _add_gate(track: Track) -> void:
	var frame := track.path.frame_at(GATE_DISTANCE)
	var side := Vector3(frame.basis.x.x, 0.0, frame.basis.x.z).normalized()
	var gate := Node3D.new()
	gate.name = "Portail"
	gate.transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)),
			Vector3(frame.origin.x, Track.GROUND_Y, frame.origin.z))
	add_child(gate)
	var radius := absf(track.wall_offsets().y) + 2.2
	var stone := _material(STONE_COLOR)
	var rune := _material(RUNE_COLOR)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = GATE_GLOW
	# Straight legs up to the spring of the arch, then the half circle.
	var leg := 4.0
	for x: float in [-radius, radius]:
		var pillar := BoxMesh.new()
		pillar.size = Vector3(3.2, leg, 3.0)
		gate.add_child(_part(pillar, stone, Vector3(x, leg * 0.5, 0.0), 0.0))
	for k: int in GATE_STONES:
		var angle := PI * (float(k) + 0.5) / float(GATE_STONES)
		# Each block's height runs along the arch (tangent at `angle`).
		var block := BoxMesh.new()
		var arc := PI * radius / float(GATE_STONES)
		block.size = Vector3(3.2, arc * 0.94, 3.0)
		var at := Vector3(cos(angle) * radius, leg + sin(angle) * radius, 0.0)
		gate.add_child(_part(block, stone, at, angle))
		# A carved mark on each face: plain shapes, never a face.
		var mark := BoxMesh.new()
		mark.size = Vector3(0.5, arc * 0.45, 3.1)
		gate.add_child(_part(mark, rune, at, angle + (0.4 if k % 2 == 0 else -0.4)))
		var light := BoxMesh.new()
		light.size = Vector3(0.6, arc * 0.98, 0.6)
		var inner := Vector3(cos(angle) * (radius - 1.9), leg + sin(angle) * (radius - 1.9), 0.0)
		var ring := _part(light, glow, inner, angle)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(ring)
	for x: float in [-1.0, 1.0]:
		var light := BoxMesh.new()
		light.size = Vector3(0.6, leg, 0.6)
		var ring := _part(light, glow, Vector3(x * (radius - 1.9), leg * 0.5, 0.0), 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(ring)


## The wrecked galleon on the beach beside the jump, its bow toward the
## road, as if the jump were its gangway.
func _add_galleon(track: Track) -> void:
	var spot := _beach_spot(track, SHIP_DISTANCE, SHIP_OUT)
	var frame := track.path.frame_at(SHIP_DISTANCE)
	var outside := signf(track.wall_offsets().y)
	var seaward := Vector3(frame.basis.x.x, 0.0, frame.basis.x.z).normalized() * outside
	var ship := _piece("ship-wreck")
	ship.name = "Galion"
	for mesh: Node in ship.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).visibility_range_end = 0.0
	# Lying along the shore, tilted a little as if stranded.
	var along := seaward.cross(Vector3.UP)
	ship.basis = Basis.looking_at(along, Vector3.UP).rotated(along, 0.12).scaled(Vector3.ONE * SHIP_SCALE)
	ship.position = spot - Vector3.UP * 0.6
	add_child(ship)


func _part(mesh: Mesh, material: Material, at: Vector3, angle: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.rotation.z = angle
	return part


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material

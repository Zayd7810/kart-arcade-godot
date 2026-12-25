class_name CartoonDecor
extends Node3D
## Trial scenery of the "dessin animé" style (30/11): round trees, pines and
## rocks on the grass beside the circuit, the trees swaying gently. Display
## only: no collision, no physics body, positions from the centre line alone
## (never the race's random numbers), so races are unchanged.

## Spacing of the scenery along the main loop (m).
const SPACING: float = 22.0
## Distance kept from any road or wall, on every route (m).
const CLEARANCE: float = 3.5
## Beyond this distance from the camera the scenery is not drawn (m).
const VISIBLE_RANGE: float = 140.0
const SWAY_ANGLE: float = 0.05
const SWAY_SPEED: float = 1.3

const TRUNK_COLOR := Color(0.55, 0.33, 0.18)
const LEAF_COLOR := Color(0.24, 0.62, 0.2)
const PINE_COLOR := Color(0.12, 0.47, 0.3)
const ROCK_COLOR := Color(0.62, 0.6, 0.66)

## The swaying trees and their phases.
var _swaying: Array[Node3D] = []
var _phases: PackedFloat32Array = []
var _time: float = 0.0


## Builds the scenery of `track` (already built).
static func build(track: Track) -> CartoonDecor:
	var decor := CartoonDecor.new()
	decor.name = "Decor"
	decor._populate(track)
	return decor


func _populate(track: Track) -> void:
	var path := track.path
	var reach := absf(track.wall_offsets().y)
	var trunk := _material(TRUNK_COLOR)
	var leaves := _material(LEAF_COLOR)
	var pine := _material(PINE_COLOR)
	var rock := _material(ROCK_COLOR)
	var index := 0
	var distance := SPACING * 0.5
	while distance < path.total_length:
		var frame := path.frame_at(distance)
		var side := 1.0 if index % 2 == 0 else -1.0
		var offset := reach + CLEARANCE + 2.0 + float((index * 7) % 9)
		var spot := frame.origin + frame.basis.x * side * offset
		spot.y = Track.GROUND_Y
		if _clear_of_roads(track, spot, reach):
			var kind := index % 5
			var piece: Node3D
			if kind == 1 or kind == 4:
				piece = _pine(pine, trunk)
			elif kind == 3:
				piece = _rock(rock)
			else:
				piece = _round_tree(leaves, trunk)
			piece.position = spot
			piece.rotation.y = float(index) * 2.4
			var size := 0.85 + 0.1 * float((index * 3) % 5)
			piece.scale = Vector3.ONE * size
			add_child(piece)
			if kind != 3:
				_swaying.append(piece)
				_phases.append(float(index) * 1.7)
		index += 1
		distance += SPACING


## True when `spot` stands on grass, away from every route's road and walls,
## below no bridge.
static func _clear_of_roads(track: Track, spot: Vector3, reach: float) -> bool:
	var found := track.path.locate(spot)
	var origin := track.path.frame_at(found[0], int(found[1])).origin
	if Vector2(spot.x - origin.x, spot.z - origin.z).length() < reach + CLEARANCE:
		return false
	var definition := track.definition
	if definition.has_shortcut():
		var from := track.path.frame_at(definition.shortcut_from).origin
		var to := track.path.frame_at(definition.shortcut_to).origin
		var flat := Vector2(spot.x, spot.z)
		var closest := Geometry2D.get_closest_point_to_segment(flat, Vector2(from.x, from.z), Vector2(to.x, to.z))
		if flat.distance_to(closest) < definition.shortcut_width * 0.5 + CLEARANCE:
			return false
	return true


func _process(delta: float) -> void:
	_time += delta
	for i: int in _swaying.size():
		var tree := _swaying[i]
		var t := _time * SWAY_SPEED + _phases[i]
		tree.rotation.x = sin(t) * SWAY_ANGLE
		tree.rotation.z = sin(t * 0.8 + 1.0) * SWAY_ANGLE


func _round_tree(leaves: StandardMaterial3D, trunk: StandardMaterial3D) -> Node3D:
	var tree := Node3D.new()
	var stem := CylinderMesh.new()
	stem.top_radius = 0.28
	stem.bottom_radius = 0.38
	stem.height = 2.4
	stem.radial_segments = 8
	stem.rings = 1
	tree.add_child(_part(stem, trunk, Vector3(0.0, 1.2, 0.0)))
	var crown := SphereMesh.new()
	crown.radius = 2.0
	crown.height = 3.6
	crown.radial_segments = 12
	crown.rings = 6
	tree.add_child(_part(crown, leaves, Vector3(0.0, 3.7, 0.0)))
	return tree


func _pine(leaves: StandardMaterial3D, trunk: StandardMaterial3D) -> Node3D:
	var tree := Node3D.new()
	var stem := CylinderMesh.new()
	stem.top_radius = 0.22
	stem.bottom_radius = 0.3
	stem.height = 1.6
	stem.radial_segments = 8
	stem.rings = 1
	tree.add_child(_part(stem, trunk, Vector3(0.0, 0.8, 0.0)))
	for level: int in 2:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 1.9 - 0.6 * float(level)
		cone.height = 3.0 - 0.6 * float(level)
		cone.radial_segments = 8
		cone.rings = 1
		tree.add_child(_part(cone, leaves, Vector3(0.0, 2.6 + 1.6 * float(level), 0.0)))
	return tree


func _rock(material: StandardMaterial3D) -> Node3D:
	var rock := Node3D.new()
	var stone := SphereMesh.new()
	stone.radius = 1.2
	stone.height = 1.5
	stone.radial_segments = 7
	stone.rings = 3
	rock.add_child(_part(stone, material, Vector3(0.0, 0.45, 0.0)))
	return rock


func _part(mesh: Mesh, material: StandardMaterial3D, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.visibility_range_end = VISIBLE_RANGE
	return part


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material

class_name PirateDecor
extends Node3D
## Scenery of the pirate island (first world, 30/11): a beach and a turquoise
## sea beyond the outer wall, a smoking volcano far off. Display only: no
## collision, no physics body, every position from the centre line and the
## piece's index alone (never the race's random numbers), so races are
## unchanged (scripts\empreinte-courses.cmd).

## Width of the sand beach beyond the outer wall (m).
const BEACH_WIDTH: float = 16.0
## How far out the sea strips reach from the shore (m), past the ground's edge.
const SEA_REACH: float = 420.0
## Gap kept between the outer wall and the beach (m).
const WALL_GAP: float = 1.5
## Step between shore samples along the loop (m).
const SHORE_STEP: float = 4.0
## Sea surface height above the grass (m): strips are drawn on top of it.
const SEA_LIFT: float = 0.02
const BEACH_LIFT: float = 0.035

const BEACH_COLOR := Color(0.9, 0.8, 0.6)
const SHALLOW_COLOR := Color(0.36, 0.9, 0.86)
const DEEP_COLOR := Color(0.07, 0.56, 0.74)
const FOAM_COLOR := Color(0.95, 0.99, 1.0)

const VOLCANO_ROCK := Color(0.36, 0.27, 0.25)
const VOLCANO_GREEN := Color(0.32, 0.58, 0.26)
const LAVA_COLOR := Color(1.0, 0.42, 0.08)
const SMOKE_COLOR := Color(0.62, 0.6, 0.6)
## Distance of the volcano from the middle of the circuit (m), its height and
## base radius (m).
const VOLCANO_DISTANCE: float = 950.0
const VOLCANO_HEIGHT: float = 190.0
const VOLCANO_RADIUS: float = 230.0
const SMOKE_PUFFS: int = 7
const SMOKE_RISE: float = 60.0
const SMOKE_PERIOD: float = 9.0

const WATER_SHADER: Shader = preload("res://decor/pirates/pirate_water.gdshader")

## The smoke puffs, rising and growing in a loop.
var _puffs: Array[MeshInstance3D] = []
var _crater_top: Vector3 = Vector3.ZERO
var _time: float = 0.0


## Builds the scenery of `track` (already built).
static func build(track: Track) -> PirateDecor:
	var decor := PirateDecor.new()
	decor.name = "Decor"
	decor._populate(track)
	return decor


func _populate(track: Track) -> void:
	_add_shore(track)
	_add_open_sea(track)
	_add_volcano(track)
	add_child(PirateRoadside.build(track))
	add_child(PirateProps.build(track))


## Beach then sea, in strips going straight out from the outer wall, wherever
## that strip crosses no road; the shore follows the circuit.
func _add_shore(track: Track) -> void:
	var path := track.path
	var outside := signf(track.wall_offsets().y)
	var reach := absf(track.wall_offsets().y)
	var start := reach + WALL_GAP
	var beach := SurfaceTool.new()
	beach.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sea := SurfaceTool.new()
	sea.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous: Transform3D
	var previous_open := false
	var distance := 0.0
	var count := int(ceil(path.total_length / SHORE_STEP))
	for i: int in count + 1:
		distance = minf(float(i) * SHORE_STEP, path.total_length)
		var frame := _flat_frame(path.frame_at(fposmod(distance, path.total_length)))
		var open := _open_sea(track, frame, outside, start, reach)
		if open and previous_open:
			var along_a := float(i - 1) * SHORE_STEP
			var along_b := distance
			_strip(beach, previous, frame, outside, start, start + BEACH_WIDTH, start, along_a, along_b,
					BEACH_LIFT)
			_strip(sea, previous, frame, outside, start + BEACH_WIDTH, start + BEACH_WIDTH + SEA_REACH,
					start + BEACH_WIDTH, along_a, along_b, SEA_LIFT)
		previous = frame
		previous_open = open
	var sand := StandardMaterial3D.new()
	sand.albedo_color = BEACH_COLOR
	sand.roughness = 1.0
	sand.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(_instance(beach.commit(), sand, "Plage"))
	add_child(_instance(sea.commit(), _water_material(), "Mer"))


## True when the strip out of `frame` toward `outside` crosses no road.
func _open_sea(track: Track, frame: Transform3D, outside: float, start: float, reach: float) -> bool:
	var step := 12.0
	var out := reach + CartoonDecor.CLEARANCE + 0.5
	while out < start + BEACH_WIDTH + 120.0:
		var spot := frame.origin + frame.basis.x * outside * out
		if not CartoonDecor._clear_of_roads(track, spot, reach):
			return false
		out += step
	return true


## Quad strip from offset `from` to `to` beyond the centre line, between two
## frames. UV.x is the distance from the shore (m), UV.y along the loop (m).
func _strip(tool: SurfaceTool, a: Transform3D, b: Transform3D, outside: float, from: float,
		to: float, shore: float, along_a: float, along_b: float, lift: float) -> void:
	var up := Vector3.UP * (Track.GROUND_Y + lift)
	var a_in := _flat(a.origin + a.basis.x * outside * from) + up
	var a_out := _flat(a.origin + a.basis.x * outside * to) + up
	var b_in := _flat(b.origin + b.basis.x * outside * from) + up
	var b_out := _flat(b.origin + b.basis.x * outside * to) + up
	var near := from - shore
	var far := to - shore
	var corners: Array[Vector3] = [a_in, b_in, b_out, a_in, b_out, a_out]
	var uvs: Array[Vector2] = [Vector2(near, along_a), Vector2(near, along_b), Vector2(far, along_b),
			Vector2(near, along_a), Vector2(far, along_b), Vector2(far, along_a)]
	# Faces up (clockwise seen from above) whichever way the loop turns.
	var normal := (b_in - a_in).cross(a_out - a_in)
	var order: Array[int] = [0, 1, 2, 3, 4, 5]
	if normal.y > 0.0:
		order = [0, 2, 1, 3, 5, 4]
	for index: int in order:
		tool.set_normal(Vector3.UP)
		tool.set_uv(uvs[index])
		tool.add_vertex(corners[index])


## Deep sea all around, under the island's ground, out to the horizon.
func _add_open_sea(track: Track) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 6000.0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = DEEP_COLOR
	var sea := _instance(plane, material, "Large")
	sea.position = _middle(track) + Vector3.UP * (Track.GROUND_Y - 0.5)
	add_child(sea)


## Cone of dark rock with a green foot, lava running down three flanks from a
## glowing crater, and smoke rising from it. Far off, ahead of the grid.
func _add_volcano(track: Track) -> void:
	var middle := _middle(track)
	var start := track.path.frame_at(track.definition.start_distance)
	var ahead := _flat(-start.basis.z).normalized()
	var side := _flat(start.basis.x).normalized()
	var spot := middle + (ahead * 0.85 + side * 0.5).normalized() * VOLCANO_DISTANCE
	spot.y = Track.GROUND_Y - 0.5
	var volcano := Node3D.new()
	volcano.name = "Volcan"
	volcano.position = spot
	add_child(volcano)
	var foot := CylinderMesh.new()
	foot.top_radius = VOLCANO_RADIUS * 0.72
	foot.bottom_radius = VOLCANO_RADIUS * 1.15
	foot.height = VOLCANO_HEIGHT * 0.18
	foot.radial_segments = 14
	foot.rings = 1
	volcano.add_child(_far_part(foot, _material(VOLCANO_GREEN), Vector3.UP * foot.height * 0.5))
	var cone := CylinderMesh.new()
	cone.top_radius = VOLCANO_RADIUS * 0.14
	cone.bottom_radius = VOLCANO_RADIUS * 0.8
	cone.height = VOLCANO_HEIGHT
	cone.radial_segments = 14
	cone.rings = 1
	volcano.add_child(_far_part(cone, _material(VOLCANO_ROCK), Vector3.UP * VOLCANO_HEIGHT * 0.5))
	var lava := _glow_material(LAVA_COLOR)
	var crater := CylinderMesh.new()
	crater.top_radius = cone.top_radius * 0.8
	crater.bottom_radius = cone.top_radius * 0.8
	crater.height = 1.0
	crater.radial_segments = 14
	volcano.add_child(_far_part(crater, lava, Vector3.UP * (VOLCANO_HEIGHT + 0.2)))
	# Lava streams: thin boxes lying on the flank, from the rim halfway down.
	var slope := atan2(cone.bottom_radius - cone.top_radius, cone.height)
	var slant := cone.height / cos(slope)
	for k: int in 3:
		var turn := -0.9 + 0.75 * float(k)
		var direction := (-ahead).rotated(Vector3.UP, turn)
		var length := slant * (0.45 + 0.12 * float(k % 2))
		var stream := BoxMesh.new()
		stream.size = Vector3(7.0 - float(k), 1.2, length)
		var from_rim := length * 0.5
		var radius := cone.top_radius + sin(slope) * from_rim
		var height := VOLCANO_HEIGHT - cos(slope) * from_rim + 0.8
		var piece := _far_part(stream, lava, direction * radius + Vector3.UP * height)
		piece.basis = Basis.looking_at(direction * sin(slope) - Vector3.UP * cos(slope), Vector3.UP)
		volcano.add_child(piece)
	_crater_top = spot + Vector3.UP * (VOLCANO_HEIGHT + 4.0)
	var smoke := _material(SMOKE_COLOR)
	for k: int in SMOKE_PUFFS:
		var puff := SphereMesh.new()
		puff.radius = 1.0
		puff.height = 2.0
		puff.radial_segments = 10
		puff.rings = 5
		var part := _far_part(puff, smoke, Vector3.ZERO)
		part.top_level = true
		add_child(part)
		_puffs.append(part)
	_place_smoke()


func _process(delta: float) -> void:
	_time += delta
	_place_smoke()


func _place_smoke() -> void:
	for k: int in _puffs.size():
		var phase := fposmod(_time / SMOKE_PERIOD + float(k) / float(_puffs.size()), 1.0)
		var puff := _puffs[k]
		var drift := Vector3(phase * 22.0, phase * SMOKE_RISE, phase * 8.0)
		puff.position = _crater_top + drift
		puff.scale = Vector3.ONE * lerpf(9.0, 26.0, phase) * (1.0 - smoothstep(0.85, 1.0, phase) * 0.6)


## Middle of the main loop, on the ground.
static func _middle(track: Track) -> Vector3:
	var box := AABB(track.path.frame_at(0.0).origin, Vector3.ZERO)
	for distance: float in track.path.sample_between(0.0, track.path.total_length):
		box = box.expand(track.path.frame_at(distance).origin)
	var middle := box.get_center()
	middle.y = Track.GROUND_Y
	return middle


static func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


## Frame on the ground: level sideways axis, whatever the road's slope or bank.
static func _flat_frame(frame: Transform3D) -> Transform3D:
	var side := _flat(frame.basis.x).normalized()
	return Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), _flat(frame.origin))


func _water_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("shallow", SHALLOW_COLOR)
	material.set_shader_parameter("deep", DEEP_COLOR)
	material.set_shader_parameter("foam", FOAM_COLOR)
	return material


func _instance(mesh: Mesh, material: Material, part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


## A piece of the far scenery: never hidden by distance, casts no shadow.
func _far_part(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


static func _glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material

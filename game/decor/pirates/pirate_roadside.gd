class_name PirateRoadside
extends Node3D
## What follows the road on the pirate island, made by code from the centre
## line: red and white kerbs along every bend, the outer wall dressed as a
## wooden fence (posts and planks), wooden signs with an arrow before the
## tight bends. Display only: no collision, the wall keeps its own body.

## Kerb stripes: length along the road, width beyond its edge (m).
const KERB_STEP: float = 2.0
const KERB_WIDTH: float = 1.1
const KERB_RED := Color(0.86, 0.12, 0.1)
const KERB_WHITE := Color(0.97, 0.95, 0.9)
## Fence posts along the outer wall: spacing and height above the ground (m).
const POST_STEP: float = 3.0
const POST_HEIGHT: float = 1.65
const POST_COLOR := Color(0.36, 0.23, 0.13)
const PLANK_GAP_COLOR := Color(0.3, 0.19, 0.11)
## Bends at most this tight (m) get a sign, this far before them (m).
const SIGN_RADIUS: float = 25.0
const SIGN_AHEAD: float = 22.0
const SIGN_WOOD := Color(0.6, 0.4, 0.22)
const SIGN_PAINT := Color(0.98, 0.84, 0.2)
const VISIBLE_RANGE: float = 160.0


## Builds the roadside of `track` (already built).
static func build(track: Track) -> PirateRoadside:
	var roadside := PirateRoadside.new()
	roadside.name = "BordDeRoute"
	roadside._add_kerbs(track)
	roadside._add_fence(track)
	roadside._add_signs(track)
	return roadside


## Red and white stripes just beyond both edges of the road along each bend.
func _add_kerbs(track: Track) -> void:
	var path := track.path
	var definition := track.definition
	var half := definition.road_width * 0.5
	var red := SurfaceTool.new()
	red.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := SurfaceTool.new()
	white.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in definition.segments.size():
		var segment := definition.segments[index]
		if not segment.is_arc() or path.is_loop(index):
			continue
		var span := path.segment_range(index)
		var stripes := maxi(int(round((span.y - span.x) / KERB_STEP)), 1)
		var step := (span.y - span.x) / float(stripes)
		for k: int in stripes:
			var a := path.frame_at(span.x + step * float(k))
			var b := path.frame_at(span.x + step * float(k + 1))
			var tool := red if k % 2 == 0 else white
			for side: float in [-1.0, 1.0]:
				_band(tool, a, b, side * half, side * (half + KERB_WIDTH), 0.03)
	add_child(_instance(red.commit(), _material(KERB_RED), "BordureRouge"))
	add_child(_instance(white.commit(), _material(KERB_WHITE), "BordureBlanche"))


## Quad lying on the road's plane between offsets `from` and `to` (m, along
## basis.x), from frame `a` to frame `b`, `lift` above it. Faces up.
static func _band(tool: SurfaceTool, a: Transform3D, b: Transform3D, from: float, to: float,
		lift: float) -> void:
	var a_from := a.origin + a.basis.x * from + a.basis.y * lift
	var a_to := a.origin + a.basis.x * to + a.basis.y * lift
	var b_from := b.origin + b.basis.x * from + b.basis.y * lift
	var b_to := b.origin + b.basis.x * to + b.basis.y * lift
	var corners: Array[Vector3] = [a_from, b_from, b_to, a_from, b_to, a_to]
	var normal := (b_from - a_from).cross(a_to - a_from)
	var order: Array[int] = [0, 1, 2, 3, 4, 5]
	if normal.dot(a.basis.y) > 0.0:
		order = [0, 2, 1, 3, 5, 4]
	for index: int in order:
		tool.set_normal(a.basis.y)
		tool.add_vertex(corners[index])


## Posts every few metres on the outer wall and a dark line between its two
## planks, so the plain wall reads as a wooden fence.
func _add_fence(track: Track) -> void:
	var path := track.path
	var offsets := track.wall_offsets()
	var middle := (offsets.x + offsets.y) * 0.5
	var thickness := absf(offsets.y - offsets.x)
	var height := track.definition.wall_height
	var transforms: Array[Transform3D] = []
	var count := int(path.total_length / POST_STEP)
	for k: int in count:
		var frame := path.frame_at(float(k) * POST_STEP)
		if path.is_loop(path.segment_at(float(k) * POST_STEP)):
			continue
		var foot := frame.origin + frame.basis.x * middle
		foot.y = minf(foot.y, frame.origin.y)
		transforms.append(Transform3D(frame.basis, foot + Vector3.UP * POST_HEIGHT * 0.5))
	var post := BoxMesh.new()
	post.size = Vector3(thickness + 0.3, POST_HEIGHT, 0.3)
	add_child(_multi(post, transforms, _material(POST_COLOR), "Poteaux"))
	# A dark line along the road side of the wall, halfway up: two planks.
	var gaps := SurfaceTool.new()
	gaps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := minf(absf(offsets.x), absf(offsets.y)) - 0.02
	var side := signf(offsets.y)
	var steps := int(path.total_length / 4.0)
	for k: int in steps:
		var a := path.frame_at(float(k) * 4.0)
		var b := path.frame_at(minf(float(k + 1) * 4.0, path.total_length))
		if path.is_loop(path.segment_at(float(k) * 4.0)):
			continue
		_upright(gaps, a, b, side * face, height * 0.47, height * 0.55)
	add_child(_instance(gaps.commit(), _material(PLANK_GAP_COLOR), "Planches"))


## Upright quad at offset `at`, between heights `low` and `high` above the
## road, facing the road.
static func _upright(tool: SurfaceTool, a: Transform3D, b: Transform3D, at: float, low: float,
		high: float) -> void:
	var a_low := a.origin + a.basis.x * at + Vector3.UP * low
	var a_high := a.origin + a.basis.x * at + Vector3.UP * high
	var b_low := b.origin + b.basis.x * at + Vector3.UP * low
	var b_high := b.origin + b.basis.x * at + Vector3.UP * high
	var toward := -a.basis.x * signf(at)
	var corners: Array[Vector3] = [a_low, b_low, b_high, a_low, b_high, a_high]
	var normal := (b_low - a_low).cross(a_high - a_low)
	var order: Array[int] = [0, 1, 2, 3, 4, 5]
	if normal.dot(toward) > 0.0:
		order = [0, 2, 1, 3, 5, 4]
	for index: int in order:
		tool.set_normal(toward)
		tool.add_vertex(corners[index])


## A wooden sign beyond the outer wall before each tight bend, facing the
## drivers coming, a yellow arrow pointing the way the road turns.
func _add_signs(track: Track) -> void:
	var path := track.path
	var definition := track.definition
	var outside := signf(track.wall_offsets().y)
	var reach := absf(track.wall_offsets().y)
	for index: int in definition.segments.size():
		var segment := definition.segments[index]
		if not segment.is_arc() or segment.radius > SIGN_RADIUS or path.is_loop(index):
			continue
		var span := path.segment_range(index)
		var at := fposmod(span.x - SIGN_AHEAD, path.total_length)
		var frame := path.frame_at(at)
		var end := path.frame_at(span.y)
		var right := (-end.basis.z).dot(frame.basis.x) > 0.0
		var sign := _sign(right)
		var spot := frame.origin + frame.basis.x * outside * (reach + 2.5)
		spot.y = Track.GROUND_Y
		var level_x := Vector3(frame.basis.x.x, 0.0, frame.basis.x.z).normalized()
		sign.transform = Transform3D(Basis(level_x, Vector3.UP, level_x.cross(Vector3.UP)), spot)
		sign.name = "Panneau%d" % index
		add_child(sign)


## Post and board facing +z, arrow toward +x (`right`) or -x.
func _sign(right: bool) -> Node3D:
	var sign := Node3D.new()
	var wood := _material(SIGN_WOOD)
	var paint := _material(SIGN_PAINT)
	var post := BoxMesh.new()
	post.size = Vector3(0.35, 3.2, 0.35)
	sign.add_child(_part(post, _material(POST_COLOR), Vector3(0.0, 1.6, -0.2)))
	var board := BoxMesh.new()
	board.size = Vector3(3.6, 1.8, 0.25)
	sign.add_child(_part(board, wood, Vector3(0.0, 3.0, 0.0)))
	var way := 1.0 if right else -1.0
	var shaft := BoxMesh.new()
	shaft.size = Vector3(1.6, 0.42, 0.1)
	sign.add_child(_part(shaft, paint, Vector3(-0.35 * way, 3.0, 0.17)))
	var head := PrismMesh.new()
	head.size = Vector3(1.1, 1.0, 0.1)
	var tip := _part(head, paint, Vector3(0.75 * way, 3.0, 0.17))
	tip.rotation.z = -PI * 0.5 * way
	sign.add_child(tip)
	return sign


func _multi(mesh: Mesh, transforms: Array[Transform3D], material: Material,
		part_name: String) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for k: int in transforms.size():
		multi.set_instance_transform(k, transforms[k])
	var instance := MultiMeshInstance3D.new()
	instance.name = part_name
	instance.multimesh = multi
	instance.material_override = material
	instance.visibility_range_end = VISIBLE_RANGE
	return instance


func _instance(mesh: Mesh, material: Material, part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


func _part(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.visibility_range_end = VISIBLE_RANGE
	return part


## Plain colour, shaded in two tones like the cartoon style does (the multi
## meshes are not restyled by it).
static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return material

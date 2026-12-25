class_name Track
extends Node3D
## Builds a circuit from its TrackDef (docs §5.1): one collision body per kind
## of ground, a wall along the outside of the loop, jump ramps, and simple
## grey-block visuals. Everything derives from the centre line (TrackPath),
## which will also give bots their line and the race its progress (step 2).
##
## Heights: the ground is grass at y = GROUND_Y; the road lies at y = 0 or
## above it, following the centre line's climbs and leans; the shortcut just
## below the road so that the road wins where they overlap. The inside of the
## loop is open grass: cutting across it is allowed, only slower; a piece
## may put its grass on the other side, or walls on both sides
## (TrackSegment.grass_side), as a figure of eight needs. Where the road
## rises above the ground it stands on an embankment: grass shoulder in the
## road's plane out to the wall, a sheer side toward the grass. Where it
## passes over itself it stands on a bridge (TrackSegment.bridge): walls on
## both sides, on a deck DECK_THICKNESS deep, nothing down to the ground.
## A fork's branch (TrackBranch) is built like the loop, with its own walls
## and embankments, its road just under the main road where they overlap.
## A piece driven back over another (TrackSegment.retrace) gets nothing: it
## runs on that one's road, between its walls.
## Road that holds (TrackSegment.stick, and every loop): its road and
## shoulders are bodies that hold karts (TrackSurface.sticky); rails stand
## on the road's plane along its walled sides, instead of walls down to the
## ground, a deck behind it, and no embankment. A loop is a band of its
## cylinder, its edges along the axis (TrackPath.loop_across()), rails on
## both sides; flat wedges of road fill the gaps between its slanting ends
## and the level pieces either side.

const ROAD: SurfaceDef = preload("res://tracks/surfaces/route.tres")
const GRASS: SurfaceDef = preload("res://tracks/surfaces/herbe.tres")
const SHORTCUT_Y: float = -0.01
## The road of a fork's branch, under the main road where they overlap.
const BRANCH_Y: float = -0.01
const GROUND_Y: float = -0.02
## Grass around the circuit, beyond its outermost wall.
const GROUND_MARGIN: float = 150.0
## Road edges lower than this above the ground need no embankment.
const EMBANKMENT_MIN_HEIGHT: float = 0.05
## Of a bridge, under the road's plane.
const DECK_THICKNESS: float = 1.0

const ROAD_COLORS: Array[Color] = [Color(0.36, 0.37, 0.39), Color(0.30, 0.31, 0.33)]
const GRASS_COLORS: Array[Color] = [Color(0.33, 0.48, 0.30), Color(0.30, 0.44, 0.27)]
const SAND_COLORS: Array[Color] = [Color(0.78, 0.68, 0.47), Color(0.72, 0.62, 0.42)]
const WALL_COLOR := Color(0.78, 0.78, 0.8)
const RAMP_COLOR := Color(0.95, 0.55, 0.15)
const LINE_COLOR := Color(0.95, 0.95, 0.95)


## Triangles of one body, wound to face a given way, with their normals for
## the visual mesh.
class Faces:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()

	func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
		add_triangle(a, b, c, normal)
		add_triangle(a, c, d, normal)

	## Front face toward `normal`: karts' ground rays ignore back faces.
	func add_triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
		vertices.append(a)
		if Plane(a, b, c).normal.dot(normal) >= 0.0:
			vertices.append(b)
			vertices.append(c)
		else:
			vertices.append(c)
			vertices.append(b)
		for i: int in 3:
			normals.append(normal)


@export var definition: TrackDef

var path: TrackPath
var _source_definition: TrackDef
var _generated: Array[Node] = []
## Per obstacle of the definition (TrackObstacle), where its pivot hangs:
## origin on the pivot, x across the road (level), y up.
var obstacle_pivots: Array[Transform3D] = []
var _pendulums: Array[Node3D] = []


func _ready() -> void:
	if definition != null and path == null:
		build()


## The saved circuit resource, including when a race uses its portal layout.
func source_definition() -> TrackDef:
	return _source_definition if _source_definition != null else definition


func apply_portal_layout(enabled: bool) -> bool:
	var original := source_definition()
	var selected := original.for_portal() if enabled else original
	if selected == definition:
		return false
	_source_definition = original
	for child: Node in _generated:
		child.free()
	_generated.clear()
	obstacle_pivots.clear()
	_pendulums.clear()
	definition = selected
	build()
	return true


## Creates every body and mesh, from _ready() or after a layout change.
func build() -> void:
	var first_child := get_child_count()
	path = TrackPath.of(definition)
	var grounds: Dictionary[SurfaceDef, Faces] = {}
	# Road that holds, one body per kind of ground too.
	var held: Dictionary[SurfaceDef, Faces] = {}
	_add_road(grounds, held, path, definition.segments, 0.0)
	for k: int in path.branches.size():
		_add_road(grounds, held, path.branches[k], definition.branches[k].segments, BRANCH_Y)
	_add_shortcut(grounds)
	var walls := Faces.new()
	var rails := Faces.new()
	for route: TrackPath in _routes():
		_add_walls(walls, route)
	for route: TrackPath in _routes():
		_add_embankments(grounds, walls, route)
	for route: TrackPath in _routes():
		_add_holding_sides(held, rails, walls, route)
	for surface: SurfaceDef in grounds:
		_add_body(surface.display_name, surface, grounds[surface], _ground_material(surface))
	for surface: SurfaceDef in held:
		_add_body(surface.display_name + " (retient)", surface, held[surface], _ground_material(surface),
				true)
	_add_body("Murs", null, walls, _plain_material(_wall_color()))
	if not rails.vertices.is_empty():
		_add_body("Rails", null, rails, _plain_material(_wall_color()), true)
	_add_ramps()
	_add_ground()
	_add_start_line()
	_add_obstacles()
	for index: int in range(first_child, get_child_count()):
		_generated.append(get_child(index))


## Where kart `slot` starts: on the road surface, facing along the track.
## Slot 0 is pole position, at the front of the left column.
func grid_transform(slot: int) -> Transform3D:
	var columns := definition.grid_columns
	var row := slot / columns
	var column := slot % columns
	var distance := definition.start_distance - definition.grid_front_gap \
			- row * definition.grid_row_spacing - column * definition.grid_stagger
	var frame := path.frame_at(distance)
	var offset := (column - (columns - 1) * 0.5) * definition.grid_column_spacing
	return Transform3D(frame.basis, frame.origin + frame.basis.x * offset)


## Centres of the item boxes, `height` above the road: rows across it at the
## definition's item_rows, item_row_boxes boxes each, evenly spread.
func item_box_positions(height: float) -> PackedVector3Array:
	var positions := PackedVector3Array()
	var count := definition.item_row_boxes
	for distance: float in definition.item_rows:
		var frame := path.frame_at(distance)
		for k: int in count:
			var offset := (k - (count - 1) * 0.5) * definition.item_box_spacing
			positions.append(frame.origin + frame.basis.x * offset + frame.basis.y * height)
	return positions


## Family of each box of item_box_positions() (ItemDef.Family), -1 for a
## mystery box.
func item_box_families() -> PackedInt32Array:
	var families := PackedInt32Array()
	for row: int in definition.item_rows.size():
		for k: int in definition.item_row_boxes:
			families.append(definition.box_family(row, k))
	return families


## Shows every obstacle where it is at race tick `tick` (RaceManager.step
## calls it before it works out the hits of that tick).
func show_obstacles(tick: int) -> void:
	for i: int in _pendulums.size():
		var obstacle := definition.obstacles[i]
		var pivot := obstacle_pivots[i]
		_pendulums[i].transform = Transform3D(pivot.basis * Basis(Vector3.BACK, obstacle.angle_at(tick)),
				pivot.origin)


## Where the ball of obstacle `index` is shown now (its centre), as
## show_obstacles() last placed it: the cameras keep out of it.
func ball_centre(index: int) -> Vector3:
	return global_transform * _pendulums[index].transform \
			* Vector3(0.0, -definition.obstacles[index].chain_length, 0.0)


## Offsets of the wall's faces from the centre line, signed (+ right).
func wall_offsets() -> Vector2:
	var outside := -path.inside_side()
	var inner := definition.road_width * 0.5 + definition.shoulder_width
	return Vector2(inner, inner + definition.wall_thickness) * outside


## Cross-section of a wall or rail, also used by the plan. Next to a loop,
## ease the level barrier into the angled cut: one side extends and the
## other is trimmed, so neither a gap nor an overlap is left at the joint.
func barrier_across(route: TrackPath, segment: int, distance: float, frame: Transform3D) -> Vector3:
	if route.is_loop(segment):
		return route.loop_across(segment)
	var across := frame.basis.x
	var count := route.segment_count()
	for step: int in [-1, 1]:
		var neighbor := segment + step
		if route == path:
			neighbor = posmod(neighbor, count)
		if neighbor < 0 or neighbor >= count or not route.is_loop(neighbor):
			continue
		var span := route.segment_range(segment)
		var joint := float(span.x if step < 0 else span.y)
		if is_equal_approx(distance, joint):
			return route.loop_across(neighbor)
		var square := route.frame_at(joint).basis.x
		var slant := route.loop_across(neighbor) - square
		# Spread the change across twice the shift of the outermost edge.
		var reach := 2.0 * absf(wall_offsets().y) * slant.length()
		if reach > 0.0:
			across += slant * maxf(0.0, 1.0 - absf(distance - joint) / reach)
	return across


# --- Collision and visuals ---------------------------------------------------

## The loop, then each fork's branch.
func _routes() -> Array[TrackPath]:
	var routes: Array[TrackPath] = [path]
	routes.append_array(path.branches)
	return routes


## The segments `route` is made of.
func _segments_of(route: TrackPath) -> Array[TrackSegment]:
	var k := path.branches.find(route)
	return definition.segments if k < 0 else definition.branches[k].segments


## Road along `route` made of `segments`, `y` above its centre line, its
## patches (TrackPatch) cut out of it: cut across at both ends of each, every
## stretch is laid in bands from left to right. Road that holds goes to
## `held`.
func _add_road(all_grounds: Dictionary[SurfaceDef, Faces], held: Dictionary[SurfaceDef, Faces],
		route: TrackPath, segments: Array[TrackSegment], y: float) -> void:
	var half := definition.road_width * 0.5
	for i: int in segments.size():
		var span := route.segment_range(i)
		if span.y <= span.x or segments[i].is_retrace():
			continue
		var surface := segments[i].surface if segments[i].surface != null else ROAD
		var grounds := held if route.holds(i) else all_grounds
		if route.is_loop(i):
			assert(segments[i].patches.is_empty() and segments[i].ramp_height == 0.0,
					"neither patches nor a ramp on a loop")
			_add_ribbon(_faces(held, surface), route, route.sample_between(span.x, span.y), -half, half, y,
					route.loop_across(i))
			_add_loop_joints(held, route, i, surface)
			continue
		var cuts := PackedFloat64Array([span.x, span.y])
		for patch: TrackPatch in segments[i].patches:
			cuts.append(span.x + patch.start)
			cuts.append(span.x + patch.start + patch.length)
		cuts.sort()
		for k: int in range(1, cuts.size()):
			if cuts[k] <= cuts[k - 1]:
				continue
			var samples := route.sample_between(cuts[k - 1], cuts[k])
			var edge := -half
			for patch: TrackPatch in patches_across(segments[i], (cuts[k - 1] + cuts[k]) * 0.5 - span.x):
				if patch.left > edge:
					_add_ribbon(_faces(grounds, surface), route, samples, edge, patch.left, y)
				var ground := patch.surface if patch.surface != null else ROAD
				_add_ribbon(_faces(grounds, ground), route, samples, patch.left, patch.right, y)
				edge = patch.right
			if edge < half:
				_add_ribbon(_faces(grounds, surface), route, samples, edge, half, y)


## The patches of `segment` that `local` metres into it crosses, from left
## to right.
static func patches_across(segment: TrackSegment, local: float) -> Array[TrackPatch]:
	var found: Array[TrackPatch] = []
	for patch: TrackPatch in segment.patches:
		if local > patch.start and local < patch.start + patch.length:
			found.append(patch)
	found.sort_custom(func(a: TrackPatch, b: TrackPatch) -> bool: return a.left < b.left)
	return found


## Corners of `patch`, on segment `index` of `route`, around its outline:
## down its left edge, back up its right edge. For the track plan.
func patch_outline(route: TrackPath, index: int, patch: TrackPatch) -> PackedVector3Array:
	var from := route.segment_range(index).x + patch.start
	var samples := route.sample_between(from, from + patch.length)
	var outline := PackedVector3Array()
	for distance: float in samples:
		var frame := route.frame_at(distance)
		outline.append(frame.origin + frame.basis.x * patch.left)
	for k: int in range(samples.size() - 1, -1, -1):
		var frame := route.frame_at(samples[k])
		outline.append(frame.origin + frame.basis.x * patch.right)
	return outline


static func _faces(grounds: Dictionary[SurfaceDef, Faces], surface: SurfaceDef) -> Faces:
	if not grounds.has(surface):
		grounds[surface] = Faces.new()
	return grounds[surface]


func _add_shortcut(grounds: Dictionary[SurfaceDef, Faces]) -> void:
	if not definition.has_shortcut():
		return
	var surface := definition.shortcut_surface if definition.shortcut_surface != null else ROAD
	if not grounds.has(surface):
		grounds[surface] = Faces.new()
	var from := path.frame_at(definition.shortcut_from).origin + Vector3.UP * SHORTCUT_Y
	var to := path.frame_at(definition.shortcut_to).origin + Vector3.UP * SHORTCUT_Y
	var side := (to - from).normalized().cross(Vector3.UP) * definition.shortcut_width * 0.5
	grounds[surface].add_quad(from - side, from + side, to + side, to - side, Vector3.UP)


## Band in the road's plane between two signed offsets from the centre line
## of `route`, `y` above it; the offsets along `across` when given (a loop:
## TrackPath.loop_across()), else along each frame's x.
func _add_ribbon(faces: Faces, route: TrackPath, samples: PackedFloat64Array, left: float,
		right: float, y: float, across: Vector3 = Vector3.ZERO) -> void:
	var previous := route.frame_at(samples[0])
	for i: int in range(1, samples.size()):
		var current := route.frame_at(samples[i])
		var a_x := previous.basis.x if across == Vector3.ZERO else across
		var b_x := current.basis.x if across == Vector3.ZERO else across
		var normal := (previous.basis.y + current.basis.y).normalized()
		# Split twisting strips across their width so a wide warped quad
		# does not fold along one steep diagonal kink down the middle.
		var bands := 8 if (across == Vector3.ZERO \
				and previous.basis.y.distance_squared_to(current.basis.y) > 1e-8) else 1
		for band: int in bands:
			var l := lerpf(left, right, float(band) / bands)
			var r := lerpf(left, right, float(band + 1) / bands)
			faces.add_quad(previous.origin + a_x * l + previous.basis.y * y,
					previous.origin + a_x * r + previous.basis.y * y,
					current.origin + b_x * r + current.basis.y * y,
					current.origin + b_x * l + current.basis.y * y,
					normal)
		previous = current


## At both ends of loop `index` of `route`: its road and shoulders end along
## the axis, slanting across the level piece beside, whose road ends square.
## Where that leaves a gap, a flat wedge of road (and of shoulder) fills it;
## on the other side the loop's road starts over the piece's, rising off it.
func _add_loop_joints(held: Dictionary[SurfaceDef, Faces], route: TrackPath, index: int,
		surface: SurfaceDef) -> void:
	var half := definition.road_width * 0.5
	var shoulder := absf(wall_offsets().x)
	var span := route.segment_range(index)
	var slant := route.loop_across(index)
	for end: int in 2:
		var joint := route.frame_at(span.x if end == 0 else span.y)
		# The way out of the level piece, into the loop.
		var out_of_level := -joint.basis.z if end == 0 else joint.basis.z
		var c := joint.origin
		for side: float in [-1.0, 1.0]:
			if (slant - joint.basis.x).dot(out_of_level) * side <= 0.0:
				continue
			_faces(held, surface).add_triangle(c, c + joint.basis.x * side * half, c + slant * side * half,
					Vector3.UP)
			_faces(held, GRASS).add_quad(c + joint.basis.x * side * half, c + joint.basis.x * side * shoulder,
					c + slant * side * shoulder, c + slant * side * half, Vector3.UP)


## A wall along every piece on its walled side (the outside of the loop by
## default, TrackSegment.grass_side), standing on the road's plane carried
## out to it and reaching down to the ground, or to the deck's underside on
## a bridge: inner face, top, outer face. Along `route`, added to `faces`.
func _add_walls(faces: Faces, route: TrackPath) -> void:
	var inner := absf(wall_offsets().x)
	var outer := absf(wall_offsets().y)
	var top := Vector3.UP * definition.wall_height
	var samples := route.sample_between(0.0, route.total_length)
	var previous := route.frame_at(samples[0])
	for k: int in range(1, samples.size()):
		var current := route.frame_at(samples[k])
		var segment := route.segment_at((samples[k - 1] + samples[k]) * 0.5)
		var bridge := route.is_bridge(segment)
		if route.is_retrace(segment) or route.holds(segment):
			previous = current
			continue
		var a_x := barrier_across(route, segment, samples[k - 1], previous)
		var b_x := barrier_across(route, segment, samples[k], current)
		for side: float in _wall_sides(route, segment):
			var a_in := previous.origin + a_x * (side * inner)
			var b_in := current.origin + b_x * (side * inner)
			var a_out := previous.origin + a_x * (side * outer)
			var b_out := current.origin + b_x * (side * outer)
			var facing_road := -_flat(previous.basis.x + current.basis.x).normalized() * side
			faces.add_quad(_foot(a_in, bridge), _foot(b_in, bridge), b_in + top, a_in + top,
					facing_road)
			faces.add_quad(a_in + top, b_in + top, b_out + top, a_out + top, Vector3.UP)
			faces.add_quad(_foot(a_out, bridge), _foot(b_out, bridge), b_out + top, a_out + top,
					-facing_road)
		previous = current


## Where the road stands above the ground: a grass shoulder in its plane
## out to each wall, and a sheer side from its edge down to the ground
## toward the open grass. A bridge has shoulders on both sides whatever its
## height, and a deck underneath. Along `route`.
func _add_embankments(grounds: Dictionary[SurfaceDef, Faces], walls: Faces,
		route: TrackPath) -> void:
	var half := definition.road_width * 0.5
	var shoulder := absf(wall_offsets().x)
	var outer := absf(wall_offsets().y)
	var samples := route.sample_between(0.0, route.total_length)
	var previous := route.frame_at(samples[0])
	for k: int in range(1, samples.size()):
		var current := route.frame_at(samples[k])
		var segment := route.segment_at((samples[k - 1] + samples[k]) * 0.5)
		if route.is_retrace(segment) or route.holds(segment):
			previous = current
			continue
		var inside := route.segment_inside_side(segment)
		var bridge := route.is_bridge(segment)
		var normal := (previous.basis.y + current.basis.y).normalized()
		for side: float in _wall_sides(route, segment):
			var a_edge := previous.origin + previous.basis.x * (side * half)
			var b_edge := current.origin + current.basis.x * (side * half)
			var a_wall := previous.origin + previous.basis.x * (side * shoulder)
			var b_wall := current.origin + current.basis.x * (side * shoulder)
			if bridge or _raised(a_edge, b_edge) or _raised(a_wall, b_wall):
				if not grounds.has(GRASS):
					grounds[GRASS] = Faces.new()
				grounds[GRASS].add_quad(a_edge, a_wall, b_wall, b_edge, normal)
		if inside != 0.0:
			var a_inner := previous.origin + previous.basis.x * inside * half
			var b_inner := current.origin + current.basis.x * inside * half
			if _raised(a_inner, b_inner):
				walls.add_quad(_foot(a_inner), _foot(b_inner), b_inner, a_inner,
						_flat(previous.basis.x + current.basis.x).normalized() * inside)
		if bridge:
			walls.add_quad(_foot(previous.origin - previous.basis.x * outer, true),
					_foot(previous.origin + previous.basis.x * outer, true),
					_foot(current.origin + current.basis.x * outer, true),
					_foot(current.origin - current.basis.x * outer, true), -normal)
		previous = current


## Along road that holds (TrackSegment.stick, loops), on each walled side
## (both on a loop, which has no open grass): a shoulder in the road's plane
## that holds too, into `held`, and a rail standing on that plane, into
## `rails`; behind the road, a deck DECK_THICKNESS deep, closed on the open
## sides, into `walls`.
func _add_holding_sides(held: Dictionary[SurfaceDef, Faces], rails: Faces, walls: Faces,
		route: TrackPath) -> void:
	var half := definition.road_width * 0.5
	var inner := absf(wall_offsets().x)
	var outer := absf(wall_offsets().y)
	var samples := route.sample_between(0.0, route.total_length)
	var previous := route.frame_at(samples[0])
	for k: int in range(1, samples.size()):
		var current := route.frame_at(samples[k])
		var segment := route.segment_at((samples[k - 1] + samples[k]) * 0.5)
		if route.is_retrace(segment) or not route.holds(segment):
			previous = current
			continue
		var loop := route.is_loop(segment)
		var a_x := route.loop_across(segment) if loop else previous.basis.x
		var b_x := route.loop_across(segment) if loop else current.basis.x
		var a_rail := barrier_across(route, segment, samples[k - 1], previous)
		var b_rail := barrier_across(route, segment, samples[k], current)
		var a := previous.origin
		var b := current.origin
		var normal := (previous.basis.y + current.basis.y).normalized()
		var a_top := previous.basis.y * definition.wall_height
		var b_top := current.basis.y * definition.wall_height
		var a_deep := -previous.basis.y * DECK_THICKNESS
		var b_deep := -current.basis.y * DECK_THICKNESS
		var sides := _wall_sides(route, segment)
		for side: float in [-1.0, 1.0]:
			var outward := (a_x + b_x).normalized() * side
			if not sides.has(side):
				walls.add_quad(a + a_x * side * half, b + b_x * side * half, b + b_x * side * half + b_deep,
						a + a_x * side * half + a_deep, outward)
				continue
			_faces(held, GRASS).add_quad(a + a_x * side * half, a + a_x * side * inner,
					b + b_x * side * inner, b + b_x * side * half, normal)
			var a_in := a + a_rail * side * inner
			var b_in := b + b_rail * side * inner
			var a_out := a + a_rail * side * outer
			var b_out := b + b_rail * side * outer
			rails.add_quad(a_in, b_in, b_in + b_top, a_in + a_top, -outward)
			rails.add_quad(a_in + a_top, b_in + b_top, b_out + b_top, a_out + a_top, normal)
			rails.add_quad(a_out + a_deep, b_out + b_deep, b_out + b_top, a_out + a_top, outward)
		var a_left := a_rail * outer if sides.has(-1.0) else a_x * half
		var b_left := b_rail * outer if sides.has(-1.0) else b_x * half
		var a_right := a_rail * outer if sides.has(1.0) else a_x * half
		var b_right := b_rail * outer if sides.has(1.0) else b_x * half
		walls.add_quad(a - a_left + a_deep, a + a_right + a_deep, b + b_right + b_deep,
				b - b_left + b_deep, -normal)
		previous = current


## Sides of segment `index` of `route` that have a wall: -1 left, +1 right.
func _wall_sides(route: TrackPath, index: int) -> Array[float]:
	var inside := route.segment_inside_side(index)
	if inside == 0.0:
		return [-1.0, 1.0]
	return [-inside]


func _raised(a: Vector3, b: Vector3) -> bool:
	return maxf(a.y, b.y) > EMBANKMENT_MIN_HEIGHT


## Point on the ground straight under `point`, or under the deck of a
## bridge.
static func _foot(point: Vector3, bridge: bool = false) -> Vector3:
	if bridge:
		return point + Vector3.DOWN * DECK_THICKNESS
	return point + Vector3.UP * (GROUND_Y - point.y)


static func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


## Wedges across the road, centred on their straight: they climb in the
## direction of travel and end in a sheer drop.
func _add_ramps() -> void:
	var body := TrackSurface.new()
	body.name = "Rampes"
	var faces := Faces.new()
	var half := definition.road_width * 0.5
	for route: TrackPath in _routes():
		var segments := _segments_of(route)
		for i: int in segments.size():
			if segments[i].ramp_height > 0.0 and not segments[i].is_arc() and not segments[i].is_retrace() \
					and not segments[i].is_loop():
				_add_ramp(body, faces, route, i, segments[i], half)
	if body.get_child_count() == 0:
		body.free()
		return
	body.add_child(_mesh_instance(faces, _plain_material(definition.ramp_color if definition.ramp_color.a > 0.0 else RAMP_COLOR)))
	add_child(body)


## The ramp of segment `segment`, number `i` of `route`.
func _add_ramp(body: TrackSurface, faces: Faces, route: TrackPath, i: int,
		segment: TrackSegment, half: float) -> void:
	var span := route.segment_range(i)
	var middle := (span.x + span.y) * 0.5
	var front := route.frame_at(middle - segment.ramp_length * 0.5)
	var back := route.frame_at(middle + segment.ramp_length * 0.5)
	var rise := front.basis.y * segment.ramp_height
	var front_left := front.origin - front.basis.x * half
	var front_right := front.origin + front.basis.x * half
	var back_left := back.origin - back.basis.x * half
	var back_right := back.origin + back.basis.x * half
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([front_left, front_right, back_left, back_right,
			back_left + rise, back_right + rise])
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var slope_normal := (back_right + rise - front_right).cross(front.basis.x).normalized()
	if slope_normal.y < 0.0:
		slope_normal = -slope_normal
	faces.add_quad(front_left, front_right, back_right + rise, back_left + rise, slope_normal)
	faces.add_quad(back_left, back_right, back_right + rise, back_left + rise, -back.basis.z)
	faces.add_triangle(front_left, back_left, back_left + rise, -front.basis.x)
	faces.add_triangle(front_right, back_right, back_right + rise, front.basis.x)


## Grass everywhere under the circuit, reaching well beyond its wall.
func _add_ground() -> void:
	var bounds := AABB(path.frame_at(0.0).origin, Vector3.ZERO)
	var reach := absf(wall_offsets().y)
	for route: TrackPath in _routes():
		for distance: float in route.sample_between(0.0, route.total_length):
			var frame := route.frame_at(distance)
			bounds = bounds.expand(frame.origin - frame.basis.x * reach)
			bounds = bounds.expand(frame.origin + frame.basis.x * reach)
	var size := Vector2(bounds.size.x, bounds.size.z) + Vector2.ONE * GROUND_MARGIN * 2.0
	var center := bounds.get_center()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 2.0, size.y)
	var collision := CollisionShape3D.new()
	collision.shape = box
	var body := TrackSurface.new()
	body.name = "Sol"
	body.surface = GRASS
	body.position = Vector3(center.x, GROUND_Y - 1.0, center.z)
	body.add_child(collision)
	var plane := PlaneMesh.new()
	plane.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = plane
	visual.position = Vector3.UP
	visual.material_override = _ground_material(GRASS)
	body.add_child(visual)
	add_child(body)


## White stripe across the road, visual only.
func _add_start_line() -> void:
	var faces := Faces.new()
	var half := definition.road_width * 0.5
	var start := definition.start_distance
	_add_ribbon(faces, path, PackedFloat64Array([start - 0.5, start + 0.5]), -half, half, 0.01)
	var line := _mesh_instance(faces, _plain_material(LINE_COLOR))
	line.name = "LigneDepart"
	add_child(line)


## Pendulums: a gantry across the road, standing on the ground beyond the
## walls (seen only: karts never reach it), and the chain with its ball,
## moved by show_obstacles(). Nothing here collides: ObstacleContacts works
## out the hits.
func _add_obstacles() -> void:
	var gantry_material := _plain_material(Color(0.42, 0.44, 0.48))
	var ball_material := _plain_material(Color(0.75, 0.16, 0.12))
	var reach := definition.road_width * 0.5 + definition.shoulder_width + definition.wall_thickness + 1.5
	for i: int in definition.obstacles.size():
		var obstacle := definition.obstacles[i]
		var frame := path.frame_at(obstacle.distance)
		var across := Vector3(frame.basis.x.x, 0.0, frame.basis.x.z).normalized()
		var pivot := Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)),
				frame.origin + Vector3.UP * obstacle.pivot_height)
		obstacle_pivots.append(pivot)

		var gantry := Node3D.new()
		gantry.name = "Portique %d" % i
		gantry.transform = pivot
		for side: float in [-1.0, 1.0]:
			var foot := _foot(pivot.origin + across * side * reach)
			var post := _box(Vector3(0.8, pivot.origin.y - foot.y + 0.4, 0.8), gantry_material)
			post.position = Vector3(side * reach, (foot.y - pivot.origin.y + 0.4) * 0.5, 0.0)
			gantry.add_child(post)
		var beam := _box(Vector3(reach * 2.0 + 0.8, 0.8, 0.8), gantry_material)
		gantry.add_child(beam)
		add_child(gantry)

		var pendulum := Node3D.new()
		pendulum.name = "Pendule %d" % i
		var chain := _box(Vector3(0.15, obstacle.chain_length, 0.15), gantry_material)
		chain.position = Vector3(0.0, -obstacle.chain_length * 0.5, 0.0)
		pendulum.add_child(chain)
		var ball := MeshInstance3D.new()
		ball.name = "Boule"
		var sphere := SphereMesh.new()
		sphere.radius = obstacle.ball_radius
		sphere.height = obstacle.ball_radius * 2.0
		ball.mesh = sphere
		ball.material_override = ball_material
		ball.position = Vector3(0.0, -obstacle.chain_length, 0.0)
		pendulum.add_child(ball)
		add_child(pendulum)
		_pendulums.append(pendulum)
	show_obstacles(0)


func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	return instance


func _add_body(body_name: String, surface: SurfaceDef, faces: Faces, material: Material,
		sticky: bool = false) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces.vertices)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	var body := TrackSurface.new()
	body.name = body_name
	body.surface = surface
	body.sticky = sticky
	body.add_child(collision)
	body.add_child(_mesh_instance(faces, material))
	add_child(body)


func _mesh_instance(faces: Faces, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _face_mesh(faces)
	instance.material_override = material
	return instance


func _face_mesh(faces: Faces) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = faces.vertices
	arrays[Mesh.ARRAY_NORMAL] = faces.normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _plain_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Ground seen with a 4 m checker laid in world space, so that speed shows.
func _ground_material(surface: SurfaceDef) -> StandardMaterial3D:
	var colors := _look(definition.road_colors, ROAD_COLORS)
	if surface == GRASS:
		colors = _look(definition.grass_colors, GRASS_COLORS)
	elif surface.color.a > 0.0:
		colors = [surface.color, surface.color.darkened(0.12)]
	elif surface.speed_factor < 1.0:
		colors = _look(definition.offroad_colors, SAND_COLORS)
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	image.fill(colors[0])
	image.fill_rect(Rect2i(0, 0, 32, 32), colors[1])
	image.fill_rect(Rect2i(32, 32, 32, 32), colors[1])
	image.generate_mipmaps()
	var material := _plain_material(Color.WHITE)
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / 8.0
	return material


## The circuit's own ground colours [light, dark] when it has them.
static func _look(own: PackedColorArray, plain: Array[Color]) -> Array[Color]:
	if own.size() < 2:
		return plain
	return [own[0], own[1]]


func _wall_color() -> Color:
	return definition.wall_color if definition.wall_color.a > 0.0 else WALL_COLOR

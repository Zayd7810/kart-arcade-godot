extends RefCounted
## Collision geometry for driving tests, built in code. The ground top is at
## y = 0. A kart with yaw 0 points toward -Z, so test courses run toward -Z.

const GRASS: SurfaceDef = preload("res://tracks/surfaces/herbe.tres")
const BOOSTER: SurfaceDef = preload("res://tracks/surfaces/booster.tres")


static func box(parent: Node, size: Vector3, center: Vector3, surface: SurfaceDef = null,
		basis: Basis = Basis.IDENTITY) -> TrackSurface:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := TrackSurface.new()
	body.surface = surface
	body.add_child(collision)
	body.transform = Transform3D(basis, center)
	parent.add_child(body)
	return body


## Flat ground, `size` metres square, centred on `center` (top at center.y).
static func ground(parent: Node, surface: SurfaceDef = null, size: float = 1000.0,
		center: Vector3 = Vector3.ZERO) -> TrackSurface:
	return box(parent, Vector3(size, 2.0, size), center + Vector3.DOWN, surface)


## Strip of ground across x in [-half_width, half_width], from z_from down to
## z_to (z_from > z_to), top at y = 0.
static func strip(parent: Node, z_from: float, z_to: float, surface: SurfaceDef = null,
		half_width: float = 30.0) -> TrackSurface:
	var length := z_from - z_to
	return box(parent, Vector3(half_width * 2.0, 2.0, length),
			Vector3(0.0, -1.0, (z_from + z_to) * 0.5), surface)


## Solid wedge facing +Z: it leaves the ground at z = start_z, climbs toward
## -Z over `run` metres up to `height`, then ends in a sheer drop.
static func ramp(parent: Node, start_z: float, run: float, height: float,
		width: float = 12.0) -> TrackSurface:
	var half := width * 0.5
	var end_z := start_z - run
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-half, 0.0, start_z), Vector3(half, 0.0, start_z),
		Vector3(-half, 0.0, end_z), Vector3(half, 0.0, end_z),
		Vector3(-half, height, end_z), Vector3(half, height, end_z),
	])
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := TrackSurface.new()
	body.add_child(collision)
	parent.add_child(body)
	return body


## Wall along Z, its face at x = face_x looking toward -X.
static func wall_facing_left(parent: Node, face_x: float, z_from: float, z_to: float,
		height: float = 3.0) -> TrackSurface:
	return box(parent, Vector3(1.0, height, absf(z_from - z_to)),
			Vector3(face_x + 0.5, height * 0.5, (z_from + z_to) * 0.5))


## Wall along Z, its face at x = face_x looking toward +X.
static func wall_facing_right(parent: Node, face_x: float, z_from: float, z_to: float,
		height: float = 3.0) -> TrackSurface:
	return box(parent, Vector3(1.0, height, absf(z_from - z_to)),
			Vector3(face_x - 0.5, height * 0.5, (z_from + z_to) * 0.5))


## Wall across the course, its face at z = face_z looking toward +Z (or -Z).
static func wall_across(parent: Node, face_z: float, faces_positive_z: bool = true,
		width: float = 60.0, height: float = 3.0) -> TrackSurface:
	var center_z := face_z - 0.5 if faces_positive_z else face_z + 0.5
	return box(parent, Vector3(width, height, 1.0), Vector3(0.0, height * 0.5, center_z))


## Rolling ground as one trimesh, from z_from down to z_to (z_from > z_to):
## height = amplitude * (1 - cos(2π z / wavelength)) / 2, so it meets flat
## ground at y = 0 when both ends sit on whole wavelengths.
static func waves(parent: Node, z_from: float, z_to: float, amplitude: float,
		wavelength: float, half_width: float = 30.0, cell: float = 0.5) -> TrackSurface:
	var faces := PackedVector3Array()
	var steps := ceili((z_from - z_to) / cell)
	for i: int in steps:
		var z0 := z_from - i * cell
		var z1 := maxf(z0 - cell, z_to)
		var y0 := amplitude * (1.0 - cos(TAU * z0 / wavelength)) * 0.5
		var y1 := amplitude * (1.0 - cos(TAU * z1 / wavelength)) * 0.5
		var a := Vector3(-half_width, y0, z0)
		var b := Vector3(half_width, y0, z0)
		var c := Vector3(half_width, y1, z1)
		var d := Vector3(-half_width, y1, z1)
		_add_facing_up(faces, a, b, c)
		_add_facing_up(faces, a, c, d)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := TrackSurface.new()
	body.add_child(collision)
	parent.add_child(body)
	return body


## Appends a triangle wound so that its front face looks up.
static func _add_facing_up(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	faces.append(a)
	if Plane(a, b, c).normal.y >= 0.0:
		faces.append(b)
		faces.append(c)
	else:
		faces.append(c)
		faces.append(b)


## Road along `frames` (origin on the road surface, x across it, y out of
## it), `width` wide: a ribbon of quads facing their frames' up. With
## `across`, the road's edges lie width / 2 times it away from each frame,
## rather than along its x (a loop: along its axis, so that every quad is
## flat). With
## `sticky`, road that holds (TrackSegment.stick).
static func ribbon(parent: Node, frames: Array[Transform3D], width: float,
		sticky: bool = true, across: Vector3 = Vector3.ZERO) -> TrackSurface:
	var half := width * 0.5
	var faces := PackedVector3Array()
	for i: int in range(1, frames.size()):
		var a := frames[i - 1]
		var b := frames[i]
		var normal := (a.basis.y + b.basis.y).normalized()
		var a_x := a.basis.x if across == Vector3.ZERO else across
		var b_x := b.basis.x if across == Vector3.ZERO else across
		var p0 := a.origin - a_x * half
		var p1 := a.origin + a_x * half
		var p2 := b.origin + b_x * half
		var p3 := b.origin - b_x * half
		_add_facing(faces, p0, p1, p2, normal)
		_add_facing(faces, p0, p2, p3, normal)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := TrackSurface.new()
	body.sticky = sticky
	body.add_child(collision)
	parent.add_child(body)
	return body


## Frames of a loop the way a kart with yaw 0 drives (toward -Z): it leaves
## the ground at (0, 0, entry_z), goes once round a cylinder of `radius` and
## comes back down at (shift, 0, entry_z - shift * tan α), heading toward -Z
## again, beside where it came in. The cylinder's axis is level, turned by α
## (sin α = shift / (2π radius)) from across the way in: the loop is a
## helix of even pitch, the way straight ahead on that cylinder, so a kart
## that does not steer goes round it and out on the lane beside. A frame
## every `step_degrees` of the turn.
static func loop_frames(entry_z: float, radius: float, shift: float,
		step_degrees: float = 2.0) -> Array[Transform3D]:
	var frames: Array[Transform3D] = []
	var tilt := asin(shift / (TAU * radius))
	var axis := loop_axis(radius, shift)
	var round_dir := Vector3(-sin(tilt), 0.0, -cos(tilt))
	var start := Vector3(0.0, 0.0, entry_z)
	var count := ceili(360.0 / step_degrees)
	for k: int in count + 1:
		var angle := TAU * k / count
		var position := start + round_dir * radius * sin(angle) + Vector3.UP * radius * (1.0 - cos(angle)) \
				+ axis * radius * angle * tan(tilt)
		var forward := (round_dir * cos(angle) + Vector3.UP * sin(angle) + axis * tan(tilt)).normalized()
		var up := Vector3.UP * cos(angle) - round_dir * sin(angle)
		var right := forward.cross(up).normalized()
		frames.append(Transform3D(Basis(right, up, -forward), position))
	return frames


## Axis of the cylinder of loop_frames(), level.
static func loop_axis(radius: float, shift: float) -> Vector3:
	var tilt := asin(shift / (TAU * radius))
	return Vector3(cos(tilt), 0.0, -sin(tilt))


## A loop of road that holds (loop_frames), a band of the cylinder (its edges
## along the axis, so that every quad is flat), with flat plain road leading
## to it from z = entry_z + run_up and away from it for run_out metres, on
## ground at y = -0.05.
static func loop_course(parent: Node, entry_z: float, radius: float, width: float,
		shift: float, run_up: float = 150.0, run_out: float = 150.0) -> Array[Transform3D]:
	ground(parent, null, 1000.0, Vector3(0.0, -0.05, 0.0))
	box(parent, Vector3(width, 2.0, run_up), Vector3(0.0, -1.0, entry_z + run_up * 0.5))
	var frames := loop_frames(entry_z, radius, shift)
	var out := frames[frames.size() - 1].origin
	box(parent, Vector3(width, 2.0, run_out), Vector3(out.x, -1.0, out.z - run_out * 0.5))
	var axis := loop_axis(radius, shift)
	# Edges width / 2 away across the way, along the axis.
	ribbon(parent, frames, width, true, axis / axis.dot(frames[0].basis.x))
	return frames


## Appends a triangle wound so that its front face looks along `normal`.
static func _add_facing(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3) -> void:
	faces.append(a)
	if Plane(a, b, c).normal.dot(normal) >= 0.0:
		faces.append(b)
		faces.append(c)
	else:
		faces.append(c)
		faces.append(b)

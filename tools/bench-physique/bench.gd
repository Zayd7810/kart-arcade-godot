extends SceneTree
## Bench comparing GodotPhysics3D and Jolt Physics on what the kart controller
## will use: ground rays, move_and_slide on tiled and trimesh floors, sliding
## along walls, jump landings, query cost, and run-to-run determinism
## (docs/decision-moteur-physique.md). Run everything with comparer.cmd.
## One scenario per process; the engine comes from override.cfg:
##   godot --headless --fixed-fps 60 --path . --script res://bench.gd -- <scenario>
## --fixed-fps makes every frame exactly one 1/60 s tick, run as fast as the
## CPU allows. Each process runs the scenario twice (world rebuilt in between)
## and prints one "RESULT {json}" line.

const DT: float = 1.0 / 60.0
const GRAVITY: float = 9.8
const KART_HALF := Vector3(0.6, 0.25, 0.9)
const SPEED: float = 30.0
const HOVER_CLEARANCE: float = 0.3
const SPRING_K: float = 400.0
const SPRING_C: float = 24.0
const LAYER_WORLD: int = 1
const LAYER_KART: int = 2
const RUNS_PER_PROCESS: int = 2
const SETTLE_TICKS: int = 60
const CORNERS: Array[Vector3] = [
	Vector3(-0.5, 0.0, -0.8), Vector3(0.5, 0.0, -0.8),
	Vector3(-0.5, 0.0, 0.8), Vector3(0.5, 0.0, 0.8),
]

var _scenario: String = ""
var _mode: String = ""
var _ticks_per_run: int = 300
var _world: Node3D = null
var _karts: Array[CharacterBody3D] = []
var _vy: PackedFloat64Array = PackedFloat64Array()
var _heading: PackedFloat64Array = PackedFloat64Array()
var _turn: PackedFloat64Array = PackedFloat64Array()
var _tick: int = 0
var _runs_done: int = 0
var _pending_build: bool = true
var _hasher: HashingContext = null
var _hashes: Array[String] = []
var _stats: Dictionary = {}
var _run_start_usec: int = 0
var _rng := RandomNumberGenerator.new()
var _ray_query: PhysicsRayQueryParameters3D = null
var _probe: Dictionary = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_scenario = args[0] if args.size() > 0 else "hover_mesh"
	if _scenario.begins_with("contact"):
		_mode = "contact"
	elif _scenario == "rays":
		_mode = "rays"
		_ticks_per_run = 30
	elif _scenario.begins_with("idle"):
		_mode = "idle"
		_ticks_per_run = 3600
	else:
		_mode = "hover"
	if _scenario.begins_with("perf"):
		_ticks_per_run = 3600
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = LAYER_WORLD


func _physics_process(_delta: float) -> bool:
	if _pending_build:
		_build_world()
		_pending_build = false
		return false  # let the server register the new bodies first
	if _probe.is_empty():
		_run_probe()
	var t0 := Time.get_ticks_usec()
	if _tick == 0:
		_run_start_usec = t0
	match _mode:
		"contact":
			for i: int in _karts.size():
				_contact_step(i)
		"hover":
			for i: int in _karts.size():
				_hover_step(i)
		"rays":
			_rays_step()
	_stats["update_usec"] += Time.get_ticks_usec() - t0
	for kart: CharacterBody3D in _karts:
		_hasher.update(var_to_bytes(kart.global_transform))
	_tick += 1
	if _tick < _ticks_per_run:
		return false
	_finish_run()
	if _runs_done >= RUNS_PER_PROCESS:
		_report()
		return true
	_world.queue_free()
	_world = null
	_pending_build = true
	return false


# --- World -------------------------------------------------------------------

func _build_world() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	match _scenario:
		"contact_tiles", "hover_tiles":
			_add_tiles(0.04)
		"contact_tiles_m0", "hover_tiles_m0":
			_add_tiles(0.0)
		"contact_mesh", "hover_mesh":
			_add_mesh_ground(Rect2(-12.0, -12.0, 232.0, 52.0), 1.0)
		"wall_mesh":
			_add_box_ground()
			_add_mesh_wall(0.5)
		"wall_boxes":
			_add_box_ground()
			_add_box_wall(0.04)
		"wall_boxes_m0":
			_add_box_ground()
			_add_box_wall(0.0)
		"perf12", "perf24", "rays", "idle_mesh":
			_add_mesh_ground(Rect2(-200.0, -200.0, 400.0, 400.0), 2.0)
		"idle_empty":
			pass
		"jump_tiles":
			_add_platform()
			_add_tiles(0.04)
		"jump_tiles_m0":
			_add_platform()
			_add_tiles(0.0)
		"jump_mesh":
			_add_platform()
			_add_mesh_ground(Rect2(-12.0, -12.0, 232.0, 52.0), 1.0)
		_:
			push_error("unknown scenario " + _scenario)
	_add_probe_triangle()
	_spawn_karts()
	_tick = 0
	_rng.seed = 1234
	_hasher = HashingContext.new()
	_hasher.start(HashingContext.HASH_MD5)
	_stats = {
		"update_usec": 0, "rays": 0, "bad_normals": 0, "snags": 0,
		"airborne": 0, "h_min": INF, "h_max": -INF, "h_sum": 0.0, "h_sq": 0.0,
		"h_n": 0, "wall_contact_tick": -1, "wall_snags": 0, "wall_x_min": INF,
		"misses": 0,
	}


func _add_static(shape: Shape3D, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = pos
	_world.add_child(body)


func _add_tiles(margin: float) -> void:
	for ix: int in range(-3, 55):
		for iz: int in range(-3, 10):
			var box := BoxShape3D.new()
			box.size = Vector3(4.0, 1.0, 4.0)
			box.margin = margin
			_add_static(box, Vector3(ix * 4.0 + 2.0, -0.5, iz * 4.0 + 2.0))


func _push_tri(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		facing: Vector3) -> void:
	faces.append(a)
	if Plane(a, b, c).normal.dot(facing) >= 0.0:
		faces.append(b)
		faces.append(c)
	else:
		faces.append(c)
		faces.append(b)


func _add_mesh_ground(area: Rect2, cell: float) -> void:
	var faces := PackedVector3Array()
	var nx := int(area.size.x / cell)
	var nz := int(area.size.y / cell)
	for ix: int in nx:
		for iz: int in nz:
			var x0 := area.position.x + ix * cell
			var z0 := area.position.y + iz * cell
			var a := Vector3(x0, 0.0, z0)
			var b := Vector3(x0 + cell, 0.0, z0)
			var c := Vector3(x0 + cell, 0.0, z0 + cell)
			var d := Vector3(x0, 0.0, z0 + cell)
			_push_tri(faces, a, b, c, Vector3.UP)
			_push_tri(faces, a, c, d, Vector3.UP)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_add_static(shape, Vector3.ZERO)


## 2.5 m high block the kart drives off at x = 20, to land on the floor at speed.
func _add_platform() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(32.0, 2.5, 40.0)
	_add_static(box, Vector3(4.0, 1.25, 8.0))


func _add_box_ground() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 100.0)
	_add_static(box, Vector3(100.0, -0.5, 0.0))


## Wall face at z = 6, facing -Z (towards the kart).
func _add_mesh_wall(cell: float) -> void:
	var faces := PackedVector3Array()
	var x := -10.0
	while x < 210.0:
		var y := -0.5
		while y < 2.0:
			var a := Vector3(x, y, 6.0)
			var b := Vector3(x + cell, y, 6.0)
			var c := Vector3(x + cell, y + cell, 6.0)
			var d := Vector3(x, y + cell, 6.0)
			_push_tri(faces, a, b, c, Vector3.FORWARD)
			_push_tri(faces, a, c, d, Vector3.FORWARD)
			y += cell
		x += cell
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_add_static(shape, Vector3.ZERO)


func _add_box_wall(margin: float) -> void:
	var x := -10.0
	while x < 210.0:
		var box := BoxShape3D.new()
		box.size = Vector3(2.0, 2.5, 1.0)
		box.margin = margin
		_add_static(box, Vector3(x + 1.0, 0.75, 6.5))
		x += 2.0


## A lone triangle far away, used to tell the engines apart (Jolt returns
## face_index -1 unless enable_ray_cast_face_index is on) and to check that the
## winding helper makes the triangle face up.
func _add_probe_triangle() -> void:
	var faces := PackedVector3Array()
	_push_tri(faces, Vector3(-5000.0, 0.0, -5000.0), Vector3(-4990.0, 0.0, -5000.0),
			Vector3(-5000.0, 0.0, -4990.0), Vector3.UP)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_add_static(shape, Vector3.ZERO)


func _run_probe() -> void:
	var space := root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(-4998.0, 5.0, -4998.0),
			Vector3(-4998.0, -5.0, -4998.0))
	query.hit_back_faces = false
	var hit := space.intersect_ray(query)
	_probe = {
		"front_face_hit": not hit.is_empty(),
		"face_index": hit.get("face_index", -99),
	}


func _yaw_basis(heading: float) -> Basis:
	return Basis(Vector3.UP, -heading - PI / 2.0)


func _spawn_karts() -> void:
	_karts.clear()
	_vy.clear()
	_heading.clear()
	_turn.clear()
	var count := 1
	if _scenario == "perf12":
		count = 12
	elif _scenario == "perf24":
		count = 24
	elif _scenario == "rays" or _scenario.begins_with("idle"):
		count = 0
	for i: int in count:
		var kart := CharacterBody3D.new()
		kart.collision_layer = LAYER_KART
		kart.collision_mask = LAYER_WORLD
		if _mode == "contact":
			kart.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		else:
			kart.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = KART_HALF * 2.0
		collision.shape = box
		kart.add_child(collision)
		var pos := Vector3.ZERO
		var heading := 0.0
		var turn := 0.0
		if count == 1:
			if _scenario.begins_with("wall"):
				heading = deg_to_rad(15.0)
				pos = Vector3(1.3, 0.0, 3.5)
			else:
				heading = deg_to_rad(7.0)
				pos = Vector3(1.3, 0.0, 1.7)
		else:
			var radius := 20.0 + 7.0 * i
			var angle := TAU * i / count
			pos = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
			heading = angle + PI / 2.0
			turn = SPEED / radius
		pos.y = KART_HALF.y + (0.0 if _mode == "contact" else HOVER_CLEARANCE)
		if _scenario.begins_with("jump"):
			pos.y += 2.5
		kart.transform = Transform3D(_yaw_basis(heading), pos)
		_world.add_child(kart)
		_karts.append(kart)
		_vy.append(0.0)
		_heading.append(heading)
		_turn.append(turn)


# --- Controllers ---------------------------------------------------------------

func _contact_step(i: int) -> void:
	var kart := _karts[i]
	var forward := Vector3(cos(_heading[i]), 0.0, sin(_heading[i]))
	kart.velocity = forward * SPEED + Vector3.UP * _vy[i]
	var before := kart.global_position
	kart.move_and_slide()
	var after := kart.global_position
	if kart.is_on_floor():
		_vy[i] = 0.0
	else:
		_vy[i] -= GRAVITY * DT
	_record_motion(kart, before, after)
	if _tick >= SETTLE_TICKS and not kart.is_on_floor():
		_stats["airborne"] += 1


func _hover_step(i: int) -> void:
	var kart := _karts[i]
	var space := kart.get_world_3d().direct_space_state
	var basis := _yaw_basis(_heading[i])
	var origin := kart.global_position
	var sum := 0.0
	var hits := 0
	for corner: Vector3 in CORNERS:
		var from := origin + basis * corner
		_ray_query.from = from
		_ray_query.to = from + Vector3.DOWN * 1.5
		var hit := space.intersect_ray(_ray_query)
		_stats["rays"] += 1
		if hit.is_empty():
			continue
		hits += 1
		sum += from.y - (hit["position"] as Vector3).y - KART_HALF.y
		if (hit["normal"] as Vector3).y < 0.999:
			_stats["bad_normals"] += 1
	if hits > 0:
		var clearance := sum / hits
		_vy[i] += (SPRING_K * (HOVER_CLEARANCE - clearance) - SPRING_C * _vy[i] - GRAVITY) * DT
	else:
		_vy[i] -= GRAVITY * DT
	_heading[i] += _turn[i] * DT
	var forward := Vector3(cos(_heading[i]), 0.0, sin(_heading[i]))
	kart.global_basis = _yaw_basis(_heading[i])
	kart.velocity = forward * SPEED + Vector3.UP * _vy[i]
	var before := kart.global_position
	kart.move_and_slide()
	var after := kart.global_position
	_record_motion(kart, before, after)


func _record_motion(kart: CharacterBody3D, before: Vector3, after: Vector3) -> void:
	var travel := Vector2(after.x - before.x, after.z - before.z).length()
	if _scenario.begins_with("wall"):
		if kart.get_slide_collision_count() > 0 and _stats["wall_contact_tick"] < 0:
			_stats["wall_contact_tick"] = _tick
		if _stats["wall_contact_tick"] >= 0 and _tick > _stats["wall_contact_tick"]:
			var dx := after.x - before.x
			_stats["wall_x_min"] = minf(_stats["wall_x_min"], dx)
			if dx < 0.95 * SPEED * DT * cos(deg_to_rad(15.0)):
				_stats["wall_snags"] += 1
	elif _turn.size() > 0 and _turn[0] == 0.0 and travel < 0.98 * SPEED * DT:
		_stats["snags"] += 1
	if _scenario.begins_with("jump"):
		# Only the landing zone counts: clearance above the floor at y = 0.
		if after.x > 25.0:
			var h_land := after.y - KART_HALF.y
			_stats["h_min"] = minf(_stats["h_min"], h_land)
			_stats["h_max"] = maxf(_stats["h_max"], h_land)
		return
	if _tick >= SETTLE_TICKS and not _scenario.begins_with("wall"):
		var h := after.y - KART_HALF.y
		_stats["h_min"] = minf(_stats["h_min"], h)
		_stats["h_max"] = maxf(_stats["h_max"], h)
		_stats["h_sum"] += h
		_stats["h_sq"] += h * h
		_stats["h_n"] += 1


func _rays_step() -> void:
	var space := root.get_world_3d().direct_space_state
	for k: int in 20000:
		var x := _rng.randf_range(-190.0, 190.0)
		var z := _rng.randf_range(-190.0, 190.0)
		_ray_query.from = Vector3(x, 10.0, z)
		_ray_query.to = Vector3(x, -10.0, z)
		var hit := space.intersect_ray(_ray_query)
		_stats["rays"] += 1
		if hit.is_empty():
			_stats["misses"] += 1


# --- Results -------------------------------------------------------------------

func _finish_run() -> void:
	_runs_done += 1
	_hashes.append(_hasher.finish().hex_encode())
	_stats["wall_usec"] = Time.get_ticks_usec() - _run_start_usec


func _report() -> void:
	var n: int = maxi(_stats["h_n"], 1)
	var mean: float = _stats["h_sum"] / n
	var variance: float = maxf(_stats["h_sq"] / n - mean * mean, 0.0)
	var final_pos := _karts[0].global_position if not _karts.is_empty() else Vector3.ZERO
	var result := {
		"engine": ProjectSettings.get_setting("physics/3d/physics_engine"),
		"scenario": _scenario,
		"probe": _probe,
		"hash_run1": _hashes[0],
		"hash_run2": _hashes[1],
		"same_in_process": _hashes[0] == _hashes[1],
		"ticks": _ticks_per_run,
		"update_us_per_tick": float(_stats["update_usec"]) / _ticks_per_run,
		"wall_us_per_tick": float(_stats["wall_usec"]) / _ticks_per_run,
		"rays": _stats["rays"],
		"misses": _stats["misses"],
		"bad_normals": _stats["bad_normals"],
		"snags": _stats["snags"],
		"airborne": _stats["airborne"],
		"h_min": _stats["h_min"],
		"h_max": _stats["h_max"],
		"h_std": sqrt(variance),
		"wall_contact_tick": _stats["wall_contact_tick"],
		"wall_snags": _stats["wall_snags"],
		"wall_x_min": _stats["wall_x_min"],
		"final_pos": [final_pos.x, final_pos.y, final_pos.z],
	}
	print("RESULT " + JSON.stringify(result))

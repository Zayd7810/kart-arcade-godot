class_name FlashView
extends Node3D
## Renders luminous Flash spheres hovering above launching karts and the
## expanding light burst when they explode. Cosmetic only.

const BURST_DURATION: float = 0.35

var race_manager: RaceManager

var _balls: Dictionary[VisionEffect.FlashBall, Node3D] = {}
var _bursts: Array[Dictionary] = []
var _core_mesh := SphereMesh.new()
var _halo_mesh := SphereMesh.new()
var _burst_mesh := SphereMesh.new()


func _ready() -> void:
	_core_mesh.radius = 0.42
	_core_mesh.height = 0.84
	_core_mesh.radial_segments = 14
	_core_mesh.rings = 8
	_halo_mesh.radius = 0.72
	_halo_mesh.height = 1.44
	_halo_mesh.radial_segments = 14
	_halo_mesh.rings = 8
	_burst_mesh.radius = 1.0
	_burst_mesh.height = 2.0
	_burst_mesh.radial_segments = 16
	_burst_mesh.rings = 10
	if race_manager != null and race_manager.powers != null:
		race_manager.powers.flash_exploded.connect(_on_flash_exploded)


func _physics_process(_delta: float) -> void:
	if race_manager == null or race_manager.powers == null:
		return
	var powers := race_manager.powers
	var alive: Dictionary[VisionEffect.FlashBall, bool] = {}
	for ball: VisionEffect.FlashBall in powers.flashes:
		alive[ball] = true
		var node: Node3D = _balls.get(ball)
		if node == null:
			node = _create_ball(ball.power.color if ball.power != null else Color.WHITE)
			_balls[ball] = node
		node.global_position = ball.position
		var total := maxi(1, ball.explode_tick - ball.born_tick)
		var share := clampf((powers.world_tick() - float(ball.born_tick)) / float(total), 0.0, 1.0)
		node.scale = Vector3.ONE * lerpf(0.65, 1.35, share)
	for ball: VisionEffect.FlashBall in _balls.keys():
		if not alive.has(ball):
			_balls[ball].queue_free()
			_balls.erase(ball)


func _process(delta: float) -> void:
	var k := 0
	while k < _bursts.size():
		var entry: Dictionary = _bursts[k]
		var left: float = float(entry["left"]) - delta
		var node: MeshInstance3D = entry["node"]
		if left <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_bursts.remove_at(k)
			continue
		entry["left"] = left
		var progress := 1.0 - left / BURST_DURATION
		node.scale = Vector3.ONE * lerpf(0.8, 6.0, progress)
		var mat := node.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = (1.0 - progress) * 0.7
		k += 1


func _on_flash_exploded(where: Vector3, color: Color) -> void:
	var burst := MeshInstance3D.new()
	burst.mesh = _burst_mesh
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint := Color(1.0, 0.98, 0.85).lerp(color, 0.2)
	var mat := RaceItemsView.see_through(Color(tint.r, tint.g, tint.b, 0.7))
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	burst.material_override = mat
	add_child(burst)
	burst.global_position = where
	_bursts.append({"node": burst, "left": BURST_DURATION})


func _create_ball(color: Color) -> Node3D:
	var root := Node3D.new()
	var core := MeshInstance3D.new()
	core.mesh = _core_mesh
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(1.0, 0.99, 0.9).lerp(color, 0.15)
	core.material_override = core_mat
	root.add_child(core)

	var halo := MeshInstance3D.new()
	halo.mesh = _halo_mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo_color := Color(1.0, 0.96, 0.72, 0.42).lerp(Color(color.r, color.g, color.b, 0.42), 0.25)
	var halo_mat := RaceItemsView.see_through(halo_color)
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.material_override = halo_mat
	root.add_child(halo)
	add_child(root)
	return root

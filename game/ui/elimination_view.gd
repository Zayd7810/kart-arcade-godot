class_name EliminationView
extends Node3D
## World-space Elimination visuals (display-only, never modifies the race):
## - hides eliminated karts and plays a brief puff/ring burst when a kart leaves;
## - draws a red warning marker above the currently last-placed alive kart
##   during the final 5 seconds before each elimination.

const MARK_COLOR := Color(1.0, 0.18, 0.15)
const BURST_DURATION: float = 0.50
const BASE_HEIGHT: float = 1.95
const STACKED_HEIGHT: float = 3.55

var race_manager: RaceManager:
	set(value):
		if race_manager == value:
			return
		if race_manager != null and race_manager.kart_eliminated.is_connected(_on_kart_eliminated):
			race_manager.kart_eliminated.disconnect(_on_kart_eliminated)
		race_manager = value
		if race_manager != null and not race_manager.kart_eliminated.is_connected(_on_kart_eliminated):
			race_manager.kart_eliminated.connect(_on_kart_eliminated)

var warning_mark: Label3D
var warning_target_slot: int = -1

var _bursts: Array[Dictionary] = []


func _ready() -> void:
	warning_mark = Label3D.new()
	warning_mark.name = "MarqueElimination"
	warning_mark.text = "▼"
	warning_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	warning_mark.modulate = MARK_COLOR
	warning_mark.font_size = 96
	warning_mark.outline_size = 18
	warning_mark.pixel_size = 0.015
	warning_mark.visible = false
	add_child(warning_mark)


func _process(delta: float) -> void:
	if race_manager == null:
		return
	for i: int in race_manager.karts.size():
		var kart := race_manager.karts[i]
		if is_instance_valid(kart):
			kart.visible = not race_manager.is_eliminated(i)
	if race_manager.phase == RaceManager.Phase.FREE or race_manager.phase == RaceManager.Phase.COUNTDOWN:
		_clear_bursts()
	else:
		_update_bursts(delta)
	_update_warning_mark()


func _update_warning_mark() -> void:
	var elim := race_manager.elimination
	if elim == null or race_manager.phase != RaceManager.Phase.RACING \
			or not elim.is_warning(race_manager.tick):
		warning_mark.visible = false
		warning_target_slot = -1
		return
	var target := elim.last_alive(race_manager.progress)
	if target < 0 or target >= race_manager.karts.size() or not is_instance_valid(race_manager.karts[target]):
		warning_mark.visible = false
		warning_target_slot = -1
		return
	var kart := race_manager.karts[target]
	var height := BASE_HEIGHT
	if FragileEffect.on_kart(kart) != null or HotPotatoEffect.on_kart(kart) != null \
			or InversionEffect.on_kart(kart) != null:
		height = STACKED_HEIGHT
	warning_target_slot = target
	warning_mark.visible = true
	warning_mark.global_position = kart.get_global_transform_interpolated().origin + Vector3.UP * height


func _on_kart_eliminated(slot_index: int, _place: int) -> void:
	if race_manager == null or slot_index < 0 or slot_index >= race_manager.karts.size():
		return
	var kart := race_manager.karts[slot_index]
	if not is_instance_valid(kart):
		return
	kart.visible = false
	_spawn_burst(kart.global_position)


func _spawn_burst(where: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = where + Vector3.UP * 0.45
	add_child(holder)

	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.albedo_color = Color(1.0, 0.35, 0.25, 0.85)
	var puff := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.75
	sphere.height = 1.5
	puff.mesh = sphere
	puff.material_override = puff_mat
	holder.add_child(puff)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.75, 0.3, 0.9)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.7
	torus.outer_radius = 1.0
	ring.mesh = torus
	ring.material_override = ring_mat
	holder.add_child(ring)

	_bursts.append({
		"node": holder,
		"puff": puff,
		"puff_mat": puff_mat,
		"ring": ring,
		"ring_mat": ring_mat,
		"age": 0.0,
	})


func _update_bursts(delta: float) -> void:
	for i: int in range(_bursts.size() - 1, -1, -1):
		var entry: Dictionary = _bursts[i]
		var age := float(entry["age"]) + delta
		entry["age"] = age
		var node := entry["node"] as Node3D
		if age >= BURST_DURATION or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_bursts.remove_at(i)
			continue
		var t := age / BURST_DURATION
		var puff := entry["puff"] as MeshInstance3D
		var puff_mat := entry["puff_mat"] as StandardMaterial3D
		var ring := entry["ring"] as MeshInstance3D
		var ring_mat := entry["ring_mat"] as StandardMaterial3D
		puff.scale = Vector3.ONE * lerpf(0.7, 2.4, t)
		puff_mat.albedo_color = Color(1.0, 0.35, 0.25, 0.85 * (1.0 - t))
		ring.scale = Vector3(lerpf(0.6, 2.8, t), 1.0, lerpf(0.6, 2.8, t))
		ring_mat.albedo_color = Color(1.0, 0.75, 0.3, 0.9 * (1.0 - t))


func _clear_bursts() -> void:
	for entry: Dictionary in _bursts:
		var node := entry["node"] as Node3D
		if is_instance_valid(node):
			node.queue_free()
	_bursts.clear()

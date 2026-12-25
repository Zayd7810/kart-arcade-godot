class_name IsolationView
extends Node3D
## World-space duel bubbles, glowing connecting arc, and per-player attenuated
## outsider silhouettes for the Isolation ulti, shared in split screen.

const DIM_LAYER_FIRST: int = 7
const PAIR_LAYER_FIRST: int = 13
const PRIVATE_LAYERS: int = (((1 << PlayerSlot.MAX_LOCAL_PLAYERS) - 1) << (DIM_LAYER_FIRST - 1)) \
		| (((1 << PlayerSlot.MAX_LOCAL_PLAYERS) - 1) << (PAIR_LAYER_FIRST - 1))
const DEFAULT_COLOR := Color(0.22, 0.72, 1.0, 1.0)
const DOME_ALPHA: float = 0.22
const RING_ALPHA: float = 0.7
const LINK_RADIUS: float = 0.045
const DIM_COLOR := Color(0.32, 0.44, 0.62, 0.28)

var race_manager: RaceManager

var _bubbles: Dictionary[int, Node3D] = {}
var _links: Dictionary[Vector2i, MeshInstance3D] = {}
var _ghosts: Dictionary[int, MeshInstance3D] = {}
var _sphere := SphereMesh.new()
var _ring := TorusMesh.new()
var _tube := CylinderMesh.new()


static func dim_layer_for(player: int) -> int:
	return (1 << (DIM_LAYER_FIRST + player - 2)) if player > 0 else 0


static func pair_layer_for(player: int) -> int:
	return (1 << (PAIR_LAYER_FIRST + player - 2)) if player > 0 else 0


func _ready() -> void:
	_sphere.radius = 1.0
	_sphere.height = 2.0
	_sphere.radial_segments = 20
	_sphere.rings = 10
	_ring.inner_radius = 1.55
	_ring.outer_radius = 1.85
	_tube.height = 1.0
	_tube.top_radius = 1.0
	_tube.bottom_radius = 1.0
	_tube.radial_segments = 8
	_tube.rings = 0


func _process(_delta: float) -> void:
	if race_manager == null:
		return
	for id: int in _bubbles.keys():
		var kart := instance_from_id(id) as Kart if is_instance_id_valid(id) else null
		if kart == null or not race_manager.karts.has(kart) or IsolationEffect.on_kart(kart) == null:
			_bubbles[id].queue_free()
			_bubbles.erase(id)
	for id: int in _ghosts.keys():
		var kart := instance_from_id(id) as Kart if is_instance_id_valid(id) else null
		if kart == null or not race_manager.karts.has(kart):
			_ghosts[id].queue_free()
			_ghosts.erase(id)

	var active_links: Dictionary[Vector2i, bool] = {}
	for i: int in race_manager.karts.size():
		var kart := race_manager.karts[i]
		if not is_instance_valid(kart):
			continue
		_update_ghost(i, kart)
		var running := IsolationEffect.on_kart(kart)
		if running == null:
			continue
		var id := kart.get_instance_id()
		if race_manager.powers.is_invisible(i):
			if _bubbles.has(id):
				_bubbles[id].hide()
			continue
		var color := running.power.color if running.power != null else DEFAULT_COLOR
		if not _bubbles.has(id):
			_bubbles[id] = _build_bubble(kart, color)
		var bubble := _bubbles[id]
		bubble.show()
		bubble.global_transform = kart.get_global_transform_interpolated()
		bubble.scale = KartVisual.target_scale(kart)

		var partner := IsolationEffect.partner_of(kart)
		if partner > i and partner < race_manager.karts.size() and not race_manager.powers.is_invisible(partner):
			var key := Vector2i(i, partner)
			active_links[key] = true
			if not _links.has(key):
				_links[key] = _build_link(color)
			var link := _links[key]
			var from := kart.get_global_transform_interpolated().origin + Vector3.UP * 0.65
			var to := race_manager.karts[partner].get_global_transform_interpolated().origin + Vector3.UP * 0.65
			link.visible = from.distance_squared_to(to) > 0.01
			if link.visible:
				link.global_transform = GrapplesView._tube_between(from, to, LINK_RADIUS)

	for key: Vector2i in _links.keys():
		if not active_links.has(key):
			_links[key].queue_free()
			_links.erase(key)


func has_bubble(kart: Kart) -> bool:
	if not is_instance_valid(kart):
		return false
	var bubble: Node3D = _bubbles.get(kart.get_instance_id())
	return bubble != null and bubble.visible


func ghost_for(kart: Kart) -> MeshInstance3D:
	return _ghosts.get(kart.get_instance_id()) if is_instance_valid(kart) else null


func _update_ghost(kart_index: int, kart: Kart) -> void:
	var id := kart.get_instance_id()
	if not _ghosts.has(id):
		_ghosts[id] = _build_ghost(kart)
	var ghost := _ghosts[id]
	var dim_mask := 0
	if not race_manager.powers.is_invisible(kart_index):
		for slot_index: int in race_manager.slots.size():
			var player := race_manager.slots[slot_index].local_player_number
			if player > 0 and race_manager.powers.is_isolated(slot_index) \
					and race_manager.powers.isolated_apart(slot_index, kart_index):
				dim_mask |= dim_layer_for(player)
	ghost.visible = dim_mask != 0
	ghost.layers = dim_mask
	if ghost.visible:
		ghost.global_transform = kart.get_global_transform_interpolated()
		ghost.scale = KartVisual.target_scale(kart)


func _build_bubble(kart: Kart, color: Color) -> Node3D:
	var rig := Node3D.new()
	var size := kart.stats.chassis_size
	var dome_mat := StandardMaterial3D.new()
	dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dome_mat.albedo_color = Color(color, DOME_ALPHA)
	var dome := MeshInstance3D.new()
	dome.name = "Dome"
	dome.mesh = _sphere
	dome.scale = Vector3(size.x * 0.5 + 0.72, size.y * 0.5 + 0.85, size.z * 0.5 + 0.62)
	dome.position = Vector3(0.0, 0.3, 0.0)
	dome.material_override = dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(dome)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(color.lightened(0.25), RING_ALPHA)
	var ring := MeshInstance3D.new()
	ring.name = "Anneau"
	ring.mesh = _ring
	ring.position = Vector3(0.0, -size.y * 0.5 + 0.08, 0.0)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(ring)
	add_child(rig)
	return rig


func _build_link(color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.lightened(0.35), 0.75)
	var link := MeshInstance3D.new()
	link.mesh = _tube
	link.material_override = mat
	link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(link)
	return link


func _build_ghost(kart: Kart) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = kart.stats.chassis_size * Vector3(1.0, 0.85, 0.96)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = DIM_COLOR
	var ghost := MeshInstance3D.new()
	ghost.mesh = box
	ghost.material_override = mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.visible = false
	ghost.layers = 0
	add_child(ghost)
	return ghost

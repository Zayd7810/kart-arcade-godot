class_name CloudsView
extends Node3D
## Grey-block look of the rain clouds (docs §5.3, the Rain, CloudEffect).
## A cloud over the road: grey puffs high above its stretch, its shadow on
## the road below, as wide as the cloud; while it forms, the puffs swell and
## the shadow darkens; once wet, rain falls under the puffs and the shadow
## turns into a glossy blue sheet of wet road. A cloud over a kart: puffs
## that follow the kart, rain under them once wet. Cosmetic only: it reads
## RacePowers each tick and never changes it. Updated on physics ticks.

## Puffs float this high above the road, about every this many metres.
const PUFF_HEIGHT: float = 5.0
const PUFF_STEP: float = 6.0
const PUFF_RADIUS: float = 2.2
## Over a kart: this high above it.
const KART_PUFF_HEIGHT: float = 3.2
const SHADOW_LIFT: float = 0.06
const PUFF_COLOR := Color(0.62, 0.65, 0.7, 0.85)
const WET_PUFF_COLOR := Color(0.36, 0.4, 0.48, 0.92)
const SHADOW_COLOR := Color(0.05, 0.05, 0.08, 0.35)
const WET_COLOR := Color(0.2, 0.35, 0.65, 0.5)
const RAIN_COLOR := Color(0.7, 0.8, 1.0, 0.7)

var race_manager: RaceManager

## Cloud -> what shows it. Keyed by the cloud itself: ids start again with
## each race.
var _shows: Dictionary[RacePowers.Cloud, CloudShow] = {}
var _puff_material := StandardMaterial3D.new()
var _wet_puff_material := StandardMaterial3D.new()
var _shadow_material := StandardMaterial3D.new()
var _wet_material := StandardMaterial3D.new()
var _rain_material := StandardMaterial3D.new()
var _puff_mesh := SphereMesh.new()
var _drop_mesh := BoxMesh.new()
var _quality_level: int = GraphicsQuality.Level.HIGH


## What shows one cloud.
class CloudShow:
	var root: Node3D
	var puffs: Node3D
	var shadow: MeshInstance3D
	var rains: Array[CPUParticles3D] = []
	var base_amounts: Array[int] = []
	var wet: bool = false


func _ready() -> void:
	_puff_material = RaceItemsView.see_through(PUFF_COLOR)
	_wet_puff_material = RaceItemsView.see_through(WET_PUFF_COLOR)
	_shadow_material = RaceItemsView.see_through(SHADOW_COLOR)
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wet_material = RaceItemsView.see_through(WET_COLOR)
	_wet_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wet_material.metallic = 0.6
	_wet_material.roughness = 0.1
	_rain_material = RaceItemsView.see_through(RAIN_COLOR)
	_rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_puff_mesh.radius = PUFF_RADIUS
	_puff_mesh.height = PUFF_RADIUS
	_puff_mesh.radial_segments = 12
	_puff_mesh.rings = 6
	_drop_mesh.size = Vector3(0.04, 0.6, 0.04)
	_drop_mesh.material = _rain_material
	set_quality(_quality_level)


func set_quality(level: int) -> void:
	_quality_level = GraphicsQuality.clamp_level(level)
	var share := GraphicsQuality.particle_share(_quality_level)
	_wet_material.metallic = 0.0 if GraphicsQuality.lightweight_effects(_quality_level) else 0.6
	_wet_material.roughness = 0.35 if GraphicsQuality.lightweight_effects(_quality_level) else 0.1
	for show: CloudShow in _shows.values():
		for i: int in show.rains.size():
			var rain := show.rains[i]
			_apply_rain_quality(rain, show.base_amounts[i], show.wet, share)


func quality_level() -> int:
	return _quality_level


func _apply_rain_quality(rain: CPUParticles3D, base_amount: int, is_wet: bool, share: float) -> void:
	if share <= 0.0:
		rain.visible = false
		rain.emitting = false
		rain.amount = 1
	else:
		rain.visible = true
		rain.amount = maxi(1, roundi(float(base_amount) * share))
		rain.emitting = is_wet


func _physics_process(_delta: float) -> void:
	var powers := race_manager.powers
	var alive: Dictionary[RacePowers.Cloud, bool] = {}
	for cloud: RacePowers.Cloud in powers.clouds:
		alive[cloud] = true
		var show: CloudShow = _shows.get(cloud)
		if show == null:
			show = _cloud_show(cloud)
			_shows[cloud] = show
		_update(cloud, show)
	for cloud: RacePowers.Cloud in _shows.keys():
		if not alive.has(cloud):
			_shows[cloud].root.queue_free()
			_shows.erase(cloud)


## Swells while it forms; rains and wets once formed; a cloud over a kart
## follows it.
func _update(cloud: RacePowers.Cloud, show: CloudShow) -> void:
	var tick := race_manager.powers.world_tick()
	var formed := clampf(float(tick - cloud.born_tick) / maxi(cloud.wet_tick - cloud.born_tick, 1), 0.0, 1.0)
	var swell := lerpf(0.35, 1.0, formed)
	if cloud.effect != null and cloud.effect.whole_track:
		show.puffs.scale = Vector3.ONE
		var idx := 0
		for i: int in race_manager.karts.size():
			if i == cloud.owner:
				continue
			if idx < show.puffs.get_child_count():
				var spot: Node3D = show.puffs.get_child(idx) as Node3D
				var k_pos := race_manager.karts[i].state.transform.origin
				spot.visible = not race_manager.is_eliminated(i)
				spot.position = k_pos
				spot.scale = Vector3.ONE * swell
				if idx < show.rains.size():
					show.rains[idx].visible = spot.visible and show.rains[idx].amount > 1
					show.rains[idx].position = k_pos + Vector3(0.0, KART_PUFF_HEIGHT - 0.3, 0.0)
				idx += 1
	else:
		show.puffs.scale = Vector3.ONE * swell
		if cloud.over >= 0:
			var kart := race_manager.karts[cloud.over]
			show.root.visible = InvisibilityEffect.on_kart(kart) == null
			show.root.position = kart.state.transform.origin
	var wet := race_manager.powers.is_wet(cloud)
	if show.shadow != null and not wet:
		var color := SHADOW_COLOR
		color.a *= formed
		(show.shadow.material_override as StandardMaterial3D).albedo_color = color
	if wet != show.wet:
		show.wet = wet
		var share := GraphicsQuality.particle_share(_quality_level)
		for i: int in show.rains.size():
			_apply_rain_quality(show.rains[i], show.base_amounts[i], wet, share)
		for puff: Node in show.puffs.get_children():
			_set_puff_material(puff, _wet_puff_material if wet else _puff_material)
		if show.shadow != null:
			show.shadow.material_override = _wet_material if wet else _shadow_material.duplicate()


static func _set_puff_material(node: Node, material: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = material
		return
	for child: Node in node.get_children():
		_set_puff_material(child, material)


func _cloud_show(cloud: RacePowers.Cloud) -> CloudShow:
	var show := CloudShow.new()
	show.root = Node3D.new()
	add_child(show.root)
	show.puffs = Node3D.new()
	show.root.add_child(show.puffs)
	if cloud.effect != null and cloud.effect.whole_track:
		for i: int in race_manager.karts.size():
			if i == cloud.owner:
				continue
			var follower := Node3D.new()
			for k: int in 2:
				var at := Vector3((k * 2 - 1) * PUFF_RADIUS * 0.6, KART_PUFF_HEIGHT + 0.25 * k, 0.0)
				follower.add_child(_puff(at, 0.85))
			show.puffs.add_child(follower)
			show.base_amounts.append(35)
			show.rains.append(_rain(Vector3(0.0, KART_PUFF_HEIGHT - 0.3, 0.0), Vector3(3.5, 0.2, 3.5), 35))
			show.root.add_child(show.rains[-1])
	elif cloud.over >= 0:
		show.root.top_level = true
		show.root.position = race_manager.karts[cloud.over].state.transform.origin
		for k: int in 3:
			var at := Vector3((k - 1) * PUFF_RADIUS * 0.7, KART_PUFF_HEIGHT + 0.3 * (k % 2), 0.0)
			show.puffs.add_child(_puff(at, 0.75))
		show.base_amounts.append(40)
		show.rains.append(_rain(Vector3(0.0, KART_PUFF_HEIGHT - 0.3, 0.0), Vector3(2.0, 0.2, 2.0), 40))
		show.root.add_child(show.rains[-1])
	else:
		var middle := (cloud.low + cloud.high) * 0.5
		var width := cloud.high - cloud.low
		var count := maxi(2, ceili(cloud.effect.length / PUFF_STEP) + 1)
		var frames := cloud.frames
		for k: int in count:
			var frame := frames[roundi(float(k) / (count - 1) * (frames.size() - 1))]
			var up := frame.basis.y
			var at := frame.origin + frame.basis.x * middle + up * (PUFF_HEIGHT + 0.4 * (k % 2))
			show.puffs.add_child(_puff(at, clampf(width / (PUFF_RADIUS * 2.0), 0.8, 1.6)))
			var rain := _rain(frame.origin + frame.basis.x * middle + up * (PUFF_HEIGHT - 0.6),
					Vector3(width * 0.45, 0.2, PUFF_STEP * 0.5), 30)
			rain.basis = frame.basis
			show.root.add_child(rain)
			show.base_amounts.append(30)
			show.rains.append(rain)
		show.shadow = MeshInstance3D.new()
		show.shadow.mesh = _strip(cloud)
		show.shadow.material_override = _shadow_material.duplicate()
		show.shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		show.root.add_child(show.shadow)
		# Puffs swell round their own spot: the group sits at the cloud's
		# middle so that scaling it keeps them there.
		var centre := frames[frames.size() / 2].origin
		show.puffs.position = centre
		for puff: Node in show.puffs.get_children():
			(puff as Node3D).position -= centre
	show.root.reset_physics_interpolation()
	return show


func _puff(at: Vector3, size: float) -> MeshInstance3D:
	var puff := MeshInstance3D.new()
	puff.mesh = _puff_mesh
	puff.material_override = _puff_material
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.position = at
	puff.scale = Vector3(size, 0.8, size)
	return puff


## Rain falling from `at` out of a box of half extents `extents`.
func _rain(at: Vector3, extents: Vector3, amount: int) -> CPUParticles3D:
	var rain := CPUParticles3D.new()
	rain.mesh = _drop_mesh
	rain.lifetime = 0.45
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = extents
	rain.direction = Vector3.DOWN
	rain.spread = 2.0
	rain.gravity = Vector3(0.0, -20.0, 0.0)
	rain.initial_velocity_min = 8.0
	rain.initial_velocity_max = 10.0
	rain.position = at
	_apply_rain_quality(rain, amount, false, GraphicsQuality.particle_share(_quality_level))
	return rain


## The road under `cloud`, from its low edge to its high one, a little above
## the road, along its frames.
func _strip(cloud: RacePowers.Cloud) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for frame: Transform3D in cloud.frames:
		var lift := frame.basis.y * SHADOW_LIFT
		vertices.append(frame.origin + frame.basis.x * cloud.low + lift)
		vertices.append(frame.origin + frame.basis.x * cloud.high + lift)
		normals.append(frame.basis.y)
		normals.append(frame.basis.y)
	var indices := PackedInt32Array()
	for k: int in cloud.frames.size() - 1:
		var a := k * 2
		indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

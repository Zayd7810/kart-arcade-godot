class_name TeleportView
extends Node3D
## Two short pulses in the shared world, visible in every local view.

const PULSE_TIME: float = 0.38
const REWIND_TIME: float = 0.55
const REWIND_TRAIL_STEPS: int = 3
var race_manager: RaceManager
var _ring := TorusMesh.new()
var _beam_mesh := CylinderMesh.new()
var _warnings: Dictionary[Vector2i, MeshInstance3D] = {}


func _ready() -> void:
	_ring.inner_radius = 0.73
	_ring.outer_radius = 0.91
	_ring.rings = 24
	_ring.ring_segments = 8
	_beam_mesh.height = 1.0
	_beam_mesh.top_radius = 0.18
	_beam_mesh.bottom_radius = 0.18
	_beam_mesh.radial_segments = 8
	_beam_mesh.rings = 0


func _process(_delta: float) -> void:
	if race_manager == null:
		return
	var active: Dictionary[Vector2i, bool] = {}
	for caster: int in race_manager.karts.size():
		var pending := SwapEffect.pending_on(race_manager.karts[caster])
		if pending == null or pending.count < 0 or pending.count >= race_manager.karts.size():
			continue
		for slot: int in [caster, pending.count]:
			var key := Vector2i(caster, slot)
			active[key] = true
			var ring: MeshInstance3D = _warnings.get(key)
			if ring == null:
				ring = _new_ring(pending.power.color.lightened(0.35))
				_warnings[key] = ring
			var pose := race_manager.karts[slot].get_global_transform_interpolated()
			pose.origin += pose.basis.y * 0.65
			var size := 1.65 + 0.18 * sin(pending.ticks_left * 0.25)
			ring.global_transform = pose.scaled_local(Vector3.ONE * size)
	for key: Vector2i in _warnings.keys():
		if not active.has(key):
			_warnings[key].hide()
			_warnings[key].queue_free()
			_warnings.erase(key)


func show_jump(_index: int, from: Transform3D, to: Transform3D, color: Color) -> void:
	_pulse(from, color, 1.55, 0.28, PULSE_TIME)
	_pulse(to, color.lightened(0.35), 0.35, 2.05, PULSE_TIME)


func show_swap(_caster: int, _target: int, caster_from: Transform3D, target_from: Transform3D,
		color: Color) -> void:
	_pulse(caster_from, color, 1.7, 0.3)
	_pulse(caster_from, color.lightened(0.45), 0.4, 2.2)
	_pulse(target_from, color, 1.7, 0.3)
	_pulse(target_from, color.lightened(0.45), 0.4, 2.2)
	_beam(caster_from.origin + Vector3.UP * 0.4, target_from.origin + Vector3.UP * 0.4, color)


func _beam(from: Vector3, to: Vector3, color: Color) -> void:
	var axis := to - from
	var length := axis.length()
	if length <= 0.1:
		return
	var beam := MeshInstance3D.new()
	beam.mesh = _beam_mesh
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color.lightened(0.25), 0.85)
	beam.material_override = material
	add_child(beam)
	var up := axis / length
	var right := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	beam.global_transform = Transform3D(Basis(right, up, right.cross(up)), (from + to) * 0.5)
	beam.scale = Vector3(1.0, length, 1.0)
	var tween := beam.create_tween().set_parallel(true)
	tween.tween_property(beam, "scale", Vector3(0.05, length, 0.05), PULSE_TIME)
	tween.tween_property(material, "albedo_color:a", 0.0, PULSE_TIME)
	tween.chain().tween_callback(beam.queue_free)


## Stronger pulse and a trail between `from` and `to` when a kart is hit by Rembobinage.
func show_rewind(_victim: int, _source: int, from: Transform3D, to: Transform3D, power: PowerDef) -> void:
	var color := power.color
	_pulse(from, color.lightened(0.2), 2.75, 0.25, REWIND_TIME)
	_pulse(to, color.lightened(0.45), 0.45, 3.3, REWIND_TIME)
	for step: int in range(1, REWIND_TRAIL_STEPS + 1):
		var share := float(step) / float(REWIND_TRAIL_STEPS + 1)
		var spot := Transform3D(from.basis.slerp(to.basis, share), from.origin.lerp(to.origin, share))
		_pulse(spot, color, 1.35, 0.25, REWIND_TIME * 0.8)


func _pulse(where: Transform3D, color: Color, initial: float, final: float, duration: float = PULSE_TIME) -> void:
	var pulse := _new_ring(color)
	pulse.global_transform = where.scaled_local(Vector3.ONE * initial)
	var tween := pulse.create_tween().set_parallel(true)
	tween.tween_property(pulse, "scale", Vector3.ONE * final, duration)
	tween.tween_property(pulse.material_override, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(pulse.queue_free)


func _new_ring(color: Color) -> MeshInstance3D:
	var pulse := MeshInstance3D.new()
	pulse.mesh = _ring
	pulse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	pulse.material_override = material
	add_child(pulse)
	return pulse

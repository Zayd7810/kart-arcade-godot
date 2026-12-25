class_name RiftsView
extends Node3D
## World-space visuals of every open RiftEffect portal pair, at the entry
## 12 m ahead of the launcher and the exit another 50 m along the road.
## Two pillars, an arch, a glowing translucent gate curtain, and
## a billboarded countdown label readable in split screen. Cosmetic only.

const PILLAR_THICKNESS: float = 0.28
const ARCH_HEIGHT: float = 0.24
const CURTAIN_ALPHA: float = 0.36
const EXIT_ALPHA: float = 0.24
const BLINK_TIME: float = 0.6

var race_manager: RaceManager

var _shows: Dictionary[RacePowers.Rift, RiftShow] = {}


class RiftShow:
	var root: Node3D
	var entrance_material: StandardMaterial3D
	var exit_material: StandardMaterial3D
	var entrance_label: Label3D
	var exit_label: Label3D


func _physics_process(_delta: float) -> void:
	if race_manager == null:
		return
	var alive: Dictionary[RacePowers.Rift, bool] = {}
	for rift: RacePowers.Rift in race_manager.powers.rifts:
		alive[rift] = true
		var show: RiftShow = _shows.get(rift)
		if show == null:
			show = _build_show(rift)
			_shows[rift] = show
		_update_show(rift, show)
	for rift: RacePowers.Rift in _shows.keys():
		if not alive.has(rift):
			_shows[rift].root.queue_free()
			_shows.erase(rift)


func _update_show(rift: RacePowers.Rift, show: RiftShow) -> void:
	var ticks_left := maxf(0.0, rift.end_tick - race_manager.powers.world_tick())
	var left := ticks_left * Simulation.DT
	var tenths := ceili(left * 10.0 - 0.00001)
	var time_text := "%.1f s" % (tenths / 10.0)
	show.entrance_label.text = "Entrée · %s" % time_text
	show.exit_label.text = "Sortie · %s" % time_text
	var pulse := 0.85 + 0.15 * sin(race_manager.tick * 0.25)
	show.entrance_material.albedo_color.a = CURTAIN_ALPHA * pulse
	show.exit_material.albedo_color.a = EXIT_ALPHA * pulse
	show.root.visible = left > BLINK_TIME or posmod(race_manager.tick, 10) < 6


func _build_show(rift: RacePowers.Rift) -> RiftShow:
	var show := RiftShow.new()
	show.root = Node3D.new()
	add_child(show.root)
	var width := maxf(rift.high - rift.low, 1.0)
	var height := rift.effect.portal_height
	var entry_color := rift.power.color if rift.power != null else Color(0.25, 0.92, 0.85)
	var exit_color := entry_color.lightened(0.4)

	var entry_node := Node3D.new()
	entry_node.transform = rift.frame
	show.root.add_child(entry_node)
	show.entrance_material = _curtain_material(entry_color, CURTAIN_ALPHA)
	_build_gate(entry_node, width, height, entry_color, show.entrance_material)
	show.entrance_label = _build_label(entry_node, height, entry_color.lightened(0.5))
	show.entrance_label.visibility_range_end = RiftEffect.ENTRANCE_LEAD + rift.effect.distance

	var exit_node := Node3D.new()
	exit_node.transform = rift.exit_frame
	show.root.add_child(exit_node)
	show.exit_material = _curtain_material(exit_color, EXIT_ALPHA)
	_build_gate(exit_node, width, height, exit_color, show.exit_material)
	show.exit_label = _build_label(exit_node, height, exit_color.lightened(0.5))
	# The two labels would overlap when seen in line from behind the entrance.
	show.exit_label.visibility_range_end = rift.effect.distance

	show.root.reset_physics_interpolation()
	return show


func _build_gate(parent: Node3D, width: float, height: float, frame_color: Color,
		curtain_material: StandardMaterial3D) -> void:
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = frame_color
	frame_mat.emission_enabled = true
	frame_mat.emission = frame_color * 0.7
	var half := width * 0.5
	for side: float in [-1.0, 1.0]:
		var pillar := _box(Vector3(PILLAR_THICKNESS, height, PILLAR_THICKNESS),
				Vector3(side * half, height * 0.5, 0.0), frame_mat)
		parent.add_child(pillar)
	var arch := _box(Vector3(width + PILLAR_THICKNESS, ARCH_HEIGHT, PILLAR_THICKNESS * 1.15),
			Vector3(0.0, height + ARCH_HEIGHT * 0.5, 0.0), frame_mat)
	parent.add_child(arch)
	var threshold := _box(Vector3(width, 0.05, 0.35), Vector3(0.0, 0.025, 0.0), frame_mat)
	parent.add_child(threshold)
	var curtain := _box(Vector3(maxf(0.2, width - PILLAR_THICKNESS), height, 0.08),
			Vector3(0.0, height * 0.5, 0.0), curtain_material)
	parent.add_child(curtain)


func _build_label(parent: Node3D, height: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.font_size = 56
	label.outline_size = 12
	label.pixel_size = 0.0016
	label.modulate = color
	label.position = Vector3(0.0, height + 0.65, 0.0)
	parent.add_child(label)
	return label


func _curtain_material(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color, alpha)
	return mat


func _box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

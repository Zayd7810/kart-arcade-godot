class_name RaceItemsView
extends Node3D
## Grey-block look of the race's boxes (docs §5.3): spinning boxes along the
## track, golden for mystery boxes and in their family's colour otherwise.
## The hazards items put on the track are drawn by the socket's view
## (HazardsView). Cosmetic only: it reads RaceItems each tick and never
## changes it. Updated on physics ticks, so the engine's interpolation
## smooths it.

const BOX_SIZE: float = 1.0
const BOX_COLOR := Color(1.0, 0.8, 0.25, 0.7)
## Box turns, in radians per tick.
const BOX_SPIN: float = 0.04
const FLIGHT_TIME: float = 0.45
const FLIGHT_HEIGHT: float = 1.45

var race_manager: RaceManager

var _boxes: Array[MeshInstance3D] = []
var _box_material := StandardMaterial3D.new()
## Per family (ItemDef.Family), boxes of its colour.
var _family_materials: Array[StandardMaterial3D] = []
var _turn: float = 0.0


func _ready() -> void:
	_box_material = see_through(BOX_COLOR)
	for color: Color in ItemDef.FAMILY_COLORS:
		_family_materials.append(see_through(Color(color, BOX_COLOR.a)))
	race_manager.items.item_stolen.connect(_show_steal)


## A glowing see-through material of `color`.
static func see_through(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color(color, 1.0)
	material.emission_energy_multiplier = 0.4
	return material


func _physics_process(_delta: float) -> void:
	_turn = fmod(_turn + BOX_SPIN, TAU)
	_show_boxes(race_manager.items)


func _show_boxes(items: RaceItems) -> void:
	var positions := items.box_positions
	if _boxes.size() != positions.size():
		for old: MeshInstance3D in _boxes:
			old.free()
		_boxes.clear()
		for position: Vector3 in positions:
			var box := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3.ONE * BOX_SIZE
			box.mesh = mesh
			add_child(box)
			box.position = position
			box.reset_physics_interpolation()
			_boxes.append(box)
	for i: int in _boxes.size():
		var box := _boxes[i]
		box.visible = items.is_box_there(i)
		var family := items.box_family(i)
		box.material_override = _family_materials[family] if family >= 0 else _box_material
		# Tilted on a corner, turning: easy to tell from the grey blocks.
		box.basis = Basis(Vector3.UP, _turn) * Basis(Vector3(1.0, 0.0, 1.0).normalized(), 0.6)


## One shared animation for all cameras.
func _show_steal(victim: int, thief: int, item: ItemDef) -> void:
	var token := MeshInstance3D.new()
	token.name = "Objet volé"
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.65
	token.mesh = mesh
	token.material_override = see_through(Color(item.color.lightened(0.25), 0.95))
	token.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	token.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(token)
	var label := Label3D.new()
	label.text = item.display_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.outline_size = 10
	label.position.y = 0.55
	token.add_child(label)
	_move_stolen_item(0.0, token, label, victim, thief)
	var flight := token.create_tween()
	flight.tween_method(_move_stolen_item.bind(token, label, victim, thief), 0.0, 1.0, FLIGHT_TIME)
	flight.tween_callback(token.queue_free)


func _move_stolen_item(phase: float, token: MeshInstance3D, label: Label3D, victim: int, thief: int) -> void:
	if not race_manager.is_racing():
		token.hide()
		return
	token.visible = not race_manager.powers.is_invisible(victim) and not race_manager.powers.is_invisible(thief)
	var from := race_manager.karts[victim].get_global_transform_interpolated().origin
	var to := race_manager.karts[thief].get_global_transform_interpolated().origin
	token.global_position = from.lerp(to, phase) + Vector3.UP * (FLIGHT_HEIGHT + sin(PI * phase) * 0.9)
	token.rotation.y = TAU * phase
	label.rotation.y = -token.rotation.y

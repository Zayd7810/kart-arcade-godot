class_name WallsView
extends Node3D
## Grey-block look of the walls (docs §5.3, the Wall, WallEffect): a block
## of the item's colour across part of the road, a lighter band along its
## top. Each choc it took shows: it darkens and sinks a little, and a crack
## line appears on both faces; it blinks for its last second. Cosmetic
## only: it reads RacePowers each tick and never changes it. Updated on
## physics ticks.

## Each choc taken: darker by this share (toward WORN_COLOR) and lower.
const WORN_COLOR := Color(0.25, 0.22, 0.2, 1.0)
const WORN_SINK: float = 0.12
const BAND_COLOR := Color(1.0, 0.92, 0.75, 1.0)
const CRACK_COLOR := Color(0.08, 0.06, 0.05, 1.0)
## It blinks for its last this many seconds.
const BLINK_TIME: float = 1.0

var race_manager: RaceManager

## Wall -> what shows it. Keyed by the wall itself: ids start again with
## each race.
var _shows: Dictionary[RacePowers.Wall, WallShow] = {}
var _band_material := StandardMaterial3D.new()
var _crack_material := StandardMaterial3D.new()


## What shows one wall.
class WallShow:
	var root: Node3D
	## The block, its band and its cracks, scaled down as it wears.
	var body: Node3D
	var material: StandardMaterial3D
	var cracks: Array[MeshInstance3D] = []
	var hits_shown: int = -1


func _ready() -> void:
	_band_material.albedo_color = BAND_COLOR
	_crack_material.albedo_color = CRACK_COLOR
	_crack_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _physics_process(_delta: float) -> void:
	var alive: Dictionary[RacePowers.Wall, bool] = {}
	for wall: RacePowers.Wall in race_manager.powers.walls:
		alive[wall] = true
		var show: WallShow = _shows.get(wall)
		if show == null:
			show = _wall_show(wall)
			_shows[wall] = show
		_update(wall, show)
	for wall: RacePowers.Wall in _shows.keys():
		if not alive.has(wall):
			_shows[wall].root.queue_free()
			_shows.erase(wall)


## Worn by the chocs it took; blinking at the end of its time.
func _update(wall: RacePowers.Wall, show: WallShow) -> void:
	if wall.hits_left != show.hits_shown:
		show.hits_shown = wall.hits_left
		var wear := 1.0 - float(wall.hits_left) / maxi(wall.effect.hits, 1)
		show.material.albedo_color = wall.power.color.lerp(WORN_COLOR, wear * 0.6)
		show.body.scale = Vector3(1.0, 1.0 - WORN_SINK * wear, 1.0)
		var taken := wall.effect.hits - wall.hits_left
		for k: int in show.cracks.size():
			show.cracks[k].visible = k < taken
	var left := (wall.end_tick - race_manager.powers.world_tick()) * Simulation.DT
	show.root.visible = left > BLINK_TIME or posmod(race_manager.tick, 12) < 8


func _wall_show(wall: RacePowers.Wall) -> WallShow:
	var show := WallShow.new()
	show.root = Node3D.new()
	add_child(show.root)
	show.root.transform = wall.frame
	show.body = Node3D.new()
	show.root.add_child(show.body)
	var width := wall.high - wall.low
	var height := wall.effect.height
	var depth := wall.effect.thickness
	show.material = StandardMaterial3D.new()
	show.material.albedo_color = wall.power.color
	show.body.add_child(_block(Vector3(width, height, depth), Vector3(0.0, height * 0.5, 0.0), show.material))
	# Its top just above the block's, so that the two do not flicker.
	show.body.add_child(_block(Vector3(width + 0.06, 0.12, depth + 0.06), Vector3(0.0, height - 0.04, 0.0),
			_band_material))
	# One crack per choc it can take, shown as they come, on both faces.
	for k: int in wall.effect.hits:
		var x := width * (0.5 - (k + 0.5) / wall.effect.hits) * 0.8
		var crack := _block(Vector3(0.08, height * 0.7, depth + 0.04), Vector3(x, height * 0.45, 0.0),
				_crack_material)
		crack.rotation.z = 0.35 if k % 2 == 0 else -0.35
		crack.visible = false
		show.body.add_child(crack)
		show.cracks.append(crack)
	show.root.reset_physics_interpolation()
	return show


func _block(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var block := MeshInstance3D.new()
	block.mesh = mesh
	block.material_override = material
	block.position = at
	return block

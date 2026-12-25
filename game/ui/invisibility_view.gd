class_name InvisibilityView
extends Node
## Moves the chassis to its owner's camera layer while the ulti is active.
## This works in the shared 3D world and keeps using the animated kart meshes.

const FIRST_PRIVATE_LAYER: int = 16
const PRIVATE_LAYERS: int = ((1 << PlayerSlot.MAX_LOCAL_PLAYERS) - 1) << FIRST_PRIVATE_LAYER
const OPACITY: float = 0.5

var race_manager: RaceManager
var kart: Kart
var owner_layer: int
var _cloaked: bool = false
var _pair_layers: int = 0
var _parts: Array[Part] = []


class Part:
	var geometry: GeometryInstance3D
	var layers: int
	var shadow: GeometryInstance3D.ShadowCastingSetting
	var material: Material
	var ghost_material: StandardMaterial3D


static func layer_for(player: int) -> int:
	return (1 << (FIRST_PRIVATE_LAYER + player - 1)) if player > 0 else 0


func _ready() -> void:
	var visual := get_parent() as KartVisual
	for child: Node in visual.find_children("*", "GeometryInstance3D", true, false):
		var part := Part.new()
		part.geometry = child as GeometryInstance3D
		part.layers = part.geometry.layers
		part.shadow = part.geometry.cast_shadow
		# The chassis and wheels live under pivots. The direct children are
		# the sparks, flame, aura and charge ring, which vanish with the kart.
		if owner_layer != 0 and child.get_parent() != visual and child is MeshInstance3D \
				and child.material_override is StandardMaterial3D:
			part.material = part.geometry.material_override
		_parts.append(part)


func _process(_delta: float) -> void:
	var cloaked := InvisibilityEffect.on_kart(kart) != null
	var pair_layers := _isolation_pair_layers()
	if cloaked == _cloaked and pair_layers == _pair_layers:
		return
	var cloak_changed := cloaked != _cloaked
	_cloaked = cloaked
	_pair_layers = pair_layers
	for part: Part in _parts:
		var geometry := part.geometry
		geometry.layers = (owner_layer if part.material != null else 0) if cloaked else (part.layers | pair_layers)
		if not cloak_changed:
			continue
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if cloaked else part.shadow
		if part.material == null:
			continue
		if cloaked and part.ghost_material == null:
			part.ghost_material = (part.material as StandardMaterial3D).duplicate() as StandardMaterial3D
			part.ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			part.ghost_material.albedo_color.a = OPACITY
		geometry.material_override = part.ghost_material if cloaked else part.material


func _isolation_pair_layers() -> int:
	if race_manager == null or kart == null:
		return 0
	var running := IsolationEffect.on_kart(kart)
	if running == null:
		return 0
	var self_index := race_manager.karts.find(kart)
	if self_index < 0:
		return 0
	var partner := IsolationEffect.partner_of(kart)
	var mask := 0
	for slot_index: int in race_manager.slots.size():
		var player := race_manager.slots[slot_index].local_player_number
		if player <= 0:
			continue
		if slot_index == self_index or slot_index == partner:
			mask |= IsolationView.pair_layer_for(player)
	return mask

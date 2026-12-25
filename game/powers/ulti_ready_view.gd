class_name UltiReadyView
extends Node3D
## World-space "ulti ready" billboard above every kart whose gauge is full and
## not currently acting, hidden while the kart is invisible.

const SYMBOL: String = "★"
const BASE_HEIGHT: float = 1.45
const STACK_OFFSET: float = 0.95

var race_manager: RaceManager
var _signs: Dictionary[int, Label3D] = {}


func _process(_delta: float) -> void:
	if race_manager == null:
		return
	var abilities := race_manager.abilities
	for index: int in _signs.keys():
		if index < 0 or index >= race_manager.karts.size() or not abilities.is_ready(index):
			_signs[index].queue_free()
			_signs.erase(index)
	for index: int in race_manager.karts.size():
		if not abilities.is_ready(index):
			continue
		var kart := race_manager.karts[index]
		if not is_instance_valid(kart):
			continue
		if not _signs.has(index):
			var sign := Label3D.new()
			sign.name = "UltiPrete%d" % index
			sign.text = SYMBOL
			sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sign.font_size = 44
			sign.outline_size = 10
			sign.pixel_size = 0.011
			add_child(sign)
			_signs[index] = sign
		var sign_node := _signs[index]
		var character := race_manager.slots[index].character if index < race_manager.slots.size() else null
		var ulti := abilities.ulti(index)
		var color := character.color if character != null else (ulti.color if ulti != null else Color.WHITE)
		sign_node.modulate = color
		sign_node.visible = InvisibilityEffect.on_kart(kart) == null
		var height := BASE_HEIGHT * KartVisual.target_scale(kart).y
		if _has_other_sign(kart):
			height += STACK_OFFSET
		sign_node.global_position = kart.get_global_transform_interpolated().origin + Vector3.UP * height


func has_sign(index: int) -> bool:
	var sign_node: Label3D = _signs.get(index)
	return sign_node != null and sign_node.visible


func sign_for(index: int) -> Label3D:
	return _signs.get(index)


static func _has_other_sign(kart: Kart) -> bool:
	return HotPotatoEffect.on_kart(kart) != null \
			or InversionEffect.on_kart(kart) != null \
			or FragileEffect.on_kart(kart) != null \
			or PuppetEffect.on_kart(kart) != null

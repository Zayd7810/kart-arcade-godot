class_name FragileMarksView
extends Node3D
## World-space warning shared by all cameras.

var race_manager: RaceManager
var _signs: Dictionary = {}


func _process(_delta: float) -> void:
	if race_manager == null:
		return
	for key: Variant in _signs.keys():
		if not is_instance_valid(key):
			(_signs[key] as Node).queue_free()
			_signs.erase(key)
			continue
		var kart := key as Kart
		if kart == null or not race_manager.karts.has(kart) or FragileEffect.on_kart(kart) == null:
			(_signs[kart] as Node).queue_free()
			_signs.erase(kart)
	for kart: Kart in race_manager.karts:
		if not is_instance_valid(kart) or FragileEffect.on_kart(kart) == null:
			continue
		if not _signs.has(kart):
			var sign := Label3D.new()
			sign.text = "!"
			sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sign.modulate = FragileEffect.MARK_COLOR
			sign.font_size = 86
			sign.outline_size = 16
			sign.pixel_size = 0.014
			add_child(sign)
			_signs[kart] = sign
		var height := 1.55
		if HotPotatoEffect.on_kart(kart) != null or InversionEffect.on_kart(kart) != null:
			height = 3.35
		var sign_node := _signs[kart] as Label3D
		sign_node.visible = InvisibilityEffect.on_kart(kart) == null
		sign_node.global_position = kart.get_global_transform_interpolated().origin + Vector3.UP * height

class_name RaceBenchOptions
extends RefCounted
## The same option syntax is used after "-- banc" and in the Android intent.

const TRACKS: Array[String] = ["gris", "limites"]
const KART_COUNTS: Array[int] = [8, 12]
const DEFAULT_SECONDS: float = 60.0
const DEFAULT_WARMUP: float = 3.0

class Scenario extends RefCounted:
	var track: String
	var karts: int
	var quality: int
	## Render style (CartoonStyle.Style), "style=actuel" or "style=dessin".
	var style: int = CartoonStyle.DEFAULT_STYLE

	func _init(p_track: String, p_karts: int, p_quality: int, p_style: int = CartoonStyle.DEFAULT_STYLE) -> void:
		track = p_track
		karts = p_karts
		quality = p_quality
		style = p_style

	## Quality label of the CSV: the level, with "-actuel" when the classic
	## style is measured instead of the default cartoon one.
	func quality_label() -> String:
		var label := GraphicsQuality.key_name(quality)
		return label if style == CartoonStyle.DEFAULT_STYLE else label + "-" + CartoonStyle.key_name(style)


var seconds: float = DEFAULT_SECONDS
var warmup: float = DEFAULT_WARMUP
var run_id: String = "local"
var scenarios: Array[Scenario] = []
var error: String = ""


static func launch_arguments() -> PackedStringArray:
	var args := OS.get_cmdline_user_args()
	if requested(args) or not OS.has_feature("android"):
		return args
	# GodotActivity strips command_line_params on the exported launcher alias.
	# Only interpret our own extra, never pass it to the engine command line.
	var runtime := Engine.get_singleton("AndroidRuntime")
	if runtime == null:
		return args
	var activity: Variant = runtime.call("getActivity")
	if activity == null:
		return args
	var intent: Variant = activity.getIntent()
	if intent == null:
		return args
	var payload: Variant = intent.getStringExtra("banc")
	if payload is String:
		return (payload as String).split(" ", false)
	return args


static func requested(args: PackedStringArray) -> bool:
	return not args.is_empty() and args[0] == "banc"


static func parse(args: PackedStringArray) -> RaceBenchOptions:
	var options := RaceBenchOptions.new()
	if not requested(args):
		return options
	var tracks := TRACKS.duplicate()
	var counts := KART_COUNTS.duplicate()
	var qualities := GraphicsQuality.KEYS.duplicate()
	var style := CartoonStyle.DEFAULT_STYLE
	var seen := PackedStringArray()
	for arg: String in args.slice(1):
		var parts := arg.split("=", true, 1)
		var key := parts[0]
		var value := parts[1] if parts.size() == 2 else ""
		if key in seen:
			options.error = "Option repetee : " + key
			return options
		seen.append(key)
		match key:
			"id":
				if value.length() <= 40 and value.is_valid_identifier():
					options.run_id = value
				else:
					options.error = "Identifiant de lancement invalide"
			"circuit":
				if value in TRACKS:
					tracks.assign([value])
				else:
					options.error = "circuit doit valoir gris ou limites"
			"karts":
				if value in ["8", "12"]:
					counts.assign([value.to_int()])
				else:
					options.error = "karts doit valoir 8 ou 12"
			"qualite":
				if value in GraphicsQuality.KEYS:
					qualities.assign([value])
				else:
					options.error = "qualite doit valoir basse, moyenne ou haute"
			"style":
				if value in CartoonStyle.KEYS:
					style = CartoonStyle.from_key(value)
				else:
					options.error = "style doit valoir " + ", ".join(CartoonStyle.KEYS)
			"duree", "chauffe":
				var number := value.to_float() if value.is_valid_float() else NAN
				if key == "duree" and number >= 0.05 and number <= 600.0:
					options.seconds = number
				elif key == "chauffe" and number >= 0.0 and number <= 60.0:
					options.warmup = number
				else:
					options.error = "duree : 0.05 a 600 s | chauffe : 0 a 60 s"
			_:
				options.error = "Option inconnue : " + key
		if not options.error.is_empty():
			return options
	for track: String in tracks:
		for count: int in counts:
			for quality: String in qualities:
				options.scenarios.append(Scenario.new(track, count, GraphicsQuality.from_key(quality), style))
	return options

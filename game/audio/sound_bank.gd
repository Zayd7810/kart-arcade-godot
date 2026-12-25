class_name SoundBank
extends RefCounted
## The game's sounds (docs/technique.md "Bruitages"): free CC0 files in
## `audio/sons/` (origin and licence in `audio/sons/LICENCE.md`), each under
## a name the game plays it by. To change a sound: put the file in
## `audio/sons/` and change its line in SOUNDS (a test checks every line
## loads). A line can also set the pitch and volume it plays at.

const FOLDER := "res://audio/sons/"

## Name → file, then optional "pitch" (1 = as recorded), "db" (volume) and
## "loop" (played over and over: engine, skid, grounds).
const SOUNDS: Dictionary[StringName, Dictionary] = {
	&"moteur": {"file": "moteur.wav", "loop": true},
	&"bip": {"file": "bip.ogg"},
	&"depart": {"file": "bip.ogg", "pitch": 1.5, "db": 2.0},
	&"tour": {"file": "jingles_NES03.ogg", "db": -4.0},
	&"dernier_tour": {"file": "jingles_NES13.ogg", "db": -4.0},
	&"arrivee": {"file": "jingles_NES00.ogg", "db": -2.0},
	# Driving (morceau 2).
	&"derapage": {"file": "thrusterFire_004.ogg", "loop": true, "pitch": 1.4, "db": 2.0},
	&"aspiration": {"file": "wind_woosh_loop.ogg", "loop": true, "pitch": 1.35, "db": -10.0},
	&"mini_turbo_niveau": {"file": "synth_beep_02.ogg", "db": -8.0},
	&"mini_turbo": {"file": "phaserUp3.mp3", "db": 8.0},
	&"turbo": {"file": "whoosh2_court.ogg", "db": 2.0},
	&"sol_herbe": {"file": "loop_rain.ogg", "loop": true, "pitch": 0.8, "db": 8.0},
	&"sol_boue": {"file": "loop_bubbles_02.ogg", "loop": true, "pitch": 0.7, "db": 6.0},
	&"sol_glace": {"file": "wind_woosh_loop.ogg", "loop": true, "pitch": 1.5, "db": 6.0},
	&"saut": {"file": "phaseJump1.mp3", "db": 8.0},
	&"atterrissage": {"file": "impactMetal_000.ogg", "db": -4.0},
	&"choc_mur": {"file": "slam_02.ogg", "db": -4.0},
	&"choc_kart": {"file": "hit_03.ogg", "db": -4.0},
	# Items, ultis and the pendulum (morceau 3).
	&"boite": {"file": "retro_coin_01.ogg", "db": -6.0},
	&"objet_pret": {"file": "confirmation_002.ogg", "db": -6.0},
	&"objet_lance": {"file": "laserRetro_000.ogg", "db": -12.0},
	&"objet_effet": {"file": "powerUp2.mp3", "db": 10.0},
	&"soin": {"file": "powerUp2.mp3", "pitch": 1.25, "db": 8.0},
	&"piege_pose": {"file": "plop_01.ogg", "db": -2.0},
	&"explosion": {"file": "bang_01.ogg"},
	&"patate_alerte": {"file": "synth_beep_02.ogg", "pitch": 1.55, "db": -3.0},
	&"kart_touche": {"file": "spring_01.ogg", "db": 2.0},
	&"bouclier": {"file": "forceField_000.ogg", "db": -8.0},
	&"bouclier_pare": {"file": "bfh1_metal_hit_02.ogg"},
	&"fusee": {"file": "phaserUp3.mp3", "pitch": 0.6, "db": 8.0},
	&"nuage": {"file": "plop_01.ogg", "pitch": 0.55, "db": 2.0},
	&"mur_pose": {"file": "slam_02.ogg", "pitch": 0.6, "db": -2.0},
	&"jauge_pleine": {"file": "power_up_01.ogg", "db": -4.0},
	&"ulti_gardien": {"file": "forceField_004.ogg", "pitch": 0.75, "db": -6.0},
	&"ulti_fonceur": {"file": "powerUp3.mp3", "db": 10.0},
	&"ulti_semeur": {"file": "zapTwoTone.mp3", "db": 12.0},
	&"ulti_rembobinage": {"file": "phaseJump1.mp3", "pitch": 0.72, "db": 5.0},
	&"ulti_nuit_noire": {"file": "forceField_004.ogg", "pitch": 0.5, "db": -4.0},
	&"ulti_escamoteur": {"file": "phaseJump1.mp3", "pitch": 0.9, "db": 5.0},
	&"ulti_artificier": {"file": "phaserUp3.mp3", "pitch": 0.85, "db": 6.0},
	&"marionnettiste": {"file": "zapTwoTone.mp3", "pitch": 0.72, "db": 4.0},
	&"ulti_geant": {"file": "powerUp3.mp3", "pitch": 0.62, "db": 10.0},
	&"ulti_retrecissement": {"file": "phaserUp3.mp3", "pitch": 1.65, "db": 8.0},
	&"ulti_faille": {"file": "forceField_000.ogg", "pitch": 1.35, "db": -4.0},
	&"ivresse": {"file": "phaseJump1.mp3", "pitch": 0.65, "db": 6.0},
	&"ulti_meteores": {"file": "whoosh2_court.ogg", "pitch": 0.5, "db": 4.0},
	&"ulti_clone": {"file": "powerUp2.mp3", "pitch": 1.25, "db": 6.0},
	&"ulti_isolement": {"file": "forceField_004.ogg", "pitch": 1.45, "db": -3.0},
	&"pendule_passe": {"file": "whoosh2_court.ogg", "pitch": 0.6, "db": 2.0},
	&"dash": {"file": "whoosh2_court.ogg", "pitch": 1.2, "db": 2.0},
	&"grappin": {"file": "laserRetro_000.ogg", "pitch": 0.72, "db": -7.0},
	&"inversion": {"file": "zapTwoTone.mp3", "pitch": 1.28, "db": 0.0},
	&"teleportation": {"file": "phaseJump1.mp3", "pitch": 1.25, "db": 4.0},
	&"pendule_frappe": {"file": "impactMetal_000.ogg", "pitch": 0.7},
	# Menus (morceau 4).
	&"menu_deplacement": {"file": "select_002.ogg", "db": -6.0},
	&"menu_valider": {"file": "confirmation_001.ogg", "db": -6.0},
	&"menu_retour": {"file": "back_002.ogg", "db": -4.0},
}

## Sounds already loaded, by name.
static var _loaded: Dictionary[StringName, AudioStream] = {}


## Every sound the game plays.
static func names() -> Array[StringName]:
	return SOUNDS.keys()


## The sound called `sound_name`, loaded at its first call; looping when its
## line says so.
static func get_sound(sound_name: StringName) -> AudioStream:
	if not _loaded.has(sound_name):
		var stream := load(FOLDER + String(SOUNDS[sound_name]["file"])) as AudioStream
		if SOUNDS[sound_name].get("loop", false):
			stream = _looping(stream)
		_loaded[sound_name] = stream
	return _loaded[sound_name]


## Pitch `sound_name` plays at (1 = as recorded).
static func pitch_of(sound_name: StringName) -> float:
	return float(SOUNDS[sound_name].get("pitch", 1.0))


## Volume `sound_name` plays at, in dB.
static func volume_of(sound_name: StringName) -> float:
	return float(SOUNDS[sound_name].get("db", 0.0))


## A looping copy of `stream`, whole clip.
static func _looping(stream: AudioStream) -> AudioStream:
	var copy := stream.duplicate()
	if copy is AudioStreamWAV:
		var wav := copy as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	elif copy is AudioStreamOggVorbis:
		(copy as AudioStreamOggVorbis).loop = true
	elif copy is AudioStreamMP3:
		(copy as AudioStreamMP3).loop = true
	return copy

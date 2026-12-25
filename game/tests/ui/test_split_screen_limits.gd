extends GutTest
## Split screen on the limits circuit (part 2, piece 7c): 2 and 4 local
## players, here driven by bots, round the bridge, the jumps, the pendulum,
## the head-on stretch and the fork. Each view's camera stays behind its own
## kart, keeps out of the road, the walls and the ball (piece 7b), and each
## view shows its own player's place.

const SESSION := preload("res://ui/race_session.tscn")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const MEDIUM: BotSkill = preload("res://input/bots/moyen.tres")
const RACE_SETTINGS := "user://test_reglages_course_limites.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RACE_SETTINGS))


## A race on the limits circuit, its `players` local players driven by bots.
func _session(players: int) -> Node3D:
	TuningStore.save_track(LIMITS.resource_path, RACE_SETTINGS)
	var session: Node3D = SESSION.instantiate()
	var sources: Array[InputSource] = []
	for player: int in players:
		sources.append(BotInputSource.new(MEDIUM))
	session.set("player_sources", sources)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", RACE_SETTINGS)
	session.set("touch_enabled", false)
	session.set("level", 1)
	session.set("laps", 1)
	add_child_autofree(session)
	return session


## Runs a whole lap, every camera moved after each tick as the screen would,
## and counts, per view, what its camera did and what its kart went through.
func _race(players: int) -> Dictionary:
	var session := _session(players)
	await wait_physics_frames(2)
	var track: Track = session.get("track")
	var race_manager: RaceManager = session.get("race_manager")
	var views: Array[PlayerView] = []
	views.assign(session.get("views"))
	var indices: Array[int] = []
	indices.assign(session.get("player_indices"))
	assert_eq(track.definition, LIMITS, "racing the limits circuit")
	assert_eq(views.size(), players)
	var space := track.get_world_3d().direct_space_state
	var radius := LIMITS.obstacles[0].ball_radius
	var seen := {"hidden": 0, "in_ball": 0, "far": 0, "wrong_place": 0}
	var features: Array[Dictionary] = []
	for player: int in players:
		features.append({"bridge": false, "air": false, "ball": false, "head_on": false, "fork": false})
	race_manager.stop()
	while race_manager.phase != RaceManager.Phase.FINISHED and race_manager.tick < Simulation.ticks(150.0):
		race_manager.step()
		for player: int in players:
			var view := views[player]
			var index := indices[player]
			var kart := view.kart
			view.camera._process(Simulation.DT)
			if race_manager.tick < Simulation.ticks(3.5):
				continue
			var pivot := kart.global_position + kart.global_basis.y.normalized() * ChaseCamera.PIVOT_HEIGHT
			var query := PhysicsRayQueryParameters3D.create(pivot, view.camera.global_position, PhysicsLayers.WORLD)
			if not space.intersect_ray(query).is_empty():
				seen.hidden += 1
			var apart := track.ball_centre(0).distance_to(view.camera.global_position)
			if apart < radius + 0.05:
				seen.in_ball += 1
			# Behind its own kart, not another's: the snap distance is the
			# farthest a camera is ever left from its kart.
			if view.camera.global_position.distance_to(kart.global_position) > ChaseCamera.SNAP_DISTANCE:
				seen.far += 1
			var met: Dictionary = features[player]
			met.bridge = met.bridge or kart.global_position.y > 8.0
			met.air = met.air or not kart.is_grounded()
			met.ball = met.ball or absf(race_manager.track_distance(index) - LIMITS.obstacles[0].distance) < 2.0
			met.fork = met.fork or race_manager.track_route(index) != 0
			var segment := track.path.segment_at(race_manager.track_distance(index))
			met.head_on = met.head_on or (race_manager.track_route(index) == 0
					and LIMITS.segments[segment].is_retrace())
		if race_manager.tick % 60 == 0 and race_manager.tick >= Simulation.ticks(3.5):
			for player: int in players:
				views[player].hud._process(1.0 / 60.0)
				views[player].race_hud._process(1.0 / 60.0)
				var place := race_manager.progress.places[indices[player]]
				if views[player].race_hud._place.text != "%s / 8" % RaceHud.place_name(place):
					seen.wrong_place += 1
	seen.finished = race_manager.phase == RaceManager.Phase.FINISHED
	seen.features = features
	return seen


func _check(players: int, seen: Dictionary) -> void:
	assert_true(seen.finished, "%d players: everyone home" % players)
	assert_eq(seen.hidden, 0, "no camera ever looks through the road, the bridge or a wall")
	assert_eq(seen.in_ball, 0, "no camera ever sits inside the ball")
	assert_eq(seen.far, 0, "every camera stays behind its own kart")
	assert_eq(seen.wrong_place, 0, "every view shows its own player's place")
	var features: Array[Dictionary] = []
	features.assign(seen.features)
	for player: int in players:
		var met := features[player]
		assert_true(met.bridge, "player %d went over the bridge" % (player + 1))
		assert_true(met.air, "player %d jumped" % (player + 1))
		assert_true(met.ball, "player %d passed by the pendulum" % (player + 1))
		assert_true(met.head_on, "player %d drove the head-on stretch" % (player + 1))
	var forked := features.any(func(met: Dictionary) -> bool: return met.fork)
	gut.p("%d players: %s" % [players, str(features)])
	assert_true(forked or players < 4, "at least one player took the western path")


func test_two_views_follow_their_karts_round_the_limits_circuit() -> void:
	var seen: Dictionary = await _race(2)
	_check(2, seen)


func test_four_views_follow_their_karts_round_the_limits_circuit() -> void:
	var seen: Dictionary = await _race(4)
	_check(4, seen)

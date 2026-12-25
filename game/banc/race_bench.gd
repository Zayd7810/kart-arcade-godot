class_name RaceBench
extends Node
## Runs the playable race scene once per scenario and samples real elapsed time.

signal scenario_started(session: Node3D)
signal finished(code: int, csv_path: String)

const OUTPUT_DIR: String = "user://banc"
const COLUMNS: String = "circuit,karts,qualite,graine,appareil,moteur_physique,rendu,pilote," + \
		"largeur_px,hauteur_px,chauffe_s,mesure_s,images,ticks,ips,mediane_ms,p95_ms,p99_ms," + \
		"images_gt_33_ms,images_gt_50_ms,pire_ms,pire_s_course,simulation_ms_tick," + \
		"tick_ms_estime,hors_simulation_ms_tick_estime,tick_f3_ms,rendu_cpu_ms_tick,rendu_gpu_ms_tick," + \
		RaceStepTiming.COLUMNS

var output_dir: String = OUTPUT_DIR
var quit_on_finish: bool = true

var _options: RaceBenchOptions
var _session: Node3D
var _manager: RaceManager
var _file: FileAccess
var _csv_path: String
var _index: int = 0
var _viewport: RID
var _headless: bool
var _go_usec: int
var _first_usec: int
var _end_usec: int
var _last_frame_usec: int
var _last_drawn: int
var _batch_start_usec: int
var _sample_tick: bool
var _ticks: int
var _sim_usec: int
var _step_parts := PackedInt64Array()
var _physics_usec: int
var _f3_total_ms: float
var _f3_samples: int
var _render_cpu_ms: float
var _render_gpu_ms: float
var _frames_ms: PackedFloat64Array
var _elapsed_ms: float
var _over_33: int
var _over_50: int
var _worst_ms: float
var _worst_at: float


func launch(args: PackedStringArray) -> void:
	_options = RaceBenchOptions.parse(args)
	if not _options.error.is_empty() or _options.scenarios.is_empty():
		_fail(_options.error)
		return
	var error := DirAccess.make_dir_recursive_absolute(output_dir)
	if error != OK:
		_fail("Creation du dossier CSV : " + error_string(error))
		return
	var date := Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")
	var filename := "%s_%d_%d.csv" % [date, OS.get_process_id(), Time.get_ticks_usec()]
	_csv_path = output_dir.path_join(filename)
	_file = FileAccess.open(_csv_path, FileAccess.WRITE)
	if _file == null or not _file.store_csv_line(COLUMNS.split(",")):
		_fail("Ecriture de l'en-tete CSV : " + _csv_path)
		return
	_headless = DisplayServer.get_name() == "headless"
	_viewport = get_viewport().get_viewport_rid()
	if not _headless:
		RenderingServer.viewport_set_measure_render_time(_viewport, true)
	get_tree().physics_frame.connect(_on_physics_frame)
	get_tree().process_frame.connect(_on_process_frame)
	_log("DEBUT %d %.3f %.3f" % [_options.scenarios.size(), _options.seconds, _options.warmup])
	_start_scenario()


func _start_scenario() -> void:
	_go_usec = 0
	_last_frame_usec = 0
	_last_drawn = Engine.get_frames_drawn()
	_batch_start_usec = 0
	_sample_tick = false
	_ticks = 0
	_sim_usec = 0
	_step_parts.resize(RaceStepTiming.Part.COUNT)
	_step_parts.fill(0)
	_physics_usec = 0
	_f3_total_ms = 0.0
	_f3_samples = 0
	_render_cpu_ms = 0.0
	_render_gpu_ms = 0.0
	_frames_ms = PackedFloat64Array()
	_elapsed_ms = 0.0
	_over_33 = 0
	_over_50 = 0
	_worst_ms = 0.0
	_worst_at = 0.0
	var scenario := _options.scenarios[_index]
	var scene := load("res://ui/race_session.tscn") as PackedScene
	_session = scene.instantiate() as Node3D
	_session.call("configure_bench", scenario)
	add_child(_session)
	_manager = _session.get("race_manager") as RaceManager
	_manager.step_timing = RaceStepTiming.new()
	_manager.race_started.connect(_on_race_started)
	_manager.step_profiled.connect(_on_step_profiled)
	scenario_started.emit(_session)


func _on_race_started() -> void:
	_go_usec = Time.get_ticks_usec()
	_first_usec = _go_usec + roundi(_options.warmup * 1000000.0)
	_end_usec = _first_usec + roundi(_options.seconds * 1000000.0)


func _on_physics_frame() -> void:
	if _go_usec == 0:
		return
	var now := Time.get_ticks_usec()
	_sample_tick = now >= _first_usec and now < _end_usec
	if _sample_tick and _batch_start_usec == 0:
		_batch_start_usec = now
	elif not _sample_tick:
		_close_physics_batch(now)


func _on_step_profiled() -> void:
	if _sample_tick:
		_ticks += 1
		_sim_usec += _manager.last_step_cost_usec
		for part: int in RaceStepTiming.Part.COUNT:
			_step_parts[part] += _manager.step_timing.usec[part]


func _on_process_frame() -> void:
	if _batch_start_usec == 0:
		return
	_close_physics_batch(Time.get_ticks_usec())
	# Godot exposes the peak full tick over its last reporting interval.
	var f3 := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	if f3 > 0.0:
		_f3_total_ms += f3 * 1000.0
		_f3_samples += 1


func _close_physics_batch(now: int) -> void:
	if _batch_start_usec != 0:
		_physics_usec += now - _batch_start_usec
		_batch_start_usec = 0


func _process(_delta: float) -> void:
	if _go_usec == 0:
		return
	var now := Time.get_ticks_usec()
	if now < _first_usec:
		return
	var drawn := Engine.get_frames_drawn()
	if _headless or drawn > _last_drawn:
		if _last_frame_usec != 0:
			_sample_frame(now)
		_last_drawn = drawn
		_last_frame_usec = now
	if now >= _end_usec:
		_go_usec = 0
		_finish_scenario.call_deferred()


func _sample_frame(now: int) -> void:
	var ms := (now - _last_frame_usec) / 1000.0
	if ms <= 0.0:
		return
	_frames_ms.append(ms)
	_elapsed_ms += ms
	_over_33 += int(ms > 33.0)
	_over_50 += int(ms > 50.0)
	if ms > _worst_ms:
		_worst_ms = ms
		_worst_at = (now - _go_usec) / 1000000.0
	if not _headless:
		_render_cpu_ms += RenderingServer.get_frame_setup_time_cpu() \
				+ RenderingServer.viewport_get_measured_render_time_cpu(_viewport)
		_render_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(_viewport)


func _finish_scenario() -> void:
	if _frames_ms.is_empty() or _ticks == 0:
		_fail("Aucune mesure exploitable pour le scenario %d" % (_index + 1))
		return
	var scenario := _options.scenarios[_index]
	var quality := scenario.quality_label()
	var resolution := DisplayServer.window_get_size()
	var renderer := RenderingServer.get_current_rendering_method()
	var driver := RenderingServer.get_current_rendering_driver_name()
	var model := OS.get_model_name()
	var engine := String(ProjectSettings.get_setting("physics/3d/physics_engine"))
	var fps := _frames_ms.size() * 1000.0 / _elapsed_ms
	_frames_ms.sort()
	var median := _percentile(0.50)
	var p95 := _percentile(0.95)
	var p99 := _percentile(0.99)
	var sim := _sim_usec / (1000.0 * _ticks)
	var physics := _physics_usec / (1000.0 * _ticks)
	var other := maxf(0.0, physics - sim)
	var f3 := _optional_ms(_f3_total_ms, _f3_samples)
	var cpu := _optional_ms(_render_cpu_ms, _ticks)
	var gpu := _optional_ms(_render_gpu_ms, _ticks)
	var row := PackedStringArray([scenario.track, str(scenario.karts), quality, str(_manager.race_seed),
		model, engine, renderer, driver, str(resolution.x), str(resolution.y), "%.3f" % _options.warmup,
		"%.3f" % (_elapsed_ms / 1000.0), str(_frames_ms.size()), str(_ticks), "%.2f" % fps,
		"%.3f" % median, "%.3f" % p95, "%.3f" % p99, str(_over_33), str(_over_50),
		"%.3f" % _worst_ms, "%.3f" % _worst_at, "%.3f" % sim, "%.3f" % physics, "%.3f" % other,
		f3, cpu, gpu])
	var part_labels := RaceStepTiming.COLUMNS.split(",")
	var breakdown := PackedStringArray()
	for part: int in RaceStepTiming.Part.COUNT:
		var mean := "%.3f" % (_step_parts[part] / (1000.0 * _ticks))
		row.append(mean)
		breakdown.append("%s %s" % [part_labels[part].trim_suffix("_ms_tick"), mean])
	if not _file.store_csv_line(row):
		_fail("Ecriture du scenario dans " + _csv_path)
		return
	_file.flush()
	_log(("RESULTAT %s %d karts %s | %.2f i/s | ms/img mediane %.3f p95 %.3f p99 %.3f | " +
		">33 ms %d >50 ms %d | pire %.3f ms a %.3f s | " +
		"ms/tick simu %.3f tick estime %.3f hors simu %.3f F3 %s | rendu CPU %s GPU %s | " +
		"%s / %s / %s / %s / %dx%d | ms/tick %s") % [scenario.track, scenario.karts, quality, fps, median,
		p95, p99, _over_33, _over_50, _worst_ms, _worst_at, sim, physics, other,
		f3 if not f3.is_empty() else "-", cpu if not cpu.is_empty() else "-",
		gpu if not gpu.is_empty() else "-", model, engine, renderer, driver, resolution.x, resolution.y,
		" ".join(breakdown)])
	_session.free()
	_session = null
	_manager = null
	_index += 1
	if _index < _options.scenarios.size():
		_start_scenario()
	else:
		_file.close()
		_file = null
		_log("FIN " + _csv_path.get_file())
		_complete(0)


func _percentile(fraction: float) -> float:
	var rank := (_frames_ms.size() - 1) * fraction
	return lerpf(_frames_ms[floori(rank)], _frames_ms[ceili(rank)], fposmod(rank, 1.0))


func _optional_ms(total: float, count: int) -> String:
	return "%.3f" % (total / count) if total > 0.0 and count > 0 else ""


func _log(message: String) -> void:
	print("BANC %s %s" % [_options.run_id, message])


func _fail(message: String) -> void:
	_log("ERREUR " + message)
	_complete(1)


func _complete(code: int) -> void:
	set_process(false)
	if get_tree().physics_frame.is_connected(_on_physics_frame):
		get_tree().physics_frame.disconnect(_on_physics_frame)
		get_tree().process_frame.disconnect(_on_process_frame)
	if not _headless and _viewport.is_valid():
		RenderingServer.viewport_set_measure_render_time(_viewport, false)
	if _session != null:
		_session.queue_free()
	if _file != null:
		_file.close()
		_file = null
	finished.emit(code, _csv_path)
	if quit_on_finish:
		get_tree().quit(code)

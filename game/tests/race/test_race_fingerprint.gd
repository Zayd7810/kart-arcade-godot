extends GutTest
## Checks repeatability and the Lab path on a short race. The eight full
## races are checked separately by scripts/empreinte-courses.cmd.

const Fingerprint := preload("res://core/race_fingerprint.gd")
const Lab := preload("res://tests/support/race_lab.gd")

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _is_hex_64(text: String) -> bool:
	if text.length() != 64:
		return false
	for i: int in text.length():
		if not "0123456789abcdef".contains(text[i]):
			return false
	return true


func test_short_race_fingerprint_is_repeatable_and_matches_lab_build() -> void:
	var runner := Fingerprint.new()
	assert_eq(Fingerprint.references().size(), 8)
	var circuit := Fingerprint.CIRCUIT.duplicate() as TrackDef
	circuit.laps = 1
	var ref := Fingerprint.Reference.new("course courte", Lab.MEDIUM, 1, null, false, 2, circuit)

	var first: String = await runner.fingerprint_race(self, get_tree(), ref)
	var prefix := "%s : " % ref.name
	assert_true(first.begins_with(prefix))
	var parts := first.substr(prefix.length()).split(" ticks, ")
	assert_eq(parts.size(), 2)
	if parts.size() == 2:
		assert_gt(parts[0].to_int(), 0)
		assert_true(_is_hex_64(parts[1]))

	var second: String = await runner.fingerprint_race(self, get_tree(), ref)
	assert_eq(second, first, "running the same short race twice produces identical lines")

	_race = Lab.build(self, Lab.bots(ref.karts, ref.skill), ref.race_seed, ref.rules, ref.circuit)
	_race.manager.slipstream_enabled = false
	_race.manager.items.family_choice = RaceItems.FamilyChoice.BY_PLACE
	await wait_physics_frames(2)
	_race.manager.start_race()
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	var last := _race.manager.go_tick + Simulation.ticks(90.0 * _race.manager.progress.laps)
	while _race.manager.phase != RaceManager.Phase.FINISHED and _race.manager.tick < last:
		_race.manager.step()
		hashing.update(var_to_bytes(Fingerprint.tick_data(_race.manager, _race.karts, false)))
	assert_eq(_race.manager.phase, RaceManager.Phase.FINISHED, "the short race reaches the finish")
	var lab_line := "%s : %d ticks, %s" % [ref.name, _race.manager.tick, hashing.finish().hex_encode()]
	_race.dispose()
	_race = null
	await wait_physics_frames(1)
	assert_eq(lab_line, first, "RaceFingerprint matches Lab.build + tick_data")

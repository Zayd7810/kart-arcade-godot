extends GutTest
## Cost of the driving simulation (docs §7): time per tick for 8 and 12 karts
## driving on flat ground. The figure is printed for the record; the bound only
## catches a blow-up, since the real budget is measured on the phone.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

const MEASURED_TICKS: int = 600


func _milliseconds_per_tick(kart_count: int) -> float:
	var world := Node3D.new()
	add_child_autofree(world)
	Track.ground(world)
	await wait_physics_frames(2)
	var karts: Array[Kart] = []
	var inputs: Array[KartInput] = []
	for i: int in kart_count:
		karts.append(Lab.spawn(world, Vector3((i % 4) * 40.0 - 60.0, 0.0, (i / 4) * 40.0)))
		var steer := -1.0 + 2.0 * i / maxf(kart_count - 1, 1)
		inputs.append(KartInput.create(1.0, 0.0, steer, i % 3 == 0))
	for tick: int in 60:
		for k: int in kart_count:
			karts[k].simulate(inputs[k])
	var start := Time.get_ticks_usec()
	for tick: int in MEASURED_TICKS:
		for k: int in kart_count:
			karts[k].simulate(inputs[k])
	return (Time.get_ticks_usec() - start) / 1000.0 / MEASURED_TICKS


func test_twelve_karts_cost_far_less_than_a_tick() -> void:
	var eight: float = await _milliseconds_per_tick(8)
	var twelve: float = await _milliseconds_per_tick(12)
	gut.p("Simulation de conduite sur PC : %.3f ms par tick pour 8 karts, %.3f ms pour 12 (un tick dure 16,7 ms)"
			% [eight, twelve])
	assert_lt(twelve, 4.0, "12 karts must cost far less than a 16.7 ms tick on PC")

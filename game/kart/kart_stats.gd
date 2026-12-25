class_name KartStats
extends Resource
## Driving settings of one kind of kart (docs §4.2). Units: metres, seconds,
## m/s, m/s², radians per second, degrees for angles named so.
## The defaults below are the balanced kart; each .tres in kart/stats/ only
## stores what differs from them. The ranges also bound the sliders of the
## in-game settings menu.

@export var display_name: String = "Équilibré"
## Shown on the deck/kart selection screen under the Kart row.
@export_multiline var description: String = "Polyvalent : bon équilibre entre vitesse, accélération et virage."

@export_group("Chassis")
## Collision box: width, height, length.
@export var chassis_size: Vector3 = Vector3(1.2, 0.5, 1.8)
## In a kart to kart contact, the heavier kart is pushed less and keeps more
## of its speed (KartContacts). Only the ratio between karts matters, so
## weight is set per kart type in its resource, with no slider in the menu.
@export var weight: float = 1.0

@export_group("Engine")
@export_range(5.0, 60.0, 0.5) var max_speed: float = 30.0
## Push at standstill. It fades as the speed nears max_speed.
@export_range(1.0, 80.0, 0.5) var acceleration: float = 23.0
## Shape of that fade: higher keeps the push strong for longer.
@export_range(0.5, 6.0, 0.1) var acceleration_curve: float = 2.0
@export_range(0.0, 30.0, 0.5) var coast_deceleration: float = 4.5
@export_range(1.0, 100.0, 0.5) var brake_deceleration: float = 34.5
@export_range(1.0, 30.0, 0.5) var reverse_max_speed: float = 9.0
@export_range(1.0, 40.0, 0.5) var reverse_acceleration: float = 14.0
## Speed shed per second while above the current cap (boost over, grass).
@export_range(1.0, 60.0, 0.5) var over_speed_deceleration: float = 14.0

@export_group("Steering")
@export_range(0.5, 6.0, 0.05) var turn_rate: float = 2.55
## Below this speed the steering fades, down to nothing at standstill.
@export_range(0.5, 20.0, 0.5) var turn_full_speed: float = 6.0
## Share of turn_rate left at top speed.
@export_range(0.2, 1.5, 0.05) var high_speed_turn_factor: float = 0.75
## How fast the applied steering follows the stick, in full deflections per second.
@export_range(1.0, 30.0, 0.5) var steer_response: float = 8.0

@export_group("Grip")
## How fast the motion lines up with where the kart points (per second).
## Lower lets the kart slide more in turns.
@export_range(0.5, 60.0, 0.5) var grip: float = 21.0
## Hardest sideways push the tyres give. It also caps the turn rate at speed:
## past it the kart runs wide rather than spinning out.
@export_range(5.0, 150.0, 1.0) var max_grip: float = 66.0

@export_group("Drift")
@export_range(3.0, 40.0, 0.5) var drift_min_speed: float = 14.0
## A drift starts if a side is chosen within this time after pressing.
@export_range(0.0, 1.0, 0.05) var drift_entry_window: float = 0.25
## Turn rate toward the drift side with the stick centred.
@export_range(0.2, 5.0, 0.05) var drift_turn_rate: float = 1.3
## The stick tightens (inward) or widens (outward) the drift by this much.
## With the defaults a drift at speed spans from a hairpin (about 11 m of
## radius, stick inward) to a sweeping curve (over 100 m, stick outward).
@export_range(0.0, 3.0, 0.05) var drift_steer_range: float = 1.1
## Angle between where the kart points and where it goes, in a drift
## (degrees). A tighter drift adds a little to it.
@export_range(0.0, 60.0, 1.0) var drift_slip_angle: float = 18.0
## How fast the slide settles at that angle (per second).
@export_range(1.0, 40.0, 0.5) var drift_grip: float = 11.5
## Share of the drift entry slide built by turning the nose inward rather
## than swinging the path outward (0: legacy outward swing, 1: nose turns inward).
@export_range(0.0, 1.0, 0.05) var drift_entry_nose_share: float = 1.0
## Speed a drift costs per second, on top of the engine's own limits.
@export_range(0.0, 20.0, 0.5) var drift_drag: float = 3.5
## Charge gained per second is 1, plus this bonus at full inward steering.
@export_range(0.0, 2.0, 0.05) var drift_tight_bonus: float = 0.6
@export_range(0.1, 10.0, 0.05) var drift_level_1_charge: float = 0.8
@export_range(0.1, 10.0, 0.05) var drift_level_2_charge: float = 1.6
## Set it out of reach to keep two levels only.
@export_range(0.1, 10.0, 0.05) var drift_level_3_charge: float = 2.6
@export_range(0.0, 3.0, 0.05) var mini_turbo_1_duration: float = 0.35
@export_range(0.0, 3.0, 0.05) var mini_turbo_2_duration: float = 0.7
@export_range(0.0, 3.0, 0.05) var mini_turbo_3_duration: float = 1.1
## A jump longer than this ends the drift without a mini-turbo.
@export_range(0.0, 2.0, 0.05) var drift_max_air_time: float = 0.5

@export_group("Boost")
@export_range(0.0, 30.0, 0.5) var boost_speed_bonus: float = 8.0
@export_range(1.0, 120.0, 1.0) var boost_acceleration: float = 52.0

@export_group("Hits")
## Speed shed per second while spinning out after a hit (items).
@export_range(1.0, 80.0, 0.5) var spin_deceleration: float = 25.5

@export_group("Suspension")
## Gap between the bottom of the chassis and the ground, at rest.
@export_range(0.05, 1.0, 0.01) var ride_height: float = 0.3
## The ground still counts as under the wheels this far beyond ride_height.
@export_range(0.05, 2.0, 0.01) var max_extension: float = 0.45
## Height of the ray origins above the chassis bottom, inside the box.
@export_range(0.0, 1.0, 0.01) var ray_origin_height: float = 0.2
@export_range(10.0, 2000.0, 5.0) var suspension_stiffness: float = 300.0
@export_range(0.0, 100.0, 0.5) var suspension_damping: float = 24.0
## Share of the downward speed absorbed on landing.
@export_range(0.0, 1.0, 0.05) var landing_absorption: float = 0.5
## Steeper surfaces are walls, not ground (degrees).
@export_range(10.0, 80.0, 1.0) var max_ground_angle: float = 75.0
## How fast the kart tilts to match the ground (per second).
@export_range(1.0, 60.0, 0.5) var ground_align_rate: float = 12.0
## From this speed on (m/s), a road leaning across (a banked turn) no longer
## pulls the kart sideways down its lean; slower, it slides down a little,
## the most when stopped.
@export_range(1.0, 60.0, 0.5) var lean_hold_speed: float = 15.0

@export_group("Hold")
## On a road that holds (TrackSegment.stick: loops, walls), the speed along
## it (m/s) from which its hold carries the kart's whole weight. The hold
## grows as the square of the speed (half this speed holds a quarter of the
## weight): too slow, the kart floats away from the road, then falls. 0
## holds at any speed.
@export_range(0.0, 40.0, 0.5) var stick_speed: float = 15.0

@export_group("Air")
@export_range(1.0, 80.0, 0.5) var gravity: float = 25.0
## How fast the kart levels out in the air (per second).
@export_range(0.0, 20.0, 0.5) var air_align_rate: float = 3.0
@export_range(0.0, 1.0, 0.05) var air_steer_factor: float = 0.3
## Share of the kart's turn in the air that bends its path too (0: the kart
## only pivots, 1: the path follows its nose). Speed is kept either way.
@export_range(0.0, 1.0, 0.05) var air_carve: float = 0.5
## Share of the horizontal speed lost per second in the air.
@export_range(0.0, 1.0, 0.01) var air_drag: float = 0.1

@export_group("Walls")
## Speed lost along the wall on a head-on hit; grazing hits cost far less.
@export_range(0.0, 1.0, 0.05) var wall_friction: float = 0.35
## Share of the impact speed sent back.
@export_range(0.0, 1.0, 0.05) var wall_bounce: float = 0.2
## Share of a nose-in angle straightened out per tick against a wall, so a
## scrape turns the kart along the wall instead of grinding into it.
@export_range(0.0, 1.0, 0.05) var wall_align: float = 0.25

@export_group("Appearance")
## Visual-only proportions of the kart mesh (collision box chassis_size is unchanged).
@export var visual_body_scale: Vector3 = Vector3.ONE
## x scales wheel radius, y scales wheel width (wheel bottom stays flush with ground).
@export var visual_wheel_scale: Vector2 = Vector2.ONE
## Visual-only proportions of the rear spoiler.
@export var visual_wing_scale: Vector3 = Vector3.ONE
## Colour of the rear spoiler / trim accent, keeping body_color for player identity.
@export var visual_trim_color: Color = Color(0.15, 0.15, 0.17)


## `count` kart types of `types`, dealt from `deal_seed` like characters and
## bot decks (CharacterDef.deal): shuffled pack dealt evenly.
static func deal(types: Array[KartStats], count: int, deal_seed: int) -> Array[KartStats]:
	var dealt: Array[KartStats] = []
	if types.is_empty():
		return dealt
	var rng := RandomNumberGenerator.new()
	rng.seed = deal_seed
	var pack: Array[KartStats] = []
	while dealt.size() < count:
		if pack.is_empty():
			pack = types.duplicate()
			for i: int in range(pack.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var kept := pack[i]
				pack[i] = pack[j]
				pack[j] = kept
		dealt.append(pack.pop_back())
	return dealt


## Mini-turbo level (0 to 3) reached by a drift charge.
func drift_level_for(charge: float) -> int:
	if charge >= drift_level_3_charge:
		return 3
	if charge >= drift_level_2_charge:
		return 2
	if charge >= drift_level_1_charge:
		return 1
	return 0


func mini_turbo_duration(level: int) -> float:
	match level:
		1:
			return mini_turbo_1_duration
		2:
			return mini_turbo_2_duration
		3:
			return mini_turbo_3_duration
	return 0.0

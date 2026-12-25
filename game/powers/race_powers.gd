class_name RacePowers
extends RefCounted
## The socket ("la prise", docs §5.3) items and ultis plug into, run by the
## referee (RaceManager.powers). A power (PowerDef) goes off here when its
## kart uses it (fire(): the item in hand, later the ulti), brick by brick
## (PowerEffect). All that bricks share is here, so that a new brick is
## coded once and its variants are files:
## - when: at once, after a charge (PowerDef.charge_time), or again every so
##   often for a while (PowerEffect.repeat_for);
## - who: the kart itself, the karts around it, all the others, those ahead
##   in the race (targets()), a shot or a spot on the track (the hazards);
## - the gate: every effect on another kart goes through strike(), where
##   the kart's defences answer (safe from its own hazard for a moment,
##   untouchable, effects lasting on it that guard it), so that a shield
##   stops attacks invented after it, too;
## - the memory: effects under way on each kart (RunningEffect, kept in
##   KartState), counted down here every tick;
## - what bricks put on the track: hazards, clouds (the Rain) and walls
##   (the Wall).
## Nothing here draws a random number: everything follows from the karts,
## so a race stays determined by its seed and the inputs. Out of a race,
## nothing goes off.
##
## Hazards: one that moves runs along the road at its own speed (TrackPath),
## keeping its place across the road but drifting back onto it when sent
## from off the road. One that does not lies where it was dropped. One that
## is thrown first flies in an arc to where it lands along the road,
## touching nothing, and lies harmless for ARM_TIME (a kart it lands on
## drives off it); then it is like the others. The first kart a hazard
## touches is struck; one with a blast explodes instead, then or at the end
## of its time, and strikes every kart near. Two hazards that meet destroy
## each other, so a trap dropped behind stops a projectile coming, unless
## they are the same kart's (the shots of a triple projectile follow one
## another). One stopped by a shield as it ran along the road runs back the
## way it came, the shielded kart's now (send_back()).
##
## Clouds (CloudEffect, the Rain): one lies over a stretch of road, part of
## its width, ahead of the kart it was aimed at, or hangs over that kart
## (a strong version, no way round it). It forms for a moment, its shadow on
## the ground, then wets what is under it until its end. A kart under it
## once it is wet goes through the gate once (strike()): a shield stops it,
## and the kart stays dry under that cloud; untouchable, the kart is tried
## again at the next tick. Once wet, the kart slides (the brick's levers)
## while it stays under the cloud, and a moment after (CloudEffect.wet_after).
## Wet by two clouds at once, a kart slides as much as under one (rain does
## not add up). The kart that sent a cloud is never wet by it.
##
## Walls (WallEffect, the Wall): one stands across part of the road, behind
## the kart that put it, for a while or a number of chocs. Every kart butts
## against it, worked out here like the pendulum (ObstacleContacts), never
## by the physics engine (bump_walls(), called by the referee once the karts
## moved and pushed each other apart): a kart cannot go through it, but for
## a ghost. A kart that runs into it (a choc: closing on it fast, not
## touching it the tick before, not spinning) goes through the gate, unless
## the wall is its own: if the choc lands, it keeps WallEffect.speed_kept
## of its speed, turned along the wall (toward its nearer end when it came
## straight at it), with no spin-out, and slides past the wall's end
## (faster if it needs it, never faster than it came); otherwise (a
## shield, an untouchable kart) it keeps all its speed, turned so. A hazard running along the
## road that touches a wall stops there (one with a blast explodes). Each
## choc, of a kart or a hazard, wears the wall down; it is gone once it
## took WallEffect.hits of them, or at the end of its time.

## The effect sent at kart `slot_index` by kart `by_slot` (-1: nobody's)
## landed: a hazard or a blast hit it, or a brick reached it.
signal kart_hit(slot_index: int, by_slot: int)
## What kart `by_slot` sent at kart `slot_index` was stopped by an effect
## guarding it.
signal strike_stopped(slot_index: int, by_slot: int)
## `hazard` exploded where it lies (it is gone); the karts it caught are
## told by kart_hit, right after.
signal hazard_exploded(hazard: Hazard)
signal hazard_bounced(hazard: Hazard)
## What kart `by_slot` sent at kart `slot_index` landed, but is no hit
## (PowerEffect.counts_as_hit(): rain): nothing for the gauges.
signal kart_reached(slot_index: int, by_slot: int, power: PowerDef)

## Cosmetic departure and arrival of an authorized road teleport.
signal kart_teleported(slot_index: int, from: Transform3D, to: Transform3D, color: Color)
## Sent when another kart rewinds `victim` 3 s back (Rembobinage).
signal kart_rewound(victim: int, source: int, from: Transform3D, to: Transform3D, power: PowerDef)
## Place swap between `caster` and `target` (each at the other's old pose).
signal kart_swapped(caster: int, target: int, caster_from: Transform3D, target_from: Transform3D, color: Color)
## Place swap stopped by a shield (`shielded` true) or passed through an untouchable kart.
signal swap_blocked(caster: int, target: int, shielded: bool)
signal swap_cancelled(caster: int, target: int, by_ghost: bool)
signal potato_warning(where: Vector3)
signal potato_exploded(where: Vector3)
## Isolation duel started between `caster` and `target`.
signal isolation_started(caster: int, target: int, power: PowerDef)
## Isolation duel ended with `winner` ahead of `loser` (-1, -1 on draw/finish).
signal isolation_ended(winner: int, loser: int, power: PowerDef)
signal duel_shot_fired(slot_index: int, power: PowerDef)
## A Flash ball burst at `where`.
signal flash_exploded(where: Vector3, color: Color)

## Who a brick reaches, from the kart that used the power.
enum Target {
	## The kart itself.
	SELF,
	## Every other kart still racing within a radius of it.
	AROUND,
	## Every other kart still racing.
	OTHERS,
	## Every kart ahead of it in the race, still racing.
	AHEAD,
	## The kart just ahead of it in the race, if still racing.
	NEXT_AHEAD,
	## The kart currently leading the race, if still racing and not the caster.
	LEADER,
	## The kart just ahead at any distance, or just behind if in 1st.
	AHEAD_OR_BEHIND,
}

## What strike() came to.
enum Outcome {
	## The kart was not touched: the effect went through it.
	PASSED,
	## An effect guarding the kart stopped it.
	STOPPED,
	## It landed.
	LANDED,
}


class Hazard:
	## Unique within the race, for the visuals.
	var id: int = 0
	## The brick that put it there, and the power it belongs to.
	var effect: HazardEffect
	var power: PowerDef
	## Kart that put it on the track, or sent it back with a shield.
	var owner: int = -1
	## Its owner goes through it until this tick: a moment after putting it
	## on the track, for good once it sent it back.
	var owner_safe_until: int = 0
	var position := Vector3.ZERO
	## Where it was at the start of the tick (the swept path is checked).
	var previous := Vector3.ZERO
	## Moving ones: where along the centre line and across the road, on
	## which route (TrackPath.locate: the loop, or a fork's branch), and
	## which way round they run (+1 forward, -1 backward). Thrown ones:
	## where they land.
	var along: float = 0.0
	var offset: float = 0.0
	var route: int = 0
	var direction: float = 0.0
	## Rear launches stay on the launch ribbon and only touch that ribbon.
	var aimed_back: bool = false
	## Rolling shot: unit heading in the road plane and remaining wall bounces.
	var heading := Vector3.ZERO
	var bounces_left: int = 0
	## Boomerang: karts already hit in this pass.
	var returning: bool = false
	var pass_hits := PackedInt32Array()
	## Seeker: the kart locked at launch, on the shot's route.
	var target_index: int = -1
	var target_decoy: Decoy
	var seeker_coasting: bool = false
	var born_tick: int = 0
	var end_tick: int = 0
	## Thrown ones: where they left from and where they land, at land_tick.
	## The others are on the ground from born_tick.
	var launch := Vector3.ZERO
	var landing := Vector3.ZERO
	var land_tick: int = 0
	## For a slippery patch: ground normal and the outcome of each kart's
	## current crossing (0 outside or untouched, 1 sliding, 2 shielded).
	var ground_normal := Vector3.UP
	var crossings := PackedByteArray()
	## Non-zero when thrown by a Clone so it stays briefly safe for that Clone.
	var clone_id: int = 0


class Decoy:
	var id: int
	var power: PowerDef
	var brick: DecoyEffect
	var owner: int
	var end_tick: int
	var along: float
	var route: int
	var offset: float
	var speed: float
	var rest_height: float
	var size: Vector3
	var frame: Transform3D
	var previous: Vector3


## A bot-driven Clone on the road that inherits Decoy luring while holding and
## launching items independently of RaceProgress and RaceItems.held.
class Clone extends Decoy:
	var effect: CloneEffect
	var born_tick: int = 0
	var line: RacingLine
	var line_index: int = 0
	var boost_ticks: int = 0
	var star_ticks: int = 0
	var slip_ticks: int = 0
	var lateral_velocity: float = 0.0
	var invulnerable_until: int = 0
	var held_item: ItemDef = null
	var item_uses_left: int = 0
	var item_ready_tick: int = 0
	var item_wait_until: int = 0
	var items_fired: int = 0

	func take_item(item: ItemDef, tick: int, roulette_time: float) -> void:
		held_item = item
		item_uses_left = item.uses if item != null else 0
		item_ready_tick = tick + Simulation.ticks(roulette_time)
		var wait_s := 2.5
		if item != null and item.bot_wait_max > 0.0:
			wait_s = minf(item.bot_wait_max, 2.5)
		item_wait_until = item_ready_tick + maxi(1, Simulation.ticks(wait_s))


## A cloud of a CloudEffect: over a stretch of road, or over a kart.
class Cloud:
	## Unique within the race (with the hazards'), for the visuals and the bots.
	var id: int = 0
	var effect: CloudEffect
	var power: PowerDef
	## Kart that sent it: never wet by it.
	var owner: int = -1
	## Kart it hangs over (CloudEffect.over_kart); -1 when it lies over the road.
	var over: int = -1
	## Lying over the road: from `along` (its near end, on route `route`,
	## TrackPath.locate) for `span` metres of centre line, across the road
	## from `low` to `high` (TrackPath.lateral_offset).
	var along: float = 0.0
	var span: float = 0.0
	var route: int = 0
	var low: float = 0.0
	var high: float = 0.0
	## Frames of the centre line every few metres along it, near end first.
	var frames: Array[Transform3D] = []
	var born_tick: int = 0
	## Wet from this tick (formed), gone at end_tick.
	var wet_tick: int = 0
	var end_tick: int = 0
	## Per kart: 0 not reached yet, 1 wet by it (the strike landed), 2
	## spared (a shield stopped it): it stays dry under it.
	var reached := PackedByteArray()


## A wall of a WallEffect: across part of the road, behind the kart that
## put it.
class Wall:
	## Unique within the race (with the hazards' and clouds'), for the
	## visuals and the bots.
	var id: int = 0
	var effect: WallEffect
	var power: PowerDef
	## Kart that put it there.
	var owner: int = -1
	## Where it stands: `along` metres of centre line on route `route`
	## (TrackPath.locate), across the road from `low` to `high`
	## (TrackPath.lateral_offset).
	var along: float = 0.0
	var route: int = 0
	var low: float = 0.0
	var high: float = 0.0
	## Middle of its foot, on the road, turned as the centre line there:
	## x across the road (to its right), y up, z back along it.
	var frame := Transform3D.IDENTITY
	var born_tick: int = 0
	var end_tick: int = 0
	## Chocs it takes before it is gone.
	var hits_left: int = 0
	## Per kart: 1 when it touched the wall at the last tick (a kart pressed
	## against it makes no new choc).
	var touching := PackedByteArray()

	## Half its width across the road.
	func half_width() -> float:
		return (high - low) * 0.5


class GiantZone:
	var id: int = 0
	var effect: GiantEffect
	var power: PowerDef
	var owner: int = -1
	var end_tick: int = 0
	## Per kart: 0 not reached yet, 1 crushed, 2 stopped by a shield.
	var reached := PackedByteArray()


class ShrinkZone:
	var id: int = 0
	var effect: ShrinkEffect
	var power: PowerDef
	var owner: int = -1
	var end_tick: int = 0
	## Per kart: 1 when it touched this shrunk kart at the last tick.
	var touching := PackedByteArray()


## An entry-exit portal pair opened by RiftEffect on the road.
class Rift:
	var id: int = 0
	var effect: RiftEffect
	var power: PowerDef
	var owner: int = -1
	var along: float = 0.0
	var exit_along: float = 0.0
	var route: int = 0
	var low: float = 0.0
	var high: float = 0.0
	var exit_offset: float = 0.0
	var frame := Transform3D.IDENTITY
	var exit_frame := Transform3D.IDENTITY
	var born_tick: int = 0
	var end_tick: int = 0
	var crossed := PackedByteArray()

	func half_width() -> float:
		return (high - low) * 0.5


## An effect on its way to a kart, at the gate: who sent it, what lands if
## nothing stops it, and the hazard it comes with (null for none).
class Strike:
	var source: int = -1
	var power: PowerDef
	var effect: PowerEffect
	var hazard: Hazard

	func _init(p_source: int, p_power: PowerDef, p_effect: PowerEffect, p_hazard: Hazard = null) -> void:
		source = p_source
		power = p_power
		effect = p_effect
		hazard = p_hazard


## Further apart in height than this, nothing touches (a kart in the air).
const HEIGHT_CLEARANCE: float = 1.2
## Room left between the kart's end and a hazard it puts on the track.
const LAUNCH_GAP: float = 0.3
## Road a wall leaves at least between each of its ends and the road's
## edge: a kart's way round, on both sides (a sliver at the edge sent karts
## that hit the wall into a corner).
const WALL_EDGE_ROOM: float = 4.0
## How fast a moving hazard sent from off the road drifts back onto it.
const LATERAL_RATE: float = 6.0
## How fast a moving hazard falls when the ground drops away (end of a ramp).
const FALL_SPEED: float = 10.0
## A moving hazard looks for the ground this far above it (ramps climb).
const GROUND_SEARCH: float = 2.5
## Most hazards on the track at once: past that, the oldest goes.
const MAX_HAZARDS: int = 32
## A thrown hazard lies harmless this long after it lands.
const ARM_TIME: float = 0.3
## How high a thrown hazard flies over the straight line to where it lands.
const THROW_HEIGHT: float = 4.0
## Most clouds at once: past that, the oldest goes.
const MAX_CLOUDS: int = 16
## A cloud over the road keeps a frame of the centre line about every this
## many metres along it.
const CLOUD_STEP: float = 3.0
## A kart is under a cloud with its centre this far past its side edges at
## most, and from this far below the road to this far above it (the rain
## falls on a kart in the air, not on a road crossing below or above).
const CLOUD_TOUCH: float = 0.3
const CLOUD_BELOW: float = 1.5
const CLOUD_ABOVE: float = 4.0
## Most walls at once: past that, the oldest goes.
const MAX_WALLS: int = 16
## Closing on a wall faster than this (m/s), a kart runs into it (a choc);
## slower, it only butts against it.
const WALL_HIT_SPEED: float = 4.0
## Most a kart is moved per tick out of a wall (as ObstacleContacts).
const WALL_MAX_SHIFT: float = 0.6
## A kart that ran into the end of a wall nearly straight, its speed along
## it under this share of its speed, is turned along the road, the way it
## faces.
const WALL_STRAIGHT: float = 0.25
## Speed away from the wall a kart that ran into it gets (m/s), so that it
## does not stick to it.
const WALL_REBOUND: float = 1.0
## A kart that ran into a wall slides along it at least fast enough to get
## this far past its end (_deflect()).
const WALL_CLEARANCE: float = 0.6
## Running into a face of a wall, a kart is turned toward the wall's nearer
## end, unless its speed along the face toward the other end is more than
## this share of its speed (it came along the face).
const WALL_GLANCING: float = 0.7
## A wall reaches this far under the road (a kart's centre dipping on a
## bump); a kart whose underside is above the wall's top goes over it.
const WALL_BELOW: float = 1.5

## The race, while one runs; null otherwise.
## Clients advance kart effects and collide with the walls sent by the host.
var authoritative: bool = true
var remote_world_tick: float = -1.0
signal kart_operation(index: int, action: KartAction, args: Array)
enum KartAction { BOOST, SPIN, CONTACT, TELEPORT, KEEP_EFFECT, END_EFFECT, RESPAWN, CHARGE, REWIND, REPEAT }
signal marked_track_impact(index: int)
var remote_input: Callable
var with_driver_pose: Callable

var race: RaceManager
signal clone_spawned(owner: int)
signal clone_destroyed(owner: int, by_slot: int)

var hazards: Array[Hazard] = []
var clouds: Array[Cloud] = []
var flashes: Array[VisionEffect.FlashBall] = []
var walls: Array[Wall] = []
var rifts: Array[Rift] = []
var hooks: Array[GrappleEffect.Hook] = []
var decoys: Array[Decoy] = []
var clones: Array[Clone] = []
var giants: Array[GiantZone] = []
var shrinks: Array[ShrinkZone] = []

var _next_id: int = 1
var _next_decoy_id: int = 1
var _ray := PhysicsRayQueryParameters3D.new()
var _drunk_steers: Array[Array] = []
var _expiring_isolation: Array[Dictionary] = []


func _init() -> void:
	_ray.collision_mask = PhysicsLayers.WORLD
	_ray.hit_back_faces = false


## Readies the socket for a race of `p_race`: no hazard on the track (the
## karts, put on the grid, have no effect under way).
func begin(p_race: RaceManager) -> void:
	race = p_race
	hazards.clear()
	clouds.clear()
	flashes.clear()
	walls.clear()
	rifts.clear()
	hooks.clear()
	decoys.clear()
	clones.clear()
	giants.clear()
	shrinks.clear()
	_expiring_isolation.clear()
	_ray.collision_mask = PhysicsLayers.WORLD
	_drunk_steers.clear()
	_next_id = 1
	_next_decoy_id = 1


## No more race: hazards and every effect under way are gone.
func clear() -> void:
	if race != null:
		for kart: Kart in race.karts:
			for running: RunningEffect in kart.state.effects.duplicate():
				kart.remove_effect(running)
	race = null
	hazards.clear()
	clouds.clear()
	flashes.clear()
	walls.clear()
	rifts.clear()
	hooks.clear()
	decoys.clear()
	clones.clear()
	giants.clear()
	shrinks.clear()
	_expiring_isolation.clear()
	_ray.collision_mask = PhysicsLayers.WORLD
	_drunk_steers.clear()


func is_active() -> bool:
	return race != null and race.is_racing()


## Tests the referee's obstacles. Fixed scenery is checked by the caller.
## A sphere enclosing the chassis also covers diagonal arrivals.
func landing_is_clear(index: int, position: Vector3, clearance: float) -> bool:
	var radius := race.karts[index].stats.chassis_size.length() * 0.5 + clearance
	for other: int in race.karts.size():
		if other == index or is_invisible(other) or isolated_apart(index, other):
			continue
		var kart := race.karts[other]
		if position.distance_to(kart.state.transform.origin) < radius + kart.stats.chassis_size.length() * 0.5:
			return false
	for wall: Wall in walls:
		if wall.hits_left <= 0 or wall.end_tick <= race.tick or isolated_apart(index, wall.owner):
			continue
		var local := wall.frame.affine_inverse() * position
		var nearest := Vector3(clampf(local.x, -wall.half_width(), wall.half_width()),
				clampf(local.y, 0.0, wall.effect.height),
				clampf(local.z, -wall.effect.thickness * 0.5, wall.effect.thickness * 0.5))
		if local.distance_to(nearest) < radius:
			return false
	var track := race.track
	for i: int in track.definition.obstacles.size():
		var obstacle := track.definition.obstacles[i]
		if position.distance_to(obstacle.ball_at(track.obstacle_pivots[i], race.tick)) < radius + obstacle.ball_radius:
			return false
	for hazard: Hazard in hazards:
		if not is_flying(hazard) and not isolated_apart(index, hazard.owner) \
				and position.distance_to(hazard.position) < radius + hazard.effect.radius:
			return false
	return true


## Whether kart `index` may set a power off now, at a press of its button
## (PowerButton): racing, able to act, outside an isolation duel and not
## charging another power.
func can_fire(index: int, power: PowerDef = null, aim_back: bool = false) -> bool:
	if not authoritative or not is_active() or race.karts[index].is_spinning() or _has_finished(index) or is_isolated(index):
		return false
	if charging(index) != null:
		return false
	if power != null and not (power is ItemDef):
		for effect: PowerEffect in power.effects:
			var ready := effect.can_start_aimed_back(self, index) if aim_back else effect.can_start(self, index)
			if not ready:
				return false
	return true


## Sets `power` off for kart `index`, once can_fire() said it may: its
## charge starts, or, without one, each of its bricks fires.
func fire(index: int, power: PowerDef, aim_back: bool = false) -> void:
	if not authoritative:
		return
	if power.charge_time > 0.0:
		var ticks := maxi(1, Simulation.ticks(power.charge_time))
		start_charge(index, power, ticks)
		if kart_operation.has_connections():
			kart_operation.emit(index, KartAction.CHARGE, [power.resource_path, ticks])
		return
	_go_off(index, power, aim_back)


func start_charge(index: int, power: PowerDef, ticks: int) -> void:
	race.karts[index].add_effect(RunningEffect.create(RunningEffect.Kind.CHARGE, power, null, ticks, index))


## Whether "Entre amis" soft driving (DrunkEffect steering lag and drift) is active.
## Read from ItemRules.unparried_attacks (true in "Entre amis", false in "Compétition").
func soft_driving_enabled() -> bool:
	return race == null or race.items.rules == null or race.items.rules.unparried_attacks


## Effects lasting on a kart that take over its commands (an autopilot,
## PowerEffect.takes_over()) turn what its player or bot asked for this tick
## into what it does. The recorder keeps the autopilot's command (computed
## again from the race during replay), but keeps the raw steer for Inversion
## and DrunkEffect. The puppet receives its master's driving commands before
## either mark is applied. The recorder keeps both drivers' raw commands for
## puppeteering, and an autopilot has no driver to confuse.
func prepare_driving(inputs: Array[KartInput], driving: Array[KartInput]) -> void:
	if _drunk_steers.size() != race.karts.size():
		_drunk_steers.clear()
		for k: int in race.karts.size():
			_drunk_steers.append([])
	for i: int in race.karts.size():
		var input := inputs[i]
		if race.is_driven_elsewhere(i):
			driving[i] = input
			continue
		var kart := race.karts[i]
		var effects := kart.state.effects
		if effects.is_empty():
			_drunk_steers[i].clear()
			driving[i] = input
			continue
		var puppet := PuppetEffect.on_kart(kart)
		if puppet != null and puppet.source >= 0 and puppet.source < inputs.size():
			var master := inputs[puppet.source]
			if race.is_driven_elsewhere(puppet.source) and remote_input.is_valid():
				master = remote_input.call(puppet.source)
			input = input.copy()
			input.throttle = master.throttle
			input.brake = master.brake
			input.steer = master.steer
			input.drift = master.drift
		var inverted := false
		var drunk: RunningEffect = null
		var taken_over := false
		for running: RunningEffect in effects:
			if running.kind != RunningEffect.Kind.LASTING:
				continue
			if puppet == null and running.effect.takes_over():
				input = input.copy()
				running.effect.drive(self, i, input)
				input.use_item = inputs[i].use_item
				input.use_ability = inputs[i].use_ability
				input.aim_item_back = inputs[i].aim_item_back
				if PuppetEffect.controlled_by(self, i) < 0:
					inputs[i] = input
				inverted = false
				taken_over = true
				break
			if running.effect is InversionEffect:
				inverted = true
			elif running.effect is DrunkEffect:
				drunk = running
		if taken_over or drunk == null:
			_drunk_steers[i].clear()
		if not taken_over and (inverted or drunk != null):
			if puppet == null:
				input = input.copy()
			if inverted:
				input.steer = -input.steer
			if drunk != null:
				input.steer = _apply_drunk_steer(i, drunk, drunk.effect as DrunkEffect, input.steer)
		driving[i] = input


func _apply_drunk_steer(slot_index: int, running: RunningEffect, effect: DrunkEffect, steer: float) -> float:
	var queue: Array = _drunk_steers[slot_index]
	var lag := maxi(0, effect.steer_lag)
	var delayed := steer
	if lag > 0:
		while queue.size() < lag:
			queue.append(race.karts[slot_index].state.steer)
		queue.append(steer)
		delayed = float(queue.pop_front())
	var phase := float(posmod(hash([race.race_seed, slot_index, "ivresse"]), 1000)) / 1000.0 * TAU
	var elapsed := running.count * Simulation.DT
	var drift := effect.steer_drift * (0.7 * sin(elapsed * TAU * 0.45 + phase)
			+ 0.3 * cos(elapsed * TAU * 0.21 + phase * 1.7))
	return clampf(delayed + drift, -1.0, 1.0)


## Kart `index` is driven by an autopilot lasting on it.
func is_taken_over(index: int) -> bool:
	for running: RunningEffect in race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect.takes_over():
			return true
	return false


## Lasting effects that move a kart use the same tick and inputs as driving.
func move_karts(inputs: Array[KartInput]) -> void:
	for i: int in race.karts.size():
		for running: RunningEffect in race.karts[i].state.effects:
			if running.kind == RunningEffect.Kind.LASTING and (not race.is_driven_elsewhere(i) \
					or (authoritative and running.effect is GrappleEffect)):
				running.effect.move_kart(self, i, running, inputs[i])


func is_springing(index: int) -> bool:
	for running: RunningEffect in race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is SpringEffect \
				and (running.count > 0 or (race.is_driven_elsewhere(index) and not race.karts[index].is_grounded())):
			return true
	return false


func is_grappling(index: int) -> bool:
	for hook: GrappleEffect.Hook in hooks:
		if hook.attached and (hook.owner == index or hook.target == index):
			return true
	return false


## The power kart `index` is charging; null for none.
func charging(index: int) -> RunningEffect:
	for running: RunningEffect in race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.CHARGE:
			return running
	return null


## Each brick of `power` fires for kart `index`; those that repeat start
## counting.
func _go_off(index: int, power: PowerDef, aim_back: bool = false) -> void:
	for effect: PowerEffect in power.effects:
		if aim_back:
			effect.fire_aimed_back(self, index, power)
		else:
			effect.fire(self, index, power)
		if effect.repeat_for > 0.0:
			var ticks := Simulation.ticks(effect.repeat_for)
			start_repeat(index, power, effect, ticks)
			if kart_operation.has_connections():
				kart_operation.emit(index, KartAction.REPEAT, [power, effect, ticks])


func start_repeat(index: int, power: PowerDef, effect: PowerEffect, ticks: int) -> void:
	race.karts[index].add_effect(RunningEffect.create(RunningEffect.Kind.REPEAT, power, effect, ticks, index))


## The karts a brick of kart `index` reaches (`radius` for Target.AROUND),
## in slot order.
func targets(index: int, target: Target, radius: float = 0.0) -> PackedInt32Array:
	var found := PackedInt32Array()
	if target == Target.SELF:
		found.append(index)
		return found
	if target == Target.LEADER:
		if race.progress == null:
			return found
		for slot: int in race.progress.standings:
			if not _has_finished(slot):
				if slot != index and not isolated_apart(index, slot):
					found.append(slot)
				return found
		return found
	if target == Target.AHEAD_OR_BEHIND:
		if race.progress == null:
			return found
		var my_place: int = race.progress.places[index]
		var best_ahead := -1
		var best_ahead_place := -1
		var best_behind := -1
		var best_behind_place := 1 << 20
		for other: int in race.karts.size():
			if other == index or _has_finished(other) or isolated_apart(index, other):
				continue
			var p: int = race.progress.places[other]
			if p < my_place:
				if best_ahead < 0 or p > best_ahead_place:
					best_ahead = other
					best_ahead_place = p
			elif p > my_place:
				if best_behind < 0 or p < best_behind_place:
					best_behind = other
					best_behind_place = p
		if best_ahead >= 0:
			found.append(best_ahead)
		elif best_behind >= 0:
			found.append(best_behind)
		return found
	var from := race.karts[index].state.transform.origin
	for other: int in race.karts.size():
		if other == index or _has_finished(other) or isolated_apart(index, other):
			continue
		if target == Target.AROUND and not touches(race.karts[other], from, from, radius):
			continue
		if target == Target.AHEAD and (race.progress == null
				or race.progress.places[other] >= race.progress.places[index]):
			continue
		if target == Target.NEXT_AHEAD and (race.progress == null
				or race.progress.places[other] != race.progress.places[index] - 1 or is_invisible(other)):
			continue
		found.append(other)
	return found


## The one gate of every effect on another kart (docs §5.3): the hazard
## that touched kart `victim`, the blast that caught it, the brick that
## reached it. Its defences answer first: it passes through what it is
## safe from (passes()); an effect lasting on it may stop it (guard()).
## Else the effect lands, told by kart_hit (kart_reached for an effect that
## is no hit: PowerEffect.counts_as_hit()).
## A transferred effect supplies its own landing to keep the running instance.
func strike(victim: int, what: Strike, landing: Callable = Callable()) -> Outcome:
	if not authoritative:
		return Outcome.PASSED
	if isolated_apart(victim, what.source) or same_team(victim, what.source) or passes(victim, what.hazard):
		return Outcome.PASSED
	for running: RunningEffect in race.karts[victim].state.effects.duplicate():
		if running.kind == RunningEffect.Kind.LASTING and running.effect.guard(self, victim, running, what):
			strike_stopped.emit(victim, what.source)
			return Outcome.STOPPED
	if landing.is_valid():
		landing.call()
	else:
		what.effect.land(self, victim, what.source, what.power)
	var is_hit := what.effect.counts_as_hit()
	if what.hazard != null:
		FragileEffect.break_mark(self, victim, not is_hit)
	if is_hit:
		kart_hit.emit(victim, what.source)
	else:
		kart_reached.emit(victim, what.source, what.power)
	return Outcome.LANDED


## Kart `victim` goes through `hazard` (null: an attack without one): its
## own hazard for a moment after putting it there, or anything while it is
## untouchable or isolated apart from its owner.
func passes(victim: int, hazard: Hazard) -> bool:
	if hazard != null and (isolated_apart(victim, hazard.owner) or same_team(victim, hazard.owner) \
			or _is_safe_from(hazard, victim)):
		return true
	if SoinEffect.on_kart(race.karts[victim]) != null:
		return true
	return race.karts[victim].levers().untouchable


## Kart `index` is shielded from attacks now (or on the same Duo team as
## `by_slot`): the bots do not waste a shot on it.
func is_protected(index: int, by_slot: int = -1) -> bool:
	if by_slot >= 0 and same_team(index, by_slot):
		return true
	for running: RunningEffect in race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect.protects():
			return true
	return false


func same_team(kart_a: int, kart_b: int) -> bool:
	return race != null and race.teams != null and race.teams.are_teammates(kart_a, kart_b)


func is_invisible(index: int) -> bool:
	if race != null and race.polling_bot_effects != null:
		return (race.polling_bot_effects.traffic[index] & BotEffects.Traffic.INVISIBLE) != 0
	return race != null and InvisibilityEffect.on_kart(race.karts[index]) != null


func is_isolated(index: int) -> bool:
	return IsolationEffect.is_isolated(self, index)


func has_duelists() -> bool:
	if race == null:
		return false
	for kart: Kart in race.karts:
		if IsolationEffect.on_kart(kart) != null:
			return true
	return false


func fire_duel_shot(index: int) -> void:
	if not authoritative or not is_active() or index < 0 or index >= race.karts.size():
		return
	var running := IsolationEffect.on_kart(race.karts[index])
	if running != null and running.effect is IsolationEffect:
		(running.effect as IsolationEffect).fire_duel_shot(self, index, running)


func isolated_partner(index: int) -> int:
	if race == null or index < 0 or index >= race.karts.size():
		return -1
	if race.polling_bot_effects != null:
		return race.polling_bot_effects.isolation_partners[index]
	return IsolationEffect.partner_of(race.karts[index])


## True when either kart is in an isolation duel without the other.
func isolated_apart(kart_a: int, kart_b: int) -> bool:
	if race == null:
		return false
	var size := race.karts.size()
	var valid_a := kart_a >= 0 and kart_a < size
	var valid_b := kart_b >= 0 and kart_b < size
	if valid_a and valid_b and kart_a == kart_b:
		return false
	var observations := race.polling_bot_effects
	var partner_a := -1
	var partner_b := -1
	if observations != null:
		partner_a = observations.isolation_partners[kart_a] if valid_a else -1
		partner_b = observations.isolation_partners[kart_b] if valid_b else -1
	else:
		partner_a = IsolationEffect.partner_of(race.karts[kart_a]) if valid_a else -1
		partner_b = IsolationEffect.partner_of(race.karts[kart_b]) if valid_b else -1
	if partner_a < 0 and partner_b < 0:
		return false
	return not (valid_a and valid_b and partner_a == kart_b and partner_b == kart_a)


## Line of sight through scenery and walls placed by powers.
func shot_blocked(from: Vector3, to: Vector3, wall_margin: float, for_kart: int = -1) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	return not race.track.get_world_3d().direct_space_state.intersect_ray(ray).is_empty() \
			or wall_blocks_shot(from, to, wall_margin, for_kart)


func wall_blocks_shot(from: Vector3, to: Vector3, margin: float, for_kart: int = -1) -> bool:
	for wall: Wall in walls:
		if wall.hits_left <= 0 or wall.end_tick <= race.tick:
			continue
		if for_kart >= 0 and isolated_apart(for_kart, wall.owner):
			continue
		var size := Vector3(wall.half_width() * 2.0, wall.effect.height, wall.effect.thickness)
		var inverse := wall.frame.translated_local(Vector3.UP * size.y * 0.5).affine_inverse()
		if AABB(-size * 0.5, size).grow(margin).intersects_segment(inverse * from, inverse * to) != null:
			return true
	return false


## Brick `effect` of `power` now lasts `ticks` on kart `victim`, sent by
## kart `source`. Given again while it lasts, it lasts the longer of the
## two, from the latest sender.
func add_lasting(victim: int, power: PowerDef, effect: PowerEffect, ticks: int, source: int, count: int = 0) -> void:
	var kart := race.karts[victim]
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect == effect:
			running.ticks_left = maxi(running.ticks_left, ticks)
			running.source = source
			_share_lasting(victim, running)
			return
	var running := RunningEffect.create(RunningEffect.Kind.LASTING, power, effect, ticks, source)
	running.count = count
	start_lasting(victim, running)


## Removes all ongoing negative effects on `index` (without stopping an
## active spin-out) and clears clouds attached to or wetting this kart.
func clear_negative_effects(index: int) -> void:
	var kart := race.karts[index]
	for running: RunningEffect in kart.state.effects.duplicate():
		if running.kind == RunningEffect.Kind.LASTING and SoinEffect.is_negative(running.effect):
			end_effect(index, running)
	for i: int in range(clouds.size() - 1, -1, -1):
		var cloud := clouds[i]
		if cloud.over == index:
			clouds.remove_at(i)
		elif index >= 0 and index < cloud.reached.size():
			cloud.reached[index] = 2


## Ends `running`, under way on kart `index`, before its time.
func end_effect(index: int, running: RunningEffect) -> void:
	race.karts[index].remove_effect(running)
	if running.kind == RunningEffect.Kind.LASTING and kart_operation.has_connections():
		kart_operation.emit(index, KartAction.END_EFFECT, [running.power, running.effect])


func start_lasting(index: int, running: RunningEffect) -> void:
	race.karts[index].add_effect(running)
	_share_lasting(index, running, true)


func share_lasting(index: int, running: RunningEffect) -> void:
	_share_lasting(index, running, false)


func _share_lasting(index: int, running: RunningEffect, start: bool = false) -> void:
	if kart_operation.has_connections():
		kart_operation.emit(index, KartAction.KEEP_EFFECT, [running.power, running.effect,
				running.ticks_left, running.source, running.count, start])


func boost_kart(index: int, ticks: int) -> void:
	race.karts[index].add_boost(ticks)
	if kart_operation.has_connections():
		kart_operation.emit(index, KartAction.BOOST, [ticks])


func spin_kart(index: int, ticks: int) -> void:
	race.karts[index].spin_out(ticks)
	if race.race_key.carrier == index:
		race.race_key.drop(race, index)
	if kart_operation.has_connections():
		kart_operation.emit(index, KartAction.SPIN, [ticks])


func move_with_contact(index: int, shift: Vector3, velocity_change: Vector3) -> void:
	race.karts[index].apply_contact(shift, velocity_change)
	if kart_operation.has_connections() and race.is_driven_elsewhere(index):
		kart_operation.emit(index, KartAction.CONTACT, [shift, velocity_change])


func teleport_kart(index: int, where: Transform3D, velocity: Vector3, from: float, to: float,
		route: int = -1) -> void:
	if kart_operation.has_connections() and race.is_driven_elsewhere(index):
		kart_operation.emit(index, KartAction.TELEPORT, [where, velocity, from, to, route])
	else:
		race.teleport_on_road(index, where, velocity, from, to, route)


func request_rewind(index: int, source: int, power: PowerDef, effect: RewindEffect) -> void:
	kart_operation.emit(index, KartAction.REWIND, [source, power, effect])


func kart_finished(index: int) -> void:
	if not authoritative:
		return
	destroy_clone_of(index)
	for running: RunningEffect in race.karts[index].state.effects.duplicate():
		if running.kind == RunningEffect.Kind.LASTING and running.effect is IsolationEffect:
			(running.effect as IsolationEffect).resolve_on_finish(self, index, running)
		elif running.kind == RunningEffect.Kind.LASTING and running.effect.ends_on_finish():
			end_effect(index, running)
	for other: int in race.karts.size():
		for running: RunningEffect in race.karts[other].state.effects.duplicate():
			if running.kind == RunningEffect.Kind.LASTING and running.power != null \
					and running.power.puppet() != null and (other == index or running.source == index):
				end_effect(other, running)


func kart_eliminated(index: int) -> void:
	if not authoritative:
		return
	destroy_clone_of(index)
	for hook: GrappleEffect.Hook in hooks:
		if hook.owner == index or hook.target == index:
			hook.broken = true
	for running: RunningEffect in race.karts[index].state.effects.duplicate():
		if running.kind == RunningEffect.Kind.LASTING and running.effect is IsolationEffect:
			var partner := IsolationEffect.partner_of(race.karts[index])
			end_effect(index, running)
			if partner >= 0 and partner < race.karts.size():
				for other_run: RunningEffect in race.karts[partner].state.effects.duplicate():
					if other_run.kind == RunningEffect.Kind.LASTING and other_run.effect is IsolationEffect \
							and IsolationEffect.partner_of(race.karts[partner]) == index:
						end_effect(partner, other_run)
		else:
			end_effect(index, running)
	for other: int in race.karts.size():
		for running: RunningEffect in race.karts[other].state.effects.duplicate():
			if running.kind == RunningEffect.Kind.LASTING and running.power != null \
					and running.power.puppet() != null and (other == index or running.source == index):
				end_effect(other, running)


## Consumes marks on physical impacts before checking the track's moving
## obstacles or the objects on the road.
func check_fragile_impacts(pairs: Array[Vector2i], impact_speeds: Array[float]) -> void:
	for i: int in race.karts.size():
		var kart := race.karts[i]
		if not race.is_driven_elsewhere(i) and kart.wall_impact_speed() >= FragileEffect.IMPACT_SPEED \
				and FragileEffect.on_kart(kart) != null and not is_invisible(i):
			track_impact(i)
	if not authoritative:
		return
	for i: int in impact_speeds.size():
		if impact_speeds[i] >= FragileEffect.IMPACT_SPEED:
			FragileEffect.break_mark(self, pairs[i].x)
			FragileEffect.break_mark(self, pairs[i].y)


## The driving PC sees fixed scenery and pendulums strike its own kart.
func track_impact(index: int) -> void:
	if authoritative:
		FragileEffect.break_mark(self, index)
	elif not race.is_driven_elsewhere(index) and FragileEffect.on_kart(race.karts[index]) != null:
		marked_track_impact.emit(index)


func clear_effects_on_remote_respawn(index: int) -> void:
	var kart := race.karts[index]
	for running: RunningEffect in kart.state.effects.duplicate():
		if running.kind != RunningEffect.Kind.LASTING or not running.effect.survives_respawn():
			kart.remove_effect(running)


## Once every kart has moved: effects under way count down (charges go
## off, bricks fire again, those over end), then hazards move, stop at
## walls, meet and strike, clouds wet the karts under them, and walls over
## go.
func update(pairs: Array[Vector2i] = []) -> void:
	var expiring_invisibility := _run_effects()
	if not authoritative:
		return
	_step_clone_items()
	for pair: Vector2i in pairs:
		if not _has_finished(pair.x) and not _has_finished(pair.y):
			_contact(pair.x, pair.y)
			_contact(pair.y, pair.x)
	_move_hazards(race.tick)
	_move_decoys()
	_move_clones()
	_stop_at_walls()
	_meet_hazards()
	_hit_karts(race.tick)
	for i: int in range(hazards.size() - 1, -1, -1):
		if hazards[i].effect is DuelShotEffect and hazards[i].end_tick <= race.tick:
			hazards.remove_at(i)
	_bump_clones_on_walls()
	_rain(race.tick)
	_drop_walls(race.tick)
	_crush_karts(race.tick)
	_shrink_contacts(race.tick)
	_drop_rifts(race.tick + 1)
	_advance_flashes(race.tick + 1)
	for i: int in range(hooks.size() - 1, -1, -1):
		var hook := hooks[i]
		if not hook.effect.advance(self, hook):
			hooks.remove_at(i)
	for index: int in expiring_invisibility:
		end_effect(index, expiring_invisibility[index])
	for entry: Dictionary in _expiring_isolation:
		var index: int = entry["index"]
		var running: RunningEffect = entry["running"]
		if race.karts[index].state.effects.has(running):
			(running.effect as IsolationEffect).resolve_expired(self, index, running)
	_expiring_isolation.clear()


## Every effect that was under way at the start of the tick, kart after
## kart, counts down a tick. A charge over sets its power off; a brick that
## repeats fires again at each of its times; an effect over ends. An effect
## that comes now (from a charge, a repeat) counts from the next tick.
func _run_effects() -> Dictionary[int, RunningEffect]:
	_expiring_isolation.clear()
	var expiring_invisibility: Dictionary[int, RunningEffect] = {}
	var under_way: Array[RunningEffect] = []
	var slots := PackedInt32Array()
	for i: int in race.karts.size():
		for running: RunningEffect in race.karts[i].state.effects:
			under_way.append(running)
			slots.append(i)
	for k: int in under_way.size():
		var i := slots[k]
		var running := under_way[k]
		var kart := race.karts[i]
		if not kart.state.effects.has(running):
			# Ended meanwhile (a hit, a guard spent).
			continue
		var expires := running.effect == null or running.effect.expires_by_time()
		if expires:
			running.ticks_left -= 1
		if expires and running.ticks_left <= 0:
			if authoritative and running.effect is InvisibilityEffect:
				# The last tick still protects against contacts and attacks.
				expiring_invisibility[i] = running
				continue
			if authoritative and running.effect is IsolationEffect:
				# The last tick still isolates contacts and hazards.
				_expiring_isolation.append({"index": i, "running": running})
				continue
			kart.remove_effect(running)
		match running.kind:
			RunningEffect.Kind.LASTING:
				if authoritative or running.effect is DrunkEffect:
					running.effect.tick_lasting(self, i, running)
			RunningEffect.Kind.CHARGE:
				if authoritative and running.ticks_left <= 0:
					with_latest_driver_pose(i, _go_off.bind(i, running.power))
			RunningEffect.Kind.REPEAT:
				running.count += 1
				var interval := maxi(1, Simulation.ticks(running.effect.repeat_every))
				if authoritative and running.ticks_left > 0 and running.count % interval == 0:
					@warning_ignore("integer_division")
					var ordinal := running.count / interval
					with_latest_driver_pose(i, running.effect.fire_repeat.bind(self, i, running.power, ordinal))
	return expiring_invisibility


func with_latest_driver_pose(index: int, action: Callable) -> void:
	if race.is_driven_elsewhere(index) and with_driver_pose.is_valid():
		with_driver_pose.call(index, action)
	else:
		action.call()


func _contact(index: int, other: int) -> void:
	var effects := race.karts[index].state.effects
	if effects.is_empty():
		return
	for running: RunningEffect in effects.duplicate():
		if running.kind == RunningEffect.Kind.LASTING and effects.has(running):
			running.effect.on_kart_contact(self, index, other, running)


# --- Hazards -------------------------------------------------------------------

## Puts the hazard of brick `effect` of `power` on the track for kart
## `index`: ahead of it, behind it or where it is, heading the way it goes
## (backward when dropped behind).
func launch(index: int, effect: HazardEffect, power: PowerDef) -> void:
	var kart := race.karts[index]
	var xform := kart.state.transform
	var forward := _flat_forward(xform)
	var side := 1.0
	match effect.launch:
		HazardEffect.Launch.BEHIND:
			side = -1.0
		HazardEffect.Launch.HERE:
			add_hazard(effect, power, index, xform.origin, forward)
			return
	var start := xform.origin + forward * side * (kart.stats.chassis_size.z * 0.5 + effect.radius + LAUNCH_GAP)
	add_hazard(effect, power, index, start, forward * side)


func launch_back(index: int, effect: HazardEffect, power: PowerDef) -> void:
	var kart := race.karts[index]
	if not kart.is_grounded():
		return
	var heading := -_flat_forward(kart.state.transform)
	add_hazard(effect, power, index, kart.state.transform.origin, heading, true)


## Puts the hazard of brick `effect` of `power` from `copy` (e.g. a Clone),
## using the copy's own road coords and chassis size for aiming and rear shots.
func add_hazard_from_copy(effect: HazardEffect, power: PowerDef, copy: Decoy, where: Vector3,
		heading: Vector3, aimed_back: bool = false) -> Hazard:
	return add_hazard(effect, power, copy.owner, where, heading, aimed_back, copy)


## Puts the hazard of brick `effect` of `power` on the ground under
## `where`, from kart `owner` (-1 for nobody's). A moving one runs along
## the road the way `heading` points; a thrown one flies that way to where
## it lands. Returns it, or null over the void (it falls off the world, or
## would land there).
func add_hazard(effect: HazardEffect, power: PowerDef, owner: int, where: Vector3, heading: Vector3,
		aimed_back: bool = false, from_copy: Decoy = null) -> Hazard:
	var hazard := Hazard.new()
	hazard.effect = effect
	hazard.power = power
	hazard.owner = owner
	hazard.clone_id = from_copy.id if from_copy != null else 0
	hazard.aimed_back = aimed_back
	hazard.born_tick = race.tick
	hazard.end_tick = race.tick + Simulation.ticks(effect.lifetime)
	hazard.owner_safe_until = race.tick + Simulation.ticks(effect.owner_safe_time)
	hazard.land_tick = race.tick
	if effect is RicochetEffect:
		if not effect.prepare(self, hazard, where, heading, from_copy):
			return null
	elif aimed_back:
		if not _prepare_back_projectile(hazard, where, heading, from_copy):
			return null
	else:
		var self_blast := effect.launch == HazardEffect.Launch.HERE and effect.lifetime <= 0.0 and effect.explodes()
		var start := where
		var direction := 1.0
		var path := race.track.path
		var locate_hint := from_copy.along if from_copy != null else (race.track_distance(owner) if owner >= 0 else -1.0)
		if self_blast:
			hazard.position = start
			hazard.previous = start
			var place := path.locate(start, locate_hint)
			hazard.along = place[0]
			hazard.route = int(place[1])
			hazard.offset = path.lateral_offset(start, hazard.along, hazard.route)
		else:
			var hit := _ground_hit(where, where.y + 1.0, 30.0)
			if hit.is_empty():
				return null
			var ground: Vector3 = hit["position"]
			start = Vector3(where.x, ground.y + effect.radius, where.z)
			hazard.position = start
			hazard.previous = start
			var place := path.locate(start, locate_hint)
			hazard.along = place[0]
			hazard.route = int(place[1])
			hazard.offset = path.lateral_offset(start, hazard.along, hazard.route)
			var tangent := -path.frame_at(hazard.along, hazard.route).basis.z
			direction = 1.0 if heading.dot(tangent) >= 0.0 else -1.0
			if effect.moves():
				hazard.direction = direction
			if effect is SlipHazardEffect:
				hazard.ground_normal = hit["normal"]
				hazard.crossings.resize(race.karts.size())
			if effect.is_thrown() and not _aim_throw(hazard, direction):
				return null
	hazard.id = _next_id
	_next_id += 1
	hazards.append(hazard)
	if hazard.end_tick > race.tick and hazards.size() > MAX_HAZARDS:
		hazards.remove_at(0)
	return hazard


## Puts a falling meteor of brick `effect` of `power`, sent by kart `owner`,
## aimed at `(along, route, offset)` on the track. It falls from above and
## explodes at `land_tick` (== `end_tick`).
func add_meteor(effect: MeteorEffect, power: PowerDef, owner: int,
		along: float, route: int, offset: float) -> Hazard:
	var path := race.track.path
	var frame := path.frame_at(along, route)
	var spot := frame.origin + frame.basis.x * offset
	var hit := _ground_hit(spot, spot.y + 5.0, 10.0)
	var ground_pos: Vector3 = hit["position"] if not hit.is_empty() else spot
	var raw_normal: Vector3 = hit["normal"] if not hit.is_empty() else frame.basis.y
	var normal := raw_normal.normalized()
	var hazard := Hazard.new()
	hazard.effect = effect
	hazard.power = power
	hazard.owner = owner
	hazard.along = along
	hazard.route = route
	hazard.offset = offset
	hazard.ground_normal = normal
	hazard.landing = ground_pos + normal * effect.radius
	hazard.launch = hazard.landing + Vector3.UP * effect.fall_height
	hazard.position = hazard.launch
	hazard.previous = hazard.launch
	hazard.born_tick = race.tick
	hazard.land_tick = race.tick + maxi(1, Simulation.ticks(effect.fall_time))
	hazard.end_tick = hazard.land_tick
	hazard.owner_safe_until = race.tick + Simulation.ticks(effect.owner_safe_time)
	hazard.id = _next_id
	_next_id += 1
	hazards.append(hazard)
	if hazards.size() > MAX_HAZARDS:
		hazards.remove_at(0)
	return hazard


## Place a rear projectile on the owner's (or `from_copy`'s) ribbon without
## searching for a different stretch of road or a floor at another height.
func _prepare_back_projectile(shot: Hazard, where: Vector3, heading: Vector3, from_copy: Decoy = null) -> bool:
	var path := race.track.path
	shot.along = from_copy.along if from_copy != null else race.track_distance(shot.owner)
	shot.route = from_copy.route if from_copy != null else race.track_route(shot.owner)
	var frame := path.frame_at(shot.along, shot.route)
	var alignment := heading.dot(-frame.basis.z)
	shot.offset = (where - frame.origin).dot(frame.basis.x)
	shot.position = frame.origin + frame.basis.x * shot.offset + frame.basis.y * shot.effect.radius
	if absf(alignment) < 0.25 or absf(where.y - shot.position.y) > HEIGHT_CLEARANCE \
			or not RicochetEffect.ribbon_is_safe(path, shot.along, shot.route) \
			or not ricochet_supported(shot.position - frame.basis.y * shot.effect.radius):
		return false
	shot.direction = signf(alignment)
	var size := from_copy.size if from_copy != null else race.karts[shot.owner].stats.chassis_size
	var muzzle := size.z * 0.5 + shot.effect.radius + LAUNCH_GAP
	shot.previous = shot.position
	if not _advance_back_projectile(shot, muzzle) or wall_in_way(shot) != null:
		return false
	shot.previous = shot.position
	return true


func _advance_back_projectile(shot: Hazard, travel: float) -> bool:
	var track := race.track
	var path := track.path
	var radius := shot.effect.radius
	if absf(shot.offset) + radius > track.definition.road_width * 0.5:
		return false
	var steps := maxi(1, ceili(travel / RicochetEffect.MAX_STEP))
	for step: int in steps:
		var stretch := clampf(1.0 - shot.offset * path.curvature_at(shot.along, shot.route), 0.2, 5.0) \
				* path.stretch_at(shot.along, shot.route)
		var next := fposmod(shot.along + shot.direction * travel / (stretch * steps), path.total_length)
		if not RicochetEffect.ribbon_is_safe(path, next, shot.route):
			return false
		var frame := path.frame_at(next, shot.route)
		var foot := frame.origin + frame.basis.x * shot.offset
		var end := foot + frame.basis.y * radius
		if not ricochet_supported(foot) or not ricochet_path_clear(shot.position, end):
			return false
		shot.along = next
		shot.position = end
	return true


func _same_ribbon(shot: Hazard, along: float, route: int) -> bool:
	var path := race.track.path
	var gap := absf(wrapf(along - shot.along, -path.total_length * 0.5, path.total_length * 0.5))
	return route == shot.route and gap * path.stretch_at(shot.along, shot.route) <= 6.0


## Where thrown `hazard` lands: throw_distance along the road the way
## `direction` points, as far across it as it left (back on the road when
## it left from off it), flight_time from now. False over the void.
func _aim_throw(hazard: Hazard, direction: float) -> bool:
	var effect := hazard.effect
	var path := race.track.path
	var limit := maxf(race.track.definition.road_width * 0.5 - effect.radius, 0.0)
	var along := fposmod(hazard.along + direction * effect.throw_distance
			/ path.stretch_at(hazard.along, hazard.route), path.total_length)
	var offset := clampf(hazard.offset, -limit, limit)
	var frame := path.frame_at(along, hazard.route)
	var spot := frame.origin + frame.basis.x * offset
	var ground := _ground_under(spot, spot.y + GROUND_SEARCH, GROUND_SEARCH + 3.0)
	if is_nan(ground):
		return false
	hazard.along = along
	hazard.offset = offset
	hazard.launch = hazard.position
	hazard.landing = Vector3(spot.x, ground + effect.radius, spot.z)
	hazard.land_tick = hazard.born_tick + maxi(1, Simulation.ticks(effect.flight_time))
	return true


## The timeline used to show the host’s world on a client.
func world_tick() -> float:
	return float(race.tick) if remote_world_tick < 0.0 else remote_world_tick


## Still in the air, on its way to where it lands: it touches nothing.
func is_flying(hazard: Hazard) -> bool:
	return world_tick() < hazard.land_tick


## On the ground and, if thrown, past the moment it lies harmless.
## Meteors explode only at impact (`end_tick == land_tick`), never on contact.
func _is_armed(hazard: Hazard, tick: int) -> bool:
	if hazard.effect is MeteorEffect:
		return false
	if not hazard.effect.is_thrown():
		return true
	return tick >= hazard.land_tick + Simulation.ticks(ARM_TIME)


## The firing kart and the Clone's owner pass through their own hazards
## during the owner's grace period, or for the whole life of a Clone shot.
func _is_safe_from(hazard: Hazard, index: int) -> bool:
	return index == hazard.owner and (hazard.clone_id != 0 or hazard.returning or race.tick < hazard.owner_safe_until)


## `hazard`, stopped by the shield of kart `index` as it ran along the road
## (it has just left the track), runs back the way it came from where it
## is, kart `index`'s now: as long as it lasts again, it may strike any
## other kart, the one that sent it first included, never kart `index`
## (faster than it, the kart would catch up with it). False, and nothing
## happens, for one that cannot: lying still, flying, or exploded.
func send_back(hazard: Hazard, index: int) -> bool:
	if not hazard.effect.moves() or hazard.effect.explodes() or is_flying(hazard) or hazards.has(hazard) \
			or hazard.effect is BoomerangEffect or hazard.effect is SeekerEffect:
		return false
	hazard.direction = -hazard.direction
	hazard.heading = -hazard.heading
	hazard.owner = index
	hazard.clone_id = 0
	hazard.end_tick = race.tick + Simulation.ticks(hazard.effect.lifetime)
	hazard.owner_safe_until = hazard.end_tick
	# Its path this tick was toward the kart: nothing else to sweep.
	hazard.previous = hazard.position
	# Back in its place's stead: never more hazards than before.
	hazards.append(hazard)
	return true


## Thrown hazards fly to where they land. Moving hazards run along the
## road, at their speed across it whatever their place on it
## (curvature_at), and follow the ground. Old ones go, those with a blast
## exploding.
func _move_hazards(tick: int) -> void:
	var path := race.track.path
	var road_half := race.track.definition.road_width * 0.5
	var shower_victims: Dictionary[Vector2i, Dictionary] = {}
	var k := 0
	while k < hazards.size():
		var hazard := hazards[k]
		hazard.previous = hazard.position
		if tick >= hazard.end_tick:
			hazards.remove_at(k)
			if hazard.effect.explodes():
				if hazard.effect is MeteorEffect:
					hazard.position = hazard.landing
					var shower := Vector2i(hazard.owner, hazard.born_tick)
					var victims: Dictionary = shower_victims.get_or_add(shower, {})
					_explode(hazard, victims)
				else:
					_explode(hazard)
			continue
		if hazard.effect is RicochetEffect:
			var ricochet := hazard.effect as RicochetEffect
			if not ricochet.advance(self, hazard):
				hazards.remove_at(k)
				continue
		elif hazard.effect is DuelShotEffect:
			if not (hazard.effect as DuelShotEffect).advance(self, hazard):
				hazards.remove_at(k)
				continue
		elif hazard.aimed_back:
			if not _advance_back_projectile(hazard, hazard.effect.speed * Simulation.DT):
				hazards.remove_at(k)
				continue
		elif hazard.effect is MeteorEffect:
			var share := clampf(float(tick - hazard.born_tick) / float(maxi(hazard.land_tick - hazard.born_tick, 1)),
					0.0, 1.0)
			hazard.position = hazard.launch.lerp(hazard.landing, share * share)
		elif hazard.effect.is_thrown() and tick <= hazard.land_tick:
			var share := float(tick - hazard.born_tick) / float(hazard.land_tick - hazard.born_tick)
			hazard.position = hazard.launch.lerp(hazard.landing, share) \
					+ Vector3.UP * THROW_HEIGHT * 4.0 * share * (1.0 - share)
		elif hazard.effect.moves():
			var effect := hazard.effect
			var route := hazard.route
			var stretch := clampf(1.0 - hazard.offset * path.curvature_at(hazard.along, route), 0.2, 5.0) 					* path.stretch_at(hazard.along, route)
			hazard.along = fposmod(hazard.along + hazard.direction * effect.speed * Simulation.DT / stretch,
					path.total_length)
			var limit := maxf(road_half - effect.radius, 0.0)
			hazard.offset = move_toward(hazard.offset, clampf(hazard.offset, -limit, limit),
					LATERAL_RATE * Simulation.DT)
			var frame := path.frame_at(hazard.along, route)
			var spot := frame.origin + frame.basis.x * hazard.offset
			var fallen := hazard.position.y - FALL_SPEED * Simulation.DT
			var ground := _ground_under(spot, hazard.position.y + GROUND_SEARCH, GROUND_SEARCH + 3.0)
			spot.y = fallen if is_nan(ground) else maxf(ground + effect.radius, fallen)
			hazard.position = spot
			if spot.y < RaceManager.FALL_HEIGHT:
				hazards.remove_at(k)
				continue
		k += 1


## Two hazards on the ground that touch, one of them at least moving,
## destroy each other, unless the same kart put both on the track.
func _meet_hazards() -> void:
	var gone: Dictionary[int, bool] = {}
	for a: int in hazards.size():
		for b: int in range(a + 1, hazards.size()):
			var first := hazards[a]
			var second := hazards[b]
			if gone.has(a) or gone.has(b) or not (first.effect.moves() or second.effect.moves()):
				continue
			if first.effect is SlipHazardEffect or second.effect is SlipHazardEffect:
				continue
			if is_flying(first) or is_flying(second):
				continue
			if (first.owner >= 0 and first.owner == second.owner) or isolated_apart(first.owner, second.owner):
				continue
			if (first.aimed_back or second.aimed_back) and not _same_ribbon(first, second.along, second.route):
				continue
			var closest := KartContacts.closest_points(_flat(first.previous), _flat(first.position),
					_flat(second.previous), _flat(second.position))
			if closest[0].distance_to(closest[1]) < first.effect.radius + second.effect.radius \
					and absf(first.position.y - second.position.y) < HEIGHT_CLEARANCE:
				gone[a] = true
				gone[b] = true
	for index: int in range(hazards.size() - 1, -1, -1):
		if gone.has(index):
			hazards.remove_at(index)


## Each hazard strikes the first kart it touches, in slot order, and is
## gone, whatever the kart's defences made of it. A boomerang keeps flying
## after spending its one strike for this pass. One with a blast explodes
## instead. Thrown ones only once armed. Karts it passes through (passes())
## do not stop it.
func _hit_karts(tick: int) -> void:
	var k := 0
	while k < hazards.size():
		var hazard := hazards[k]
		if hazard.effect is SlipHazardEffect:
			_cross_patch(hazard)
			k += 1
			continue
		if hazard.effect is SeekerEffect and hazard.target_decoy == null:
			# The seeker resolves contact with its locked kart during guidance.
			k += 1
			continue
		if hazard.effect is BoomerangEffect:
			if _is_armed(hazard, tick):
				if not decoys.is_empty():
					for decoy: Decoy in decoys.duplicate():
						var skip_copy := (_clone_safe_from(decoy as Clone, hazard) if decoy is Clone
								else (decoy.owner == hazard.owner or same_team(decoy.owner, hazard.owner)))
						if skip_copy or isolated_apart(hazard.owner, decoy.owner) \
								or not decoy_on_ribbon(decoy, hazard.along, hazard.route):
							continue
						var lift := decoy.frame.basis.y * maxf(0.0, decoy.rest_height - hazard.effect.radius)
						if decoy_contact(decoy, hazard.previous + lift, hazard.position + lift,
								hazard.effect.radius) <= 1.0:
							hit_decoy(decoy, hazard.owner)
				for i: int in race.karts.size():
					if not race.is_eliminated(i) \
							and not hazard.pass_hits.has(i) \
							and touches(race.karts[i], hazard.previous, hazard.position, hazard.effect.radius) \
							and (not hazard.aimed_back or _same_ribbon(hazard, race.track_distance(i), race.track_route(i))) \
							and not passes(i, hazard) and not _spring_clears(i, hazard):
						hazard.pass_hits.append(i)
						strike(i, Strike.new(hazard.owner, hazard.power, hazard.effect, hazard))
			if hazard.returning and hazard.owner >= 0 and touches(race.karts[hazard.owner],
					hazard.previous, hazard.position, hazard.effect.radius):
				hazards.remove_at(k)
				continue
			k += 1
			continue
		var victim := -1
		var hit_clone: Clone = null
		if _is_armed(hazard, tick):
			var stop := 2.0
			var copy: Decoy = null
			if hazard.effect.moves() and not (hazard.effect is DuelShotEffect) and not decoys.is_empty():
				for decoy: Decoy in decoys:
					var skip_copy := (_clone_safe_from(decoy as Clone, hazard) if decoy is Clone
							else (decoy.owner == hazard.owner or same_team(decoy.owner, hazard.owner)))
					if skip_copy or isolated_apart(hazard.owner, decoy.owner) \
							or not decoy_on_ribbon(decoy, hazard.along, hazard.route):
						continue
					# Rolling balls ride lower than the centre of a chassis.
					var lift := decoy.frame.basis.y * maxf(0.0, decoy.rest_height - hazard.effect.radius)
					var part := decoy_contact(decoy, hazard.previous + lift, hazard.position + lift,
							hazard.effect.radius)
					if part < stop:
						copy = decoy
						stop = part
			var end := hazard.previous.lerp(hazard.position, stop) if copy != null else hazard.position
			var seeker := hazard.effect as SeekerEffect
			var duel_shot := hazard.effect as DuelShotEffect
			for i: int in race.karts.size():
				if not race.is_eliminated(i) \
						and (duel_shot == null or i == hazard.target_index) \
						and touches(race.karts[i], hazard.previous, end, hazard.effect.radius) \
						and (not hazard.aimed_back or _same_ribbon(hazard, race.track_distance(i), race.track_route(i))) \
						and (seeker == null or seeker.can_touch(race, hazard, i)) \
						and not passes(i, hazard) and not _spring_clears(i, hazard):
					victim = i
					break
			if victim < 0 and copy != null:
				hit_decoy(copy, hazard.owner)
				hazards.remove_at(k)
				if copy is Clone and hazard.effect.explodes():
					hazard.position = end
					_explode(hazard)
				continue
			if victim < 0 and not hazard.effect.moves() and not clones.is_empty():
				for clone: Clone in clones:
					if not _clone_safe_from(clone, hazard) \
							and copy_touches(clone, hazard.previous, hazard.position, hazard.effect.radius):
						hit_clone = clone
						break
		if victim < 0 and hit_clone != null:
			hazards.remove_at(k)
			hit_decoy(hit_clone, hazard.owner)
			if hazard.effect.explodes():
				_explode(hazard)
			continue
		if victim < 0:
			k += 1
			continue
		hazards.remove_at(k)
		if hazard.effect.explodes():
			_explode(hazard)
		else:
			strike(victim, Strike.new(hazard.owner, hazard.power, hazard.effect, hazard))


## A patch stays on the track. Each crossing goes through the gate once;
## an untouchable kart can start to slide if its protection ends on it.
func _cross_patch(hazard: Hazard) -> void:
	var effect := hazard.effect as SlipHazardEffect
	for i: int in race.karts.size():
		var kart := race.karts[i]
		var spot := hazard.position + Vector3.UP * (kart.rest_height() - effect.radius)
		if _has_finished(i) or not kart.is_grounded() or not touches(kart, spot, spot, effect.radius) \
				or _spring_clears(i, hazard):
			hazard.crossings[i] = 0
			continue
		if hazard.crossings[i] == 2 or passes(i, hazard):
			continue
		if hazard.crossings[i] == 1:
			effect.land(self, i, hazard.owner, hazard.power)
		else:
			var outcome := strike(i, Strike.new(hazard.owner, hazard.power, effect, hazard))
			hazard.crossings[i] = 1 if outcome == Outcome.LANDED else 2
	if not clones.is_empty():
		for clone: Clone in clones:
			if _clone_safe_from(clone, hazard):
				continue
			var spot := hazard.position + Vector3.UP * (clone.rest_height - effect.radius)
			if copy_touches(clone, spot, spot, effect.radius):
				clone.slip_ticks = maxi(clone.slip_ticks, Simulation.ticks(0.5))


## Keep the usual contact tolerance for ordinary driving. A springing
## chassis only clears a hazard when its entire underside is above it.
func _spring_clears(index: int, hazard: Hazard) -> bool:
	if not is_springing(index):
		return false
	var kart := race.karts[index]
	if hazard.effect is SlipHazardEffect:
		var up := hazard.ground_normal
		var ground := hazard.position - Vector3.UP * hazard.effect.radius
		return SpringEffect.underside(kart, up) > ground.dot(up) + SpringEffect.PATCH_TOP
	var top := maxf(hazard.previous.y, hazard.position.y) + hazard.effect.radius
	return SpringEffect.underside(kart, Vector3.UP) > top


## `hazard` explodes: every kart within its blast is struck. A meteor shower's
## overlapping blasts share `victims` so they only strike each kart once.
func _explode(hazard: Hazard, victims: Dictionary = {}) -> void:
	hazard_exploded.emit(hazard)
	var blast := Strike.new(hazard.owner, hazard.power, hazard.effect, hazard)
	var self_blast := hazard.effect.launch == HazardEffect.Launch.HERE and hazard.effect.lifetime <= 0.0
	for i: int in race.karts.size():
		if race.is_eliminated(i) or (self_blast and _has_finished(i)):
			continue
		if not victims.has(i) and touches(race.karts[i], hazard.position, hazard.position, hazard.effect.blast_radius):
			victims[i] = true
			strike(i, blast)
	if not clones.is_empty():
		for clone: Clone in clones.duplicate():
			if _clone_safe_from(clone, hazard):
				continue
			if copy_touches(clone, hazard.position, hazard.position, hazard.effect.blast_radius):
				if clone.invulnerable_until > race.tick:
					clone.invulnerable_until = 0
				else:
					destroy_clone(clone, hazard.owner)


# --- Decoys --------------------------------------------------------------------

func decoy_start(owner: int, second: bool = false) -> Transform3D:
	var kart := race.karts[owner]
	if race.track == null:
		return Transform3D.IDENTITY
	var path := race.track.path
	var along := race.track_distance(owner)
	var route := race.track_route(owner)
	var origin := kart.state.transform.origin
	var raw_offset := path.lateral_offset(origin, along, route)
	var room := race.track.definition.road_width * 0.5 - kart.stats.chassis_size.x * 0.5 - 0.25
	if room <= 0.0:
		return Transform3D.IDENTITY
	var base_offset := clampf(raw_offset, -room, room)
	var stagger := kart.stats.chassis_size.x + 0.45
	var nominal_offset := base_offset
	if second:
		nominal_offset = clampf(base_offset + (-stagger if base_offset > 0.0 else stagger), -room, room)
	var nominal_behind := 5.5 if second else 3.5
	var min_side_gap := kart.stats.chassis_size.x + 0.35
	var behinds := PackedFloat64Array([nominal_behind, 2.5, 4.5, 1.8, 6.5, 0.8, 0.0, 8.5, 10.5, 12.5])
	var offsets := PackedFloat64Array([
		nominal_offset,
		base_offset,
		clampf(base_offset - stagger, -room, room),
		clampf(base_offset + stagger, -room, room),
		clampf(-nominal_offset, -room, room),
		0.0,
		clampf(base_offset - room * 0.5, -room, room),
		clampf(base_offset + room * 0.5, -room, room),
		-room,
		room,
	])
	var best := Transform3D.IDENTITY
	var best_distance := INF
	var stretch := path.stretch_at(along, route)
	for behind: float in behinds:
		var at := fposmod(along - behind / stretch, path.total_length)
		var cand_route := route if route == 0 or path.on_branch(at, route) else 0
		for cand_off: float in offsets:
			if behind < 1.2 and absf(cand_off - raw_offset) < min_side_gap:
				continue
			var distance := Vector2(behind - nominal_behind, cand_off - nominal_offset).length_squared()
			if distance >= best_distance:
				continue
			var frame := _decoy_frame(at, cand_route, cand_off, kart.rest_height())
			if frame == Transform3D.IDENTITY or shot_blocked(origin, frame.origin, 0.0, owner) \
					or _decoy_spot_busy(owner, frame.origin):
				continue
			if is_zero_approx(distance):
				return frame
			best = frame
			best_distance = distance
	return best


func _decoy_spot_busy(owner: int, point: Vector3) -> bool:
	var min_gap := 2.0
	for existing: Decoy in decoys:
		if existing.frame.origin.distance_to(point) < min_gap:
			return true
	for i: int in race.karts.size():
		if i == owner or _has_finished(i) or isolated_apart(owner, i):
			continue
		if race.karts[i].state.transform.origin.distance_to(point) < min_gap:
			return true
	return false


func launch_decoys(owner: int, effect: DecoyEffect, power: PowerDef) -> void:
	var kart := race.karts[owner]
	var path := race.track.path
	var base_along := race.track_distance(owner)
	for i: int in effect.copies:
		var frame := decoy_start(owner, i > 0)
		if frame == Transform3D.IDENTITY:
			continue
		var decoy := Decoy.new()
		var located := path.locate(frame.origin, base_along)
		decoy.id = _next_decoy_id
		_next_decoy_id += 1
		decoy.owner = owner
		decoy.power = power
		decoy.brick = effect
		decoy.end_tick = race.tick + Simulation.ticks(effect.lifetime)
		decoy.along = located[0]
		decoy.route = int(located[1])
		decoy.offset = path.lateral_offset(frame.origin, decoy.along, decoy.route)
		decoy.speed = clampf(kart.get_forward_speed() * 0.65, 8.0, 21.0)
		decoy.rest_height = kart.rest_height()
		decoy.size = kart.stats.chassis_size
		decoy.frame = frame
		decoy.previous = frame.origin
		decoys.append(decoy)


func _move_decoys() -> void:
	for i: int in range(decoys.size() - 1, -1, -1):
		var decoy := decoys[i]
		if decoy is Clone:
			continue
		if decoy.end_tick <= race.tick:
			decoys.remove_at(i)
			continue
		var path := race.track.path
		var stretch := clampf(1.0 - decoy.offset * path.curvature_at(decoy.along, decoy.route), 0.2, 5.0) \
				* path.stretch_at(decoy.along, decoy.route)
		decoy.along = fposmod(decoy.along + decoy.speed * Simulation.DT / stretch, path.total_length)
		if decoy.route > 0 and not path.on_branch(decoy.along, decoy.route):
			decoy.route = 0
		var next := _decoy_frame(decoy.along, decoy.route, decoy.offset, decoy.rest_height)
		if next == Transform3D.IDENTITY or shot_blocked(decoy.frame.origin, next.origin, 0.0, decoy.owner):
			decoys.remove_at(i)
			continue
		decoy.previous = decoy.frame.origin
		decoy.frame = next


func _step_clone_items() -> void:
	if clones.is_empty():
		return
	for clone: Clone in clones.duplicate():
		if clone.effect != null and clones.has(clone) and clone.end_tick > race.tick \
				and CloneEffect.on_kart(race.karts[clone.owner]) != null:
			clone.effect.step_items(self, clone)


func _move_clones() -> void:
	if clones.is_empty():
		return
	for clone: Clone in clones.duplicate():
		if _has_finished(clone.owner) or CloneEffect.on_kart(race.karts[clone.owner]) == null:
			destroy_clone(clone, -1, true)
			continue
		if clone.effect != null:
			clone.effect.advance_clone(self, clone)


func _bump_clones_on_walls() -> void:
	if clones.is_empty() or walls.is_empty():
		return
	for clone: Clone in clones.duplicate():
		if not clones.has(clone):
			continue
		for wall: Wall in walls:
			if wall.hits_left <= 0 or wall.end_tick <= race.tick:
				continue
			if _wall_push(wall, clone.frame, clone.rest_height, clone.size) != Vector2.ZERO:
				wall.hits_left -= 1
				if clone.invulnerable_until > race.tick:
					clone.invulnerable_until = 0
				else:
					destroy_clone(clone, wall.owner)
				break


func _clone_spawn_frame(origin: Vector3, along: float, route: int, offset: float, height: float) -> Transform3D:
	var frame := _decoy_frame(along, route, offset, height)
	if frame != Transform3D.IDENTITY and not shot_blocked(origin, frame.origin, 0.0):
		return frame
	return Transform3D.IDENTITY


func add_clone(effect: CloneEffect, power: PowerDef, owner: int, _ticks: int = 0) -> Clone:
	destroy_clone_of(owner, -1, false)
	var kart := race.karts[owner]
	var clone := Clone.new()
	clone.id = _next_decoy_id
	_next_decoy_id += 1
	clone.owner = owner
	clone.effect = effect
	clone.power = power
	clone.born_tick = race.tick
	clone.end_tick = 0x7fffffff
	clone.rest_height = kart.rest_height()
	clone.size = kart.stats.chassis_size
	clone.speed = clampf(kart.get_forward_speed(), 0.0, kart.stats.max_speed * CloneEffect.PACE_FACTOR)
	if race.track != null:
		var path := race.track.path
		var along := race.track_distance(owner)
		var route := race.track_route(owner)
		var origin := kart.state.transform.origin
		var offset := path.lateral_offset(origin, along, route)
		var room := maxf(0.0, race.track.definition.road_width * 0.5 - clone.size.x * 0.5 - 0.35)
		var stagger := clone.size.x + 0.65
		var side_off := clampf(offset + (-stagger if offset > 0.0 else stagger), -room, room)
		var center_off := clampf(offset, -room, room)
		var ahead_along := fposmod(along + effect.spawn_lead / path.stretch_at(along, route),
				path.total_length)
		var ahead_route := route if path.on_branch(ahead_along, route) else 0
		var spawn_along := ahead_along
		var spawn_route := ahead_route
		var spawn_offset := side_off
		var frame := _clone_spawn_frame(origin, ahead_along, ahead_route, side_off, clone.rest_height)
		if frame == Transform3D.IDENTITY:
			spawn_offset = center_off
			frame = _clone_spawn_frame(origin, ahead_along, ahead_route, center_off, clone.rest_height)
		if frame == Transform3D.IDENTITY:
			spawn_along = along
			spawn_route = route
			spawn_offset = side_off
			frame = _clone_spawn_frame(origin, along, route, side_off, clone.rest_height)
		if frame == Transform3D.IDENTITY:
			spawn_offset = center_off
			frame = _decoy_frame(along, route, center_off, clone.rest_height)
		if frame == Transform3D.IDENTITY:
			var fallback := path.frame_at(along, route)
			frame = Transform3D(fallback.basis, origin)
		clone.along = spawn_along
		clone.route = spawn_route
		clone.offset = spawn_offset
		clone.frame = frame
		clone.previous = frame.origin
		clone.line = effect.choose_line(race.track, clone.route)
		clone.line_index = clone.line.closest_index(frame.origin, -1, 6, 24, clone.along)
	else:
		clone.frame = kart.state.transform
		clone.previous = clone.frame.origin
	decoys.append(clone)
	clones.append(clone)
	clone_spawned.emit(owner)
	return clone


func active_clone(owner: int) -> Clone:
	for clone: Clone in clones:
		if clone.owner == owner:
			return clone
	return null


## An attack spent on a copy. A Clone may have picked up a shield.
func hit_decoy(copy: Decoy, source: int) -> void:
	if copy is Clone:
		var clone := copy as Clone
		if clone.invulnerable_until > race.tick:
			clone.invulnerable_until = 0
		else:
			destroy_clone(clone, source)
	else:
		decoys.erase(copy)


func destroy_clone(clone: Clone, by_slot: int = -1, end_owner_effect: bool = true) -> void:
	if clone == null:
		return
	var existed := clones.has(clone) or decoys.has(clone)
	clones.erase(clone)
	decoys.erase(clone)
	if not existed:
		return
	if end_owner_effect and race != null and clone.owner >= 0 and clone.owner < race.karts.size():
		var running := CloneEffect.on_kart(race.karts[clone.owner])
		if running != null:
			end_effect(clone.owner, running)
	clone_destroyed.emit(clone.owner, by_slot)


func destroy_clone_of(owner: int, by_slot: int = -1, end_owner_effect: bool = true) -> bool:
	var target: Clone = null
	for clone: Clone in clones:
		if clone.owner == owner:
			target = clone
			break
	if target == null:
		return false
	destroy_clone(target, by_slot, end_owner_effect)
	return true


func _clone_safe_from(clone: Clone, hazard: Hazard) -> bool:
	if clone.star_ticks > 0:
		return true
	if same_team(clone.owner, hazard.owner):
		return true
	if hazard.clone_id == clone.id and race.tick < hazard.born_tick + 30:
		return true
	if hazard.owner == clone.owner and race.tick < hazard.owner_safe_until:
		return true
	return false


func ground_hit_from(point: Vector3, from_height: float, depth: float) -> Dictionary:
	return _ground_hit(point, from_height, depth)


func has_finished_slot(index: int) -> bool:
	return _has_finished(index)


func _decoy_frame(along: float, route: int, offset: float, height: float) -> Transform3D:
	var frame := race.track.path.frame_at(along, route)
	var foot := frame.origin + frame.basis.x * offset
	_ray.from = foot + frame.basis.y * 1.0
	_ray.to = foot - frame.basis.y * 0.6
	var support := race.track.get_world_3d().direct_space_state.intersect_ray(_ray)
	if support.is_empty() or not support["collider"] is TrackSurface:
		return Transform3D.IDENTITY
	var ground: Vector3 = support["position"]
	return Transform3D(frame.basis, ground + frame.basis.y * height)


func decoy_on_ribbon(decoy: Decoy, along: float, route: int) -> bool:
	var path := race.track.path
	var gap := absf(wrapf(decoy.along - along, -path.total_length * 0.5, path.total_length * 0.5))
	return decoy.route == route and gap * path.stretch_at(along, route) <= 6.0


## The nearest visible copy on the same stretch, in front (or behind) and
## closer along the road than the original target, when it has one; an active
## Clone protecting `target` also intercepts shots aimed at its launcher.
func aimed_decoy(index: int, reach: float, side: float, aim_dot: float, target: int = -1,
		believes: Callable = Callable()) -> Decoy:
	if decoys.is_empty():
		return null
	var path := race.track.path
	var along := race.track_distance(index)
	var route := race.track_route(index)
	var from := race.karts[index].state.transform
	var nearest := reach
	if target >= 0:
		nearest = minf(nearest, side * wrapf(race.track_distance(target) - along,
				-path.total_length * 0.5, path.total_length * 0.5))
	var found: Decoy = null
	var found_gap := reach + 1.0
	for decoy: Decoy in decoys:
		if decoy.owner == index or isolated_apart(index, decoy.owner) or same_team(index, decoy.owner) \
				or decoy.route != route or decoy.end_tick <= race.tick:
			continue
		var gap := side * wrapf(decoy.along - along, -path.total_length * 0.5, path.total_length * 0.5)
		var delta := decoy.frame.origin - from.origin
		var protects_target := decoy is Clone and target >= 0 and decoy.owner == target
		if gap <= 0.0 or (gap >= nearest and not protects_target) or delta.length_squared() > reach * reach \
				or absf(delta.y) > HEIGHT_CLEARANCE or delta.normalized().dot(-side * from.basis.z) < aim_dot:
			continue
		if protects_target and gap >= found_gap:
			continue
		if not protects_target and found is Clone and found.owner == target and gap >= found_gap:
			continue
		if believes.is_valid() and not believes.call(decoy):
			continue
		if not shot_blocked(from.origin, decoy.frame.origin, 0.0, index):
			nearest = minf(nearest, gap)
			found_gap = gap
			found = decoy
	return found


## First fraction of the shot sweep touching a copy, in its moving frame.
## Values greater than one mean there was no contact.
static func decoy_contact(decoy: Decoy, from: Vector3, to: Vector3, radius: float) -> float:
	var inverse := decoy.frame.affine_inverse()
	var start := inverse * (from + decoy.frame.origin - decoy.previous)
	var end := inverse * to
	var bounds := AABB(-decoy.size * 0.5, decoy.size).grow(radius)
	if bounds.has_point(start):
		return 0.0
	var entry: Variant = bounds.intersects_segment(start, end)
	if entry == null:
		return 2.0
	return start.distance_to(entry as Vector3) / start.distance_to(end)


# --- Clouds --------------------------------------------------------------------

## Puts a cloud of brick `effect` of `power`, sent by kart `owner`, over
## kart `aimed` (CloudEffect.over_kart) or over the road ahead of it
## (cloud_place()). It forms now and is wet from form_time on. Returns it.
func add_cloud(effect: CloudEffect, power: PowerDef, owner: int, aimed: int) -> Cloud:
	var cloud := Cloud.new()
	cloud.effect = effect
	cloud.power = power
	cloud.owner = owner
	cloud.born_tick = race.tick
	cloud.wet_tick = race.tick + Simulation.ticks(effect.form_time)
	cloud.end_tick = cloud.wet_tick + Simulation.ticks(effect.duration)
	cloud.reached.resize(race.karts.size())
	if effect.whole_track:
		cloud.over = -1
	elif effect.over_kart:
		cloud.over = aimed
	else:
		var place := cloud_place(effect, aimed)
		cloud.along = place[0]
		cloud.route = int(place[1])
		cloud.low = place[2]
		cloud.high = place[3]
		var path := race.track.path
		cloud.span = effect.length / path.stretch_at(cloud.along, cloud.route)
		var steps := maxi(1, ceili(effect.length / CLOUD_STEP))
		for k: int in steps + 1:
			cloud.frames.append(path.frame_at(cloud.along + cloud.span * k / steps, cloud.route))
	cloud.id = _next_id
	_next_id += 1
	clouds.append(cloud)
	if clouds.size() > MAX_CLOUDS:
		clouds.remove_at(0)
	return cloud


## Where a cloud of `effect` aimed at kart `aimed` lies over the road: [0]
## its near end along the centre line, [1] its route, [2] and [3] its
## edges across the road (low, high). It starts lead_time ahead of the kart
## at its speed (lead_min at least), as wide as width_share of the road,
## centred on the kart's place across it but kept on the road. The bots
## work it out the same way.
func cloud_place(effect: CloudEffect, aimed: int) -> PackedFloat64Array:
	var path := race.track.path
	var kart := race.karts[aimed]
	var along := race.track_distance(aimed)
	var route := race.track_route(aimed)
	var offset := path.lateral_offset(kart.state.transform.origin, along, route)
	var lead := maxf(effect.lead_min, maxf(kart.get_forward_speed(), 0.0) * effect.lead_time)
	var start := fposmod(along + lead / path.stretch_at(along, route), path.total_length)
	if not path.on_branch(start, route):
		route = 0
	var road_half := race.track.definition.road_width * 0.5
	var half := minf(road_half * effect.width_share, road_half)
	var centre := clampf(offset, -road_half + half, road_half - half)
	return PackedFloat64Array([start, route, centre - half, centre + half])


## Wet now: formed, and not over yet.
func is_wet(cloud: Cloud) -> bool:
	return world_tick() >= cloud.wet_tick and world_tick() < cloud.end_tick


## Kart `index` is under `cloud`: the kart it hangs over, or, lying over the
## road, the kart's centre within its stretch and across it (CLOUD_TOUCH
## past its edges), not far below or above the road there.
func is_under(cloud: Cloud, index: int) -> bool:
	if cloud.effect != null and cloud.effect.whole_track:
		return true
	if cloud.over >= 0:
		return index == cloud.over
	var point := race.karts[index].state.transform.origin
	var last := cloud.frames.size() - 1
	var half_step := cloud.effect.length / maxf(last, 1) * 0.5
	for k: int in cloud.frames.size():
		var frame := cloud.frames[k]
		var local := point - frame.origin
		var along := local.dot(-frame.basis.z)
		if along < (-half_step if k > 0 else 0.0) or along > (half_step if k < last else 0.0):
			continue
		var across := local.dot(frame.basis.x)
		var up := local.dot(frame.basis.y)
		return across > cloud.low - CLOUD_TOUCH and across < cloud.high + CLOUD_TOUCH \
				and up > -CLOUD_BELOW and up < CLOUD_ABOVE
	return false


## Clouds over end; those wet wet the karts under them: once through the
## gate, then for as long as they stay under (wet()). A cloud over a kart
## that finished goes.
func _rain(tick: int) -> void:
	var k := 0
	while k < clouds.size():
		var cloud := clouds[k]
		if tick >= cloud.end_tick or (cloud.over >= 0 and _has_finished(cloud.over)):
			clouds.remove_at(k)
			continue
		k += 1
		if tick < cloud.wet_tick:
			continue
		for i: int in race.karts.size():
			if i == cloud.owner or isolated_apart(i, cloud.owner) or same_team(i, cloud.owner) \
					or cloud.reached[i] == 2 or _has_finished(i) or not is_under(cloud, i):
				continue
			if cloud.reached[i] == 0:
				match strike(i, Strike.new(cloud.owner, cloud.power, cloud.effect)):
					Outcome.LANDED:
						cloud.reached[i] = 1
					Outcome.STOPPED:
						cloud.reached[i] = 2
			elif not is_invisible(i):
				wet(i, cloud.power, cloud.effect, cloud.owner)


## Kart `index`, under a cloud of brick `effect` of `power` sent by kart
## `source`, slides wet_after more from now: the rain lasting on it lasts
## that long at least. Already wet by another cloud, that one lasts on
## (rain does not add up).
func wet(index: int, power: PowerDef, effect: CloudEffect, source: int) -> void:
	add_slipping(index, power, effect, effect.wet_after, source)


## Launches a glowing Flash orb above `owner` that bursts after FLASH_WAIT_TIME.
func add_flash(effect: VisionEffect, power: PowerDef, owner: int) -> VisionEffect.FlashBall:
	var ball := VisionEffect.FlashBall.new()
	ball.id = _next_id
	_next_id += 1
	ball.owner = owner
	ball.power = power
	ball.effect = effect
	ball.born_tick = race.tick
	ball.explode_tick = race.tick + Simulation.ticks(VisionEffect.FLASH_WAIT_TIME)
	ball.position = effect.ball_position(self, ball)
	flashes.append(ball)
	if flashes.size() > MAX_CLOUDS:
		flashes.remove_at(0)
	return ball


func _advance_flashes(tick: int) -> void:
	var k := 0
	while k < flashes.size():
		var ball := flashes[k]
		ball.position = ball.effect.ball_position(self, ball)
		if tick >= ball.explode_tick:
			flashes.remove_at(k)
			ball.effect.explode_ball(self, ball)
			flash_exploded.emit(ball.position, ball.power.color if ball.power != null else Color.WHITE)
			continue
		k += 1


## Rain and patches share one slippery effect, refreshed by either.
func add_slipping(index: int, power: PowerDef, effect: PowerEffect, after: float, source: int) -> void:
	if SoinEffect.on_kart(race.karts[index]) != null:
		return
	var ticks := Simulation.ticks(after) + 1
	for running: RunningEffect in race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and (running.effect is CloudEffect
				or running.effect is SlipHazardEffect):
			running.ticks_left = maxi(running.ticks_left, ticks)
			_share_lasting(index, running)
			return
	add_lasting(index, power, effect, ticks, source)


## Kart `index` is wet: rain lasts on it (CloudEffect).
func is_wet_kart(index: int) -> bool:
	for running: RunningEffect in race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is CloudEffect:
			return true
	return false


# --- Walls ---------------------------------------------------------------------

## Puts a wall of brick `effect` of `power` behind kart `owner`
## (wall_place()), from now on for its duration. Returns it.
func add_wall(effect: WallEffect, power: PowerDef, owner: int) -> Wall:
	return add_wall_at(effect, power, owner, wall_place(effect, owner))


## Puts a wall at precomputed road coords `place` ([along, route, low, high]).
func add_wall_at(effect: WallEffect, power: PowerDef, owner: int, place: PackedFloat64Array) -> Wall:
	var wall := Wall.new()
	wall.effect = effect
	wall.power = power
	wall.owner = owner
	wall.along = place[0]
	wall.route = int(place[1])
	wall.low = place[2]
	wall.high = place[3]
	var frame := race.track.path.frame_at(wall.along, wall.route)
	var foot := frame.origin + frame.basis.x * (wall.low + wall.high) * 0.5
	# On the ground there (a ramp rises above the centre line).
	var ground := _ground_under(foot, foot.y + GROUND_SEARCH, GROUND_SEARCH + 1.0)
	if not is_nan(ground):
		foot.y = ground
	wall.frame = Transform3D(frame.basis.orthonormalized(), foot)
	wall.born_tick = race.tick
	wall.end_tick = race.tick + Simulation.ticks(effect.duration)
	wall.hits_left = effect.hits
	wall.touching.resize(race.karts.size())
	wall.id = _next_id
	_next_id += 1
	walls.append(wall)
	if walls.size() > MAX_WALLS:
		walls.remove_at(0)
	return wall


## Where a wall of `effect` put by kart `index` stands: [0] along the
## centre line, [1] its route, [2] and [3] its edges across the road (low,
## high). Just behind the kart (the way it faces), with LAUNCH_GAP between
## them, as wide as width_share of the road, centred on the kart's place
## across it but leaving WALL_EDGE_ROOM of road at each end (a way round
## on both sides; in the middle when the road is too narrow for that). The bots work it out the same way.
func wall_place(effect: WallEffect, index: int) -> PackedFloat64Array:
	var kart := race.karts[index]
	return wall_place_at(effect, kart.state.transform, race.track_distance(index),
			race.track_route(index), kart.stats.chassis_size)


func wall_place_at(effect: WallEffect, xform: Transform3D, along: float, route: int,
		size: Vector3) -> PackedFloat64Array:
	var path := race.track.path
	var offset := path.lateral_offset(xform.origin, along, route)
	var way := 1.0 if _flat_forward(xform).dot(-path.frame_at(along, route).basis.z) >= 0.0 else -1.0
	var behind := size.z * 0.5 + LAUNCH_GAP + effect.thickness * 0.5
	var at := fposmod(along - way * behind / path.stretch_at(along, route), path.total_length)
	if not path.on_branch(at, route):
		route = 0
	var road_half := race.track.definition.road_width * 0.5
	var half := minf(road_half * effect.width_share, road_half)
	var bound := maxf(road_half - half - WALL_EDGE_ROOM, 0.0)
	var centre := clampf(offset, -bound, bound)
	return PackedFloat64Array([at, route, centre - half, centre + half])


## Karts against the walls, once every kart moved and karts pushed each
## other apart (called by the referee). A kart touching a wall is pushed
## out of it (WALL_MAX_SHIFT a tick at most) and stops going further into
## it. A kart that runs into it (a choc: closing faster than
## WALL_HIT_SPEED, not touching it the tick before, not spinning) wears
## it down and goes through the gate, unless the wall is its own (only an
## untouchable kart passes then): the kart's speed is turned along the
## wall (_deflect()), WallEffect.speed_kept of it if the choc lands (more
## if it needs it to slide past the wall's end), all of it otherwise. A kart only butting against it meets it as a wall of the
## track (_against()). A ghost goes through; a kart flying over the wall's top too. Walls in
## the order they were put, karts in slot order. Nothing without walls.
func bump_walls() -> void:
	if walls.is_empty():
		return
	for wall: Wall in walls:
		for k: int in race.karts.size():
			if authoritative or not race.is_driven_elsewhere(k):
				_bump(wall, k)
	if authoritative:
		_drop_walls(race.tick)


func _wall_push(wall: Wall, xform: Transform3D, rest_height: float, size: Vector3) -> Vector2:
	var basis := wall.frame.basis
	var rel := xform.origin - wall.frame.origin
	var up := rel.dot(basis.y)
	if up < -WALL_BELOW or up - rest_height > wall.effect.height:
		return Vector2.ZERO
	var radius := size.x * 0.5
	var half := maxf(0.0, size.z * 0.5 - radius)
	var width := wall.half_width()
	var depth := wall.effect.thickness * 0.5
	var centre := Vector2(rel.dot(basis.x), rel.dot(basis.z))
	if absf(centre.x) > width + half + radius or absf(centre.y) > depth + half + radius:
		return Vector2.ZERO
	var forward := -xform.basis.z
	var heading := Vector2(forward.dot(basis.x), forward.dot(basis.z))
	heading = heading.normalized() if heading.length_squared() > KartContacts.EPSILON else Vector2(0.0, -1.0)
	return _out_of_box(centre - heading * half, centre + heading * half, radius, width, depth, centre)


## Kart `index` against `wall` (bump_walls()).
func _bump(wall: Wall, index: int) -> void:
	if race.is_eliminated(index):
		return
	var kart := race.karts[index]
	var was_touching := wall.touching[index] == 1
	wall.touching[index] = 0
	if wall.hits_left <= 0 or kart.levers().ghost or isolated_apart(index, wall.owner):
		return
	var basis := wall.frame.basis
	var xform := kart.state.transform
	var push := _wall_push(wall, xform, kart.rest_height(), kart.stats.chassis_size)
	if push == Vector2.ZERO:
		return
	var across := (xform.origin - wall.frame.origin).dot(basis.x)
	var normal := (basis.x * push.x + basis.z * push.y).normalized()
	var velocity := kart.state.velocity
	var closing := -velocity.dot(normal)
	var choc := closing > WALL_HIT_SPEED and not was_touching and not kart.is_spinning()
	wall.touching[index] = 1
	var slowed := false
	if choc:
		if authoritative:
			wall.hits_left -= 1
		if not authoritative:
			slowed = not is_protected(index)
		elif index == wall.owner:
			slowed = not passes(index, null)
		else:
			slowed = strike(index, Strike.new(wall.owner, wall.power, wall.effect)) == Outcome.LANDED
	var after := velocity
	if choc:
		after = _deflect(kart, wall, velocity, normal, across, wall.effect.speed_kept if slowed else 1.0)
	elif closing > 0.0:
		after = _against(velocity, normal, kart.stats)
	if not race.is_driven_elsewhere(index):
		kart.apply_contact(normal * minf(push.length(), WALL_MAX_SHIFT), after - velocity)
	if slowed and authoritative:
		FragileEffect.break_mark(self, index, index == wall.owner)


## Velocity of a kart going at `velocity` into a wall facing it with
## `normal` (out of the wall), only butting against it (no choc): as
## against a wall of the track
## (Kart._respond_to_contact), its speed along the wall less a friction
## that grows with how square it came, a share of the rest bounced back.
static func _against(velocity: Vector3, normal: Vector3, stats: KartStats) -> Vector3:
	var into := velocity.dot(normal)
	if into >= 0.0:
		return velocity
	var impact := -into / velocity.length()
	var along := velocity - normal * into
	return along * (1.0 - stats.wall_friction * impact * impact) - normal * (into * stats.wall_bounce)


## Velocity of `kart` going at `velocity` after a choc on `wall`, which
## faces it with `normal` (out of the wall, toward the kart), the kart
## `across` the wall's middle (to its right): `kept` of its speed over the
## road (all of it when the choc did not land), along the wall, and a
## little away from it. On a face of the wall, it slides toward the nearer
## end (unless it came along the face the other way), at least fast enough
## for its grip to carry it past that end (WALL_CLEARANCE beyond), never
## faster than it came: else it would be left nose against the wall.
func _deflect(kart: Kart, wall: Wall, velocity: Vector3, normal: Vector3, across: float, kept: float) -> Vector3:
	var basis := wall.frame.basis
	var up := basis.y
	var climb := velocity.dot(up)
	var flat := velocity - up * climb
	var speed := flat.length()
	var along := flat - normal * flat.dot(normal)
	# At an end of the wall: along the road, the way the kart faces when it
	# came straight at it.
	var facing := 1.0 if (-kart.state.transform.basis.z).dot(-basis.z) >= 0.0 else -1.0
	var way := along.normalized() if along.length() > WALL_STRAIGHT * speed else -basis.z * facing
	var slide := speed * kept
	if absf(normal.dot(basis.x)) < 0.5:
		# On a face of the wall (not an end): toward its nearer end, unless
		# it came along the face toward the other end (WALL_GLANCING).
		var nearer := 1.0 if across >= 0.0 else -1.0
		if along.dot(basis.x) * nearer < -WALL_GLANCING * speed:
			nearer = -nearer
		way = basis.x * nearer
		var to_end := wall.half_width() + kart.stats.chassis_size.x * 0.5 + WALL_CLEARANCE - across * nearer
		slide = maxf(slide, minf(sqrt(2.0 * kart.stats.max_grip * maxf(to_end, 0.0)), speed))
	return way * slide + normal * WALL_REBOUND + up * climb


## How far to move a kart, seen from above in the wall's frame (x across
## the road, y along it), to get it out of a wall `width` and `depth` from
## its middle each way: the kart is a capsule from `tail` to `head` of
## `radius`, its middle at `centre`. Zero when they do not touch. When the
## kart's middle segment is in the wall, out along the axis that moves it
## least, to the side of the wall its middle is on.
static func _out_of_box(tail: Vector2, head: Vector2, radius: float, width: float, depth: float,
		centre: Vector2) -> Vector2:
	var near := _box_contact(tail, head, width, depth)
	if near.is_empty():
		var out_x := (width + radius - minf(tail.x, head.x)) if centre.x >= 0.0 \
				else (-width - radius - maxf(tail.x, head.x))
		var out_y := (depth + radius - minf(tail.y, head.y)) if centre.y >= 0.0 \
				else (-depth - radius - maxf(tail.y, head.y))
		return Vector2(out_x, 0.0) if absf(out_x) < absf(out_y) else Vector2(0.0, out_y)
	var gap := near[0] - near[1]
	var distance := gap.length()
	if distance >= radius or distance <= KartContacts.EPSILON:
		return Vector2.ZERO
	return gap / distance * (radius - distance)


## Closest points of the segment from `a` to `b` ([0]) and of a box
## `width` and `depth` from its middle each way ([1]), seen from above;
## empty when the segment goes into the box.
static func _box_contact(a: Vector2, b: Vector2, width: float, depth: float) -> PackedVector2Array:
	var corners := [Vector2(-width, -depth), Vector2(width, -depth), Vector2(width, depth), Vector2(-width, depth)]
	for point: Vector2 in [a, b]:
		if absf(point.x) <= width and absf(point.y) <= depth:
			return PackedVector2Array()
	for k: int in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[k], corners[(k + 1) % 4]) != null:
			return PackedVector2Array()
	var best := INF
	var found := PackedVector2Array([a, a])
	for point: Vector2 in [a, b]:
		var on_box := Vector2(clampf(point.x, -width, width), clampf(point.y, -depth, depth))
		if point.distance_to(on_box) < best:
			best = point.distance_to(on_box)
			found = PackedVector2Array([point, on_box])
	for corner: Vector2 in corners:
		var on_segment := Geometry2D.get_closest_point_to_segment(corner, a, b)
		if on_segment.distance_to(corner) < best:
			best = on_segment.distance_to(corner)
			found = PackedVector2Array([on_segment, corner])
	return found


## The wall standing in the way of `hazard` this tick: its path, seen from
## above, within its radius of the wall, at its height. Null for none.
func wall_in_way(hazard: Hazard) -> Wall:
	for wall: Wall in walls:
		if wall.hits_left <= 0 or isolated_apart(hazard.owner, wall.owner):
			continue
		var basis := wall.frame.basis
		var from := hazard.previous - wall.frame.origin
		var to := hazard.position - wall.frame.origin
		var up := to.dot(basis.y)
		if up < -WALL_BELOW or up - hazard.effect.radius > wall.effect.height:
			continue
		var near := _box_contact(Vector2(from.dot(basis.x), from.dot(basis.z)), Vector2(to.dot(basis.x), to.dot(basis.z)),
				wall.half_width(), wall.effect.thickness * 0.5)
		if near.is_empty() or near[0].distance_to(near[1]) < hazard.effect.radius:
			return wall
	return null


## Hazards running along the road stop at the walls they touch (one with a
## blast explodes there), wearing them down.
func _stop_at_walls() -> void:
	if walls.is_empty():
		return
	var k := 0
	while k < hazards.size():
		var hazard := hazards[k]
		var wall: Wall = null
		if hazard.effect.moves() and not is_flying(hazard) and not hazard.effect is RicochetEffect:
			wall = wall_in_way(hazard)
		if wall == null:
			k += 1
			continue
		hazards.remove_at(k)
		wall.hits_left -= 1
		if hazard.effect.explodes():
			_explode(hazard)


## Walls over (their time, or their chocs) go.
func _drop_walls(tick: int) -> void:
	for k: int in range(walls.size() - 1, -1, -1):
		if tick >= walls[k].end_tick or walls[k].hits_left <= 0:
			walls.remove_at(k)


# --- Giants --------------------------------------------------------------------

## Registers a crush zone for Giant kart `owner` matching its enlarged look.
func add_giant(effect: GiantEffect, power: PowerDef, owner: int) -> GiantZone:
	for k: int in range(giants.size() - 1, -1, -1):
		if giants[k].owner == owner:
			giants.remove_at(k)
	var zone := GiantZone.new()
	zone.id = _next_id
	_next_id += 1
	zone.effect = effect
	zone.power = power
	zone.owner = owner
	zone.end_tick = race.tick + Simulation.ticks(effect.duration)
	zone.reached.resize(race.karts.size())
	giants.append(zone)
	return zone


## Each active Giant crushes karts touched by its enlarged visual zone once
## through strike() (shields and untouchability protect them).
func _crush_karts(tick: int) -> void:
	var k := 0
	while k < giants.size():
		var zone := giants[k]
		if tick >= zone.end_tick or _has_finished(zone.owner) \
				or GiantEffect.on_kart(race.karts[zone.owner]) == null:
			giants.remove_at(k)
			continue
		k += 1
		if zone.effect.squash == null:
			continue
		var giant := race.karts[zone.owner]
		var scale := zone.effect.visual_scale * ShrinkEffect.scale_of(giant)
		for other: int in race.karts.size():
			if other == zone.owner or zone.reached[other] != 0 or _has_finished(other) \
					or isolated_apart(zone.owner, other):
				continue
			var target := race.karts[other]
			if not _karts_overlap(giant, scale, target, ShrinkEffect.scale_of(target)):
				continue
			match strike(other, Strike.new(zone.owner, zone.power, zone.effect.squash)):
				Outcome.LANDED:
					zone.reached[other] = 1
				Outcome.STOPPED:
					zone.reached[other] = 2
		if not clones.is_empty():
			for clone: Clone in clones.duplicate():
				if clone.owner == zone.owner:
					continue
				if _capsules_overlap(giant.state.transform, giant.stats.chassis_size, scale,
						clone.frame, clone.size, 1.0):
					if clone.invulnerable_until > tick:
						clone.invulnerable_until = 0
					else:
						destroy_clone(clone, zone.owner)


# --- Shrunk karts --------------------------------------------------------------

## Registers a small touch zone for shrunk kart `owner` matching its scaled look.
func add_shrink(effect: ShrinkEffect, power: PowerDef, owner: int) -> ShrinkZone:
	var end_tick := race.tick + Simulation.ticks(effect.duration)
	for existing: ShrinkZone in shrinks:
		if existing.owner == owner:
			existing.effect = effect
			existing.power = power
			existing.end_tick = maxi(existing.end_tick, end_tick)
			return existing
	var zone := ShrinkZone.new()
	zone.id = _next_id
	_next_id += 1
	zone.effect = effect
	zone.power = power
	zone.owner = owner
	zone.end_tick = end_tick
	zone.touching.resize(race.karts.size())
	shrinks.append(zone)
	return zone


## Each shrunk kart spins out via strike() when a normal (non-shrunk, non-ghost)
## kart enters its small visual zone, once per overlap.
func _shrink_contacts(tick: int) -> void:
	var k := 0
	while k < shrinks.size():
		var zone := shrinks[k]
		if tick >= zone.end_tick or _has_finished(zone.owner) \
				or ShrinkEffect.on_kart(race.karts[zone.owner]) == null:
			shrinks.remove_at(k)
			continue
		k += 1
		var shrunk := race.karts[zone.owner]
		var shrink_scale := zone.effect.visual_scale.x * GiantEffect.scale_of(shrunk)
		for other: int in race.karts.size():
			if other == zone.owner or _has_finished(other) or isolated_apart(zone.owner, other):
				zone.touching[other] = 0
				continue
			var other_kart := race.karts[other]
			if other_kart.levers().ghost or ShrinkEffect.on_kart(other_kart) != null:
				zone.touching[other] = 0
				continue
			var overlap := _karts_overlap(shrunk, shrink_scale, other_kart, GiantEffect.scale_of(other_kart))
			var was_touching := zone.touching[other] == 1
			zone.touching[other] = 1 if overlap else 0
			if overlap and not was_touching and not shrunk.is_spinning() and zone.effect.touch_hit != null:
				strike(zone.owner, Strike.new(other, zone.power, zone.effect.touch_hit))


static func _karts_overlap(kart_a: Kart, scale_a: float, kart_b: Kart, scale_b: float = 1.0) -> bool:
	return _capsules_overlap(kart_a.state.transform, kart_a.stats.chassis_size, scale_a,
			kart_b.state.transform, kart_b.stats.chassis_size, scale_b)


static func _capsules_overlap(ax: Transform3D, a_size: Vector3, scale_a: float,
		bx: Transform3D, b_size: Vector3, scale_b: float = 1.0) -> bool:
	var max_scale := maxf(scale_a, scale_b)
	var clearance := HEIGHT_CLEARANCE * max_scale if max_scale > 1.0 else KartContacts.HEIGHT_CLEARANCE
	if absf(ax.origin.y - bx.origin.y) > clearance:
		return false
	var sa := a_size * scale_a
	var a_radius := sa.x * 0.5
	var a_half := maxf(0.0, sa.z * 0.5 - a_radius)
	var a_centre := _flat(ax.origin)
	var a_fwd := Vector2(-ax.basis.z.x, -ax.basis.z.z)
	a_fwd = a_fwd.normalized() if a_fwd.length_squared() > KartContacts.EPSILON else Vector2(0.0, -1.0)
	var sb := b_size * scale_b
	var b_radius := sb.x * 0.5
	var b_half := maxf(0.0, sb.z * 0.5 - b_radius)
	var b_centre := _flat(bx.origin)
	var b_fwd := Vector2(-bx.basis.z.x, -bx.basis.z.z)
	b_fwd = b_fwd.normalized() if b_fwd.length_squared() > KartContacts.EPSILON else Vector2(0.0, -1.0)
	if a_centre.distance_to(b_centre) > a_half + a_radius + b_half + b_radius:
		return false
	var closest := KartContacts.closest_points(a_centre - a_fwd * a_half, a_centre + a_fwd * a_half,
			b_centre - b_fwd * b_half, b_centre + b_fwd * b_half)
	return closest[0].distance_to(closest[1]) < a_radius + b_radius


# --- Rifts ---------------------------------------------------------------------

func add_rift(effect: RiftEffect, power: PowerDef, owner: int, opened: RiftEffect.Open) -> Rift:
	var rift := Rift.new()
	rift.effect = effect
	rift.power = power
	rift.owner = owner
	rift.along = opened.entrance_along
	rift.exit_along = opened.exit_along
	rift.route = opened.route
	rift.low = opened.low
	rift.high = opened.high
	rift.exit_offset = opened.exit_offset
	rift.frame = opened.entrance_frame
	rift.exit_frame = opened.exit_frame
	rift.born_tick = race.tick
	rift.end_tick = race.tick + maxi(1, Simulation.ticks(effect.duration))
	rift.crossed.resize(race.karts.size())
	rift.id = _next_id
	_next_id += 1
	rifts.append(rift)
	return rift


func cross_rifts(before: PackedVector3Array, after: PackedVector3Array,
		skipped: PackedInt32Array = PackedInt32Array()) -> bool:
	if not authoritative or rifts.is_empty():
		return false
	var any := false
	for rift: Rift in rifts:
		if race.tick < rift.born_tick or race.tick >= rift.end_tick:
			continue
		for i: int in race.karts.size():
			if skipped.has(i) or isolated_apart(i, rift.owner):
				continue
			if rift.effect.cross(self, rift, i, before[i], after[i]):
				any = true
	return any


func _drop_rifts(tick: int) -> void:
	for k: int in range(rifts.size() - 1, -1, -1):
		if tick >= rifts[k].end_tick:
			rifts.remove_at(k)


# --- Geometry ------------------------------------------------------------------

## Read-only geometry checks for a ricochet. Neither probe provides its
## bounce normal. A raised ramp, a missing floor or an unexpected wall
## ends the shot, rather than snapping it to another ribbon.
func ricochet_supported(foot: Vector3) -> bool:
	var hit := _ground_hit(foot, foot.y + 0.35, 0.7)
	return not hit.is_empty() and (hit["normal"] as Vector3).y >= RicochetEffect.MIN_UP


func ricochet_path_clear(from: Vector3, to: Vector3) -> bool:
	if from.is_equal_approx(to):
		return true
	_ray.from = from
	_ray.to = to
	return race.track.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()

## True when a ball of `radius` going from `from` to `to` touched `kart`,
## seen from above as a capsule along its length (as in KartContacts).
func touches(kart: Kart, from: Vector3, to: Vector3, radius: float) -> bool:
	return _segment_touches_capsule(kart.state.transform, kart.stats.chassis_size, from, to, radius)


## True when a ball/box of `radius` going from `from` to `to` touched `copy`.
func copy_touches(copy: Decoy, from: Vector3, to: Vector3, radius: float) -> bool:
	return _segment_touches_capsule(copy.frame, copy.size, from, to, radius)


func _segment_touches_capsule(xform: Transform3D, size: Vector3, from: Vector3, to: Vector3,
		radius: float) -> bool:
	if absf(xform.origin.y - to.y) > HEIGHT_CLEARANCE:
		return false
	var kart_radius := size.x * 0.5
	var half := maxf(0.0, size.z * 0.5 - kart_radius)
	var centre := _flat(xform.origin)
	var forward := Vector2(-xform.basis.z.x, -xform.basis.z.z)
	forward = forward.normalized() if forward.length_squared() > KartContacts.EPSILON else Vector2(0.0, -1.0)
	var flat_from := _flat(from)
	var flat_to := _flat(to)
	var tail := centre - forward * half
	var head := centre + forward * half
	if flat_from == flat_to:
		# Boxes are points in this plane. Use the degenerate-segment case
		# of closest_points directly, without allocating the two results.
		var axis := head - tail
		var axis_sq := axis.dot(axis)
		var nearest := tail
		if axis_sq > KartContacts.EPSILON:
			var part := clampf(axis.dot(flat_from - tail) / axis_sq, 0.0, 1.0)
			nearest += axis * part
		return flat_from.distance_to(nearest) < radius + kart_radius
	var closest := KartContacts.closest_points(flat_from, flat_to, tail, head)
	return closest[0].distance_to(closest[1]) < radius + kart_radius


## Height of the ground under `point`, looking down from `from_height` over
## `depth` metres; NAN when there is none.
func _ground_under(point: Vector3, from_height: float, depth: float) -> float:
	var hit := _ground_hit(point, from_height, depth)
	if hit.is_empty():
		return NAN
	var where: Vector3 = hit["position"]
	return where.y


func _ground_hit(point: Vector3, from_height: float, depth: float) -> Dictionary:
	_ray.from = Vector3(point.x, from_height, point.z)
	_ray.to = Vector3(point.x, from_height - depth, point.z)
	return race.track.get_world_3d().direct_space_state.intersect_ray(_ray)


func _has_finished(index: int) -> bool:
	return race.is_out(index)


static func _flat_forward(xform: Transform3D) -> Vector3:
	var forward := -xform.basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD


static func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

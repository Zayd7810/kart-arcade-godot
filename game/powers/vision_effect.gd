class_name VisionEffect
extends PowerEffect
## Ink marks the common target at any distance. Flash launches a rising luminous
## sphere above the launcher that bursts after ~0.5 s and blinds any kart in
## camera view within 40 m with intensity scaled by distance.

const FLASH_WAIT_TIME: float = 0.5
const FLASH_MAX_DISTANCE: float = 40.0
const FLASH_CLOSE_DISTANCE: float = 10.0
const FLASH_MEDIUM_DISTANCE: float = 25.0
const FLASH_HALF_FOV_DEG: float = 55.0

const FLASH_TIER_CLOSE: int = 1
const FLASH_TIER_MEDIUM: int = 2
const FLASH_TIER_FAR: int = 3

@export_range(1.0, 40.0, 0.5) var reach: float = 12.0
@export_range(0.1, 5.0, 0.05) var duration: float = 2.4
@export_range(0.0, 4.0, 0.05) var hold_time: float = 0.65
@export var flash: bool = false
@export_range(1, 15) var steer_delay: int = 4
@export_range(0.0, 2.0, 0.05) var aim_error: float = 0.55


class FlashBall:
	var id: int = 0
	var owner: int = -1
	var power: PowerDef
	var effect: VisionEffect
	var born_tick: int = 0
	var explode_tick: int = 0
	var position := Vector3.ZERO


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func good_shot(powers: RacePowers, index: int) -> bool:
	if flash:
		for other: int in powers.targets(index, RacePowers.Target.OTHERS):
			if powers.is_protected(other, index) or powers.passes(other, null):
				continue
			if can_dazzle_now(powers, index, other):
				return true
		return false
	var found := powers.targets(index, RacePowers.Target.AHEAD_OR_BEHIND)
	if found.is_empty():
		return false
	var target := found[0]
	return not powers.is_protected(target, index) and on_kart(powers.race.karts[target]) == null


func can_dazzle_now(powers: RacePowers, owner: int, other: int) -> bool:
	var pos := ball_position_at(powers, owner, 1.0)
	return _sees_flash(powers, other, pos) > 0


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	if flash:
		powers.add_flash(self, power, index)
		return
	var found := powers.targets(index, RacePowers.Target.AHEAD_OR_BEHIND)
	if found.is_empty():
		return
	powers.strike(found[0], RacePowers.Strike.new(index, power, self))


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var mark := on_kart(powers.race.karts[victim])
	if mark != null:
		powers.end_effect(victim, mark)
	powers.add_lasting(victim, power, self, Simulation.ticks(duration), source)


func ball_position(powers: RacePowers, ball: FlashBall) -> Vector3:
	var total := maxi(1, ball.explode_tick - ball.born_tick)
	var share := clampf(float(powers.race.tick - ball.born_tick) / float(total), 0.0, 1.0)
	return ball_position_at(powers, ball.owner, share)


func ball_position_at(powers: RacePowers, owner: int, share: float) -> Vector3:
	var kart := powers.race.karts[owner]
	var xform := kart.state.transform
	return xform.origin + xform.basis.y * (kart.rest_height() + lerpf(0.8, 2.2, smoothstep(0.0, 1.0, share)))


func explode_ball(powers: RacePowers, ball: FlashBall) -> void:
	for other: int in powers.race.karts.size():
		if other == ball.owner or powers.has_finished_slot(other) or powers.race.is_eliminated(other) \
				or powers.isolated_apart(ball.owner, other) or powers.same_team(ball.owner, other):
			continue
		var tier := _sees_flash(powers, other, ball.position)
		if tier <= 0:
			continue
		powers.strike(other, RacePowers.Strike.new(ball.owner, ball.power, self),
				_land_flash.bind(powers, other, ball.owner, ball.power, tier))


func _land_flash(powers: RacePowers, victim: int, source: int, power: PowerDef, tier: int) -> void:
	var dur := tier_duration(tier)
	var mark := on_kart(powers.race.karts[victim])
	if mark != null:
		if (mark.effect as VisionEffect).flash and mark.count > 0 and mark.count < tier:
			return
		if mark.effect != self or mark.count != tier:
			powers.end_effect(victim, mark)
	powers.add_lasting(victim, power, self, Simulation.ticks(dur), source, tier)


func _sees_flash(powers: RacePowers, viewer: int, flash_pos: Vector3) -> int:
	var race := powers.race
	var kart := race.karts[viewer]
	var eye := kart.state.transform.origin + kart.state.transform.basis.y * (kart.rest_height() + 0.4)
	var to_flash := flash_pos - eye
	var dist := to_flash.length()
	if dist > FLASH_MAX_DISTANCE:
		return 0
	var input := race.get_input(viewer)
	if race.is_driven_elsewhere(viewer) and powers.remote_input.is_valid():
		input = powers.remote_input.call(viewer) as KartInput
	var look_back := input.look_back
	var view_dir := (kart.state.transform.basis.z if look_back else -kart.state.transform.basis.z).normalized()
	if dist > 0.05 and to_flash.normalized().dot(view_dir) < cos(deg_to_rad(FLASH_HALF_FOV_DEG)):
		return 0
	if dist > 0.25 and powers.shot_blocked(eye, flash_pos, 0.0, viewer):
		return 0
	if dist < FLASH_CLOSE_DISTANCE:
		return FLASH_TIER_CLOSE
	if dist < FLASH_MEDIUM_DISTANCE:
		return FLASH_TIER_MEDIUM
	return FLASH_TIER_FAR


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


func tier_duration(tier: int) -> float:
	if not flash:
		return duration
	match tier:
		FLASH_TIER_MEDIUM:
			return 1.25
		FLASH_TIER_FAR:
			return 0.45
		_:
			return duration


func tier_hold(tier: int) -> float:
	if not flash:
		return hold_time
	match tier:
		FLASH_TIER_MEDIUM:
			return 0.55
		FLASH_TIER_FAR:
			return 0.12
		_:
			return hold_time


func tier_peak_alpha(tier: int) -> float:
	if not flash:
		return 1.0
	match tier:
		FLASH_TIER_MEDIUM:
			return 0.85
		FLASH_TIER_FAR:
			return 0.55
		_:
			return 1.0


func opacity(ticks_left: int, tier: int = 0) -> float:
	var dur := tier_duration(tier) if flash else duration
	var hold := tier_hold(tier) if flash else hold_time
	var fade_ticks := maxi(1, Simulation.ticks(dur) - Simulation.ticks(hold))
	return smoothstep(0.0, float(fade_ticks), float(ticks_left)) * tier_peak_alpha(tier)


static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is VisionEffect:
			return running
	return null

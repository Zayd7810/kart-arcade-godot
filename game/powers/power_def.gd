class_name PowerDef
extends Resource
## What a kart sets off with a button: an item (ItemDef, out of the boxes)
## or an ulti (later, out of the gauge). The card common to both (docs §5.3,
## "la prise"): a name, a colour, what it does in a sentence, the bricks it
## is made of (PowerEffect), each set for it, how many times it can be used,
## an optional charge, its strong version, and when the bots use it. It goes
## off on the socket (RacePowers.fire) at a fresh press of its button, for a
## kart neither spinning out, nor finished, nor charging another power.
## A new power is a new file as long as its bricks exist; a brick of a new
## kind is coded once, then its variants are files too.

## When the bots use it: the moments they know how to spot (BotInputSource).
## Most can also be used once they have been held for bot_wait_max.
enum BotMoment {
	## The road ahead clear of turns for as long as its boosts last.
	CLEAR_ROAD,
	## A kart ahead, in the bot's line, within reach (of its hazard, if any).
	KART_AHEAD,
	## A kart following, in the bot's line, within reach.
	KART_BEHIND,
	## A hazard coming at the bot.
	HAZARD_COMING,
	## The longest stretch of rough ground on the bot's line coming up: held
	## for it, as long as it comes again before the finish.
	ROUGH_AHEAD,
	## The road ahead, as far as its boosts take the kart, one an autopilot
	## drives well: the bot's line on the road all along (no shortcut), no
	## moving obstacle of the track, no hazard lying near its place.
	ROAD_AHEAD,
	## Karts ahead its clouds will wet (CloudEffect): the kart just ahead,
	## unshielded, with a turn where the cloud will lie ahead of it; for
	## clouds over the karts, any kart ahead unshielded.
	CLOUD_TARGETS,
	## A wall put behind the bot (WallEffect) would stop something: a kart
	## following close, in its way, or a hazard running at the bot from
	## behind.
	WALL_BEHIND,
	## An imminent hazard the kart can dodge with a lateral step.
	DODGE_HAZARD,
	## A ground hazard that can't be dodged sideways in time.
	JUMP_HAZARD,
	## A clear road for a teleport, or a shot coming from behind.
	TELEPORT_AHEAD,
	## A clear shot at the kart just ahead, in the same lane.
	GRAPPLE_AHEAD,
	## A close, unprotected kart just ahead, in reach of a mark.
	MARK_AHEAD,
	## An unprotected kart ahead on a stretch with a nearby wall.
	RICOCHET_TARGET,
	## A kart in the path of a boomerang on the way out or back.
	BOOMERANG_TARGET,
	## The nearest kart ahead on the seeker's stretch of road.
	SEEKER_TARGET,
	## A close, unprotected follower in reach of a vision mark.
	VISION_BEHIND,
	## Several unprotected karts ahead can receive a Fragile mark.
	FRAGILE_AHEAD,
	## The next kart in the standings has an unused attack item in reach.
	STEAL_BEHIND,
	## A pursuer or shot approaches the place where a decoy will roll.
	DECOY_BEHIND,
	## Recover from a recent hit or a fall, with a safe place to return to.
	REWIND_RECOVERY,
	## The leader is far ahead and unprotected, with a safe place 3 s ago.
	LEADER_FAR,
	## A hazard is coming or another kart is close in the bot's lane.
	INVISIBILITY,
	## Unprotected rivals are racing into curves or near enough for Black Night.
	NIGHT_AHEAD,
	## A kart is ahead within reach for a place swap.
	SWAP_AHEAD,
	## At least two unprotected karts still racing are close around the bot.
	AROUND_CLOSE,
	## The kart just ahead in reach is near a wall, turn or hazard.
	PUPPET_AHEAD,
	## A pack or close kart ahead, or an incoming hazard (Giant ulti).
	GIANT_PACK,
	## Several unprotected karts close ahead (Shrink ulti).
	SHRINK_PACK,
	## A long safe road stretch ahead for an entry-exit rift portal.
	RIFT_AHEAD,
	## When an opponent or hazard is near enough for a Clone to cover and lure.
	CLONE,
	## At least two unprotected racing karts are within reach of an area ulti.
	PACK_TARGETS,
	## Several unprotected karts ahead in the meteor shower zone.
	METEOR_TARGETS,
	## An unprotected rival just ahead within duel reach (Isolation ulti).
	ISOLATION_AHEAD,
	## Clear road with low risk of being hit (Fonceur ulti).
	SUPER_BOOST,
	## Launcher has an active negative effect to clear.
	HEAL_SELF,
}

@export var display_name: String = ""
## What it does, in a sentence, for the screens that list it.
@export_multiline var description: String = ""
## On screen and on the track.
@export var color: Color = Color.WHITE
## Sound heard when it goes off (a name of SoundBank); empty: the sound of
## its first brick that has one (RaceAudio.BRICK_SOUNDS). Changes nothing
## in the race.
@export var sound: StringName = &""
## What it does when it goes off, brick after brick.
@export var effects: Array[PowerEffect] = []
## Times it can be used before it is gone (3 for a triple item).
@export_range(1, 5) var uses: int = 1
## Charged this long before it goes off, for all to see; a hit meanwhile
## wastes it. 0: at once.
@export_range(0.0, 3.0, 0.05) var charge_time: float = 0.0
## Given instead of it to karts far enough behind the leader (ItemRules);
## null for none. A strong version has none of its own.
@export var strong_version: PowerDef
## An attack with no counter but a shield (docs §5.3, "Attaques sans
## parade"): only for strong versions, and given only by the presets that
## allow such attacks (ItemRules.unparried_attacks).
@export var unparried: bool = false

@export_group("Bots")
@export var bot_moment := BotMoment.CLEAR_ROAD
## Held this long at most waiting for its moment, then used anyway.
@export_range(1.0, 60.0, 0.5) var bot_wait_max: float = 8.0


## Its first hazard brick; null for none.
func hazard() -> HazardEffect:
	for effect: PowerEffect in effects:
		if effect is HazardEffect:
			return effect as HazardEffect
	return null


## Its first cloud brick; null for none.
func cloud() -> CloudEffect:
	for effect: PowerEffect in effects:
		if effect is CloudEffect:
			return effect as CloudEffect
	return null


## Its first wall brick; null for none.
func wall() -> WallEffect:
	for effect: PowerEffect in effects:
		if effect is WallEffect:
			return effect as WallEffect
	return null


## Its first puppet brick; null for none.
func puppet() -> PuppetEffect:
	for effect: PowerEffect in effects:
		if effect is PuppetEffect:
			return effect as PuppetEffect
	return null


## Its first meteor shower brick; null for none.
func meteor() -> MeteorEffect:
	for effect: PowerEffect in effects:
		if effect is MeteorEffect:
			return effect as MeteorEffect
	return null


## How long its longest boost lasts, in seconds; 0 without one.
func boost_time() -> float:
	var longest := 0.0
	for effect: PowerEffect in effects:
		if effect is BoostEffect:
			longest = maxf(longest, (effect as BoostEffect).duration)
	return longest

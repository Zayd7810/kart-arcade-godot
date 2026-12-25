class_name TrackSegment
extends Resource
## One piece of a track's centre line: a straight, or an arc when `angle` is
## not zero. Pieces follow one another like a pen that never lifts. Seen
## from above they are straights and arcs; each may also climb (`rise`) and
## lean (`bank`), blended into the next piece over `transition` metres.
## A loop (`loop_radius`) goes once round a level cylinder instead.

## Name shown on the track plan.
@export var label: String = ""
## Straights only, in metres.
@export_range(0.0, 1000.0, 0.5) var length: float = 0.0
## Arcs only: radius of the centre line, in metres.
@export_range(0.0, 500.0, 0.5) var radius: float = 0.0
## Arcs only, in degrees: positive turns right, negative turns left.
@export_range(-360.0, 360.0, 1.0) var angle: float = 0.0
## Ground of this piece of road; null for plain road.
@export var surface: SurfaceDef
## Patches of other ground laid on part of its road (TrackPatch): booster
## pads, ice, mud.
@export var patches: Array[TrackPatch] = []
## Straights only: height of a jump ramp across the road, centred on the
## straight. 0 for none.
@export_range(0.0, 10.0, 0.1) var ramp_height: float = 0.0
@export_range(2.0, 40.0, 0.5) var ramp_length: float = 10.0

@export_group("Relief")
## Height gained from start to end, in metres (negative goes down). The
## slope is even along the piece, apart from the transitions.
@export_range(-100.0, 100.0, 0.1) var rise: float = 0.0
## Lean of the road across, in degrees: positive lowers its right edge (for
## right turns), negative its left edge. The road pivots on its lower edge,
## which stays at the height the rises give. Beyond 80° (a wall, up to 90°,
## or more to try an overhang) only on road that holds (`stick`).
@export_range(-150.0, 150.0, 1.0) var bank: float = 0.0
## Length over which slope and lean change from the previous piece's to
## this one's, centred on the joint, in metres; shortened to fit when a
## neighbouring piece is shorter.
@export_range(0.0, 200.0, 1.0) var transition: float = 20.0

@export_group("Sides")
## Where open grass lies beside this piece, the wall standing on the other
## side: the inside of the loop by default, which a figure of eight does
## not have; NONE puts a wall on both sides.
@export var grass_side: GrassSide = GrassSide.LOOP_INSIDE
## The road passes over another part of itself here: no embankment down to
## the ground, a wall on both sides standing on a deck.
@export var bridge: bool = false

@export_group("Road that holds")
## Its road and shoulders hold karts against their weight as hard as their
## speed allows (TrackSurface.sticky, Kart._stick_hold): for walls, ceilings
## and loops. Rails stand on the road's edges instead of walls down to the
## ground, a deck behind it, no embankment.
@export var stick: bool = false
## A loop, when above 0: radius of its road, in metres. The piece then goes
## once round a level cylinder, as a helix of even pitch: the way straight
## ahead on that cylinder, so that a kart which does not steer goes round
## and comes out in the middle of the lane beside (TrackPath). The pen
## comes out `loop_shift` to the side, a little further on, same heading,
## same height. Length, radius, angle, rise and bank are not used; its road
## always holds; the pieces either side must be level at the joints (test).
@export_range(0.0, 50.0, 0.5) var loop_radius: float = 0.0
## Of a loop: how far to the side it comes out, + to the right, in metres.
## Wider than its road out to the rails, both ways, so that the lane coming
## out clears the lane going in.
@export_range(-100.0, 100.0, 0.5) var loop_shift: float = 0.0

@export_group("Two ways")
## Index of an earlier segment of the same list that this piece drives back
## over, from its end to its start, on the same road (a head-on stretch):
## -1 for none. Its shape, relief, sides and ground are then that segment's,
## reversed, and nothing is built for it. The pen must arrive at the end of
## that segment, heading back the way it came (test).
@export var retrace: int = -1


enum GrassSide { LOOP_INSIDE, LEFT, RIGHT, NONE }


func is_arc() -> bool:
	return angle != 0.0 and not is_loop()


func is_loop() -> bool:
	return loop_radius > 0.0


## True when its road holds karts: `stick`, and every loop.
func holds() -> bool:
	return stick or is_loop()


func is_retrace() -> bool:
	return retrace >= 0


## Length of the centre line along this piece (round a loop: along its
## road, TrackPath.loop_length()).
func path_length() -> float:
	if is_loop():
		return TrackPath.loop_length(loop_radius, loop_shift)
	return absf(deg_to_rad(angle)) * radius if is_arc() else length


## Slope along the piece: rise per metre driven (measured from above).
func grade() -> float:
	if is_loop():
		return 0.0
	var along := path_length()
	return rise / along if along > 0.0 else 0.0

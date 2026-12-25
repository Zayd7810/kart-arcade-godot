class_name TrackPatch
extends Resource
## A patch of other ground laid on part of a piece's road (TrackSegment.patches):
## a booster pad, ice, mud... It runs `length` metres along the centre line
## from `start` metres into its piece, between two signed offsets from the
## centre line (+ right, as the piece is driven). Track cuts it out of the
## road, as a body of its own: karts read it like any other ground.
## Within its piece and the road, apart from the other patches of the piece,
## never on a piece driven both ways nor on one with a jump ramp (test).

## Null for plain road.
@export var surface: SurfaceDef
## Metres into the piece, along its centre line.
@export_range(0.0, 1000.0, 0.5) var start: float = 0.0
@export_range(0.5, 1000.0, 0.5) var length: float = 4.0
## Signed offsets of its edges from the centre line, `left` < `right`.
@export_range(-20.0, 20.0, 0.1) var left: float = -2.0
@export_range(-20.0, 20.0, 0.1) var right: float = 2.0

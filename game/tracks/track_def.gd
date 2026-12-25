class_name TrackDef
extends Resource
## A circuit as data (docs §4.2): its centre line, widths, start grid and
## shortcut. Track builds the collision and the grey-block visuals from it.
## Distances are measured along the centre line from where it starts.

## Letters of the box colours (item_row_families), in ItemDef.Family order.
const FAMILY_LETTERS: String = "ADT"

@export var display_name: String = ""
@export_range(1, 20) var laps: int = 3
## Gates that make a lap count are spread this far apart along the centre
## line (TrackCheckpoints), none along the road the shortcut skips.
@export_range(10.0, 200.0, 1.0) var checkpoint_spacing: float = 40.0
## Driven in order; the last one must bring the line back to its start.
@export var segments: Array[TrackSegment] = []

@export_group("Widths")
@export_range(4.0, 40.0, 0.5) var road_width: float = 14.0
## Grass between the road and the wall on the outside of the loop.
@export_range(0.0, 30.0, 0.5) var shoulder_width: float = 5.0
@export_range(0.2, 5.0, 0.1) var wall_height: float = 1.2
@export_range(0.2, 5.0, 0.1) var wall_thickness: float = 1.0

@export_group("Start")
## Where the start and finish line crosses the road.
@export var start_distance: float = 0.0
@export_range(1, 6) var grid_columns: int = 3
@export_range(1.5, 10.0, 0.1) var grid_column_spacing: float = 4.5
@export_range(2.0, 20.0, 0.5) var grid_row_spacing: float = 6.0
## Each column starts this much further back than the one on its left.
@export_range(0.0, 10.0, 0.5) var grid_stagger: float = 1.5
## Gap between the start line and the front of the grid.
@export_range(0.0, 20.0, 0.5) var grid_front_gap: float = 4.0

@export_group("Shortcut")
## Where the shortcut leaves the road and where it joins it again. Equal
## values mean no shortcut. It runs straight between those two points.
@export var shortcut_from: float = 0.0
@export var shortcut_to: float = 0.0
@export_range(2.0, 20.0, 0.5) var shortcut_width: float = 6.0
## Null for plain road.
@export var shortcut_surface: SurfaceDef

@export var portal: TrackPortal

@export_group("Forks")
## Second ways along parts of the track, each a road of its own
## (TrackBranch); they must not overlap one another or the shortcut.
@export var branches: Array[TrackBranch] = []

@export_group("Items")
## Distances along the centre line of the rows of item boxes, across the
## road. None on a ramp: boxes float at a fixed height above the road.
@export var item_rows := PackedFloat64Array()
@export_range(1, 8) var item_row_boxes: int = 4
## Between the centres of two boxes of a row.
@export_range(1.0, 6.0, 0.1) var item_box_spacing: float = 3.2
## Colours of the boxes, for races where the box decides the family of the
## item (RaceItems): a word per row, a letter per box from the left as the
## karts come, A attack, D defence, T turbo (ItemDef.Family order). Each
## colour always stands at the same place, placed on purpose. A box with
## no letter is a mystery box.
@export var item_row_families := PackedStringArray()

@export_group("Obstacles")
## Moving obstacles over the road (TrackObstacle: pendulums), on the loop,
## each moving with the race tick alone.
@export var obstacles: Array[TrackObstacle] = []

@export_group("Look")
## World whose scenery dresses the circuit (&"pirates"…); empty for the plain
## trial scenery. Display only: the race never reads it.
@export var world: StringName = &""
## Ground colours [light, dark] of the road, the grass and the slow grounds
## without a colour of their own (sand); empty keeps the prototype colours.
@export var road_colors := PackedColorArray()
@export var grass_colors := PackedColorArray()
@export var offroad_colors := PackedColorArray()
## Colour of the walls and rails; fully transparent keeps the prototype one.
@export var wall_color := Color(0.0, 0.0, 0.0, 0.0)
## Colour of the jump ramps; fully transparent keeps the prototype one.
@export var ramp_color := Color(0.0, 0.0, 0.0, 0.0)


var _portal_layout: TrackDef


## Build a separate layout only on tracks that author one for the key.
func for_portal() -> TrackDef:
	if portal == null or portal.trial_segments.is_empty():
		return self
	if _portal_layout == null:
		_portal_layout = duplicate() as TrackDef
		_portal_layout.segments = portal.trial_segments
		_portal_layout.shortcut_to = portal.trial_shortcut_to
		_portal_layout.item_rows = portal.trial_item_rows
	return _portal_layout


## Family of box `box` of row `row` (ItemDef.Family), -1 for a mystery box.
func box_family(row: int, box: int) -> int:
	if row >= item_row_families.size() or box >= item_row_families[row].length():
		return -1
	return FAMILY_LETTERS.find(item_row_families[row][box].to_upper())


func has_shortcut() -> bool:
	return shortcut_from != shortcut_to


## True for centre-line distances strictly inside the stretch of road the
## shortcut skips, on a loop `length` metres long.
func skipped_by_shortcut(distance: float, length: float) -> bool:
	if not has_shortcut():
		return false
	var into := fposmod(distance - shortcut_from, length)
	return into > 0.0 and into < fposmod(shortcut_to - shortcut_from, length)


## True for centre-line distances strictly inside the stretch of road a
## branch doubles: no gate stands there, so that both ways count.
func doubled_by_branch(distance: float, length: float) -> bool:
	for branch: TrackBranch in branches:
		var into := fposmod(distance - branch.from, length)
		if into > 0.0 and into < branch.to - branch.from:
			return true
	return false

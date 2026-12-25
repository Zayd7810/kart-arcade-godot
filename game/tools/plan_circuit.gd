extends SceneTree
## Draws a top-down plan of a track as SVG, for people to look at: road, sand,
## patches of other ground (booster pads, ice, mud),
## shortcut, the second ways of forks, walls on the sides each piece says,
## bridges drawn over the road below, loops (their band seen from above, the
## half over the axis drawn over the half under it, rails along both edges),
## jump ramps, item boxes (in the colour of their family, as
## in races with boxes of colour), start line and grid, with labels. Built from
## the same data and code as the game, so the plan cannot drift from it.
##   godot --headless --path game --script res://tools/plan_circuit.gd -- <track.tres> <out.svg>
## Add --cle to plot the gated layout and its key and portal.
## Up on the plan is the direction of the start (-Z).

const GRASS := "#6f9a62"
const ROAD := "#55575c"
const SAND := "#d2b77c"
const WALL := "#e4e4e8"
const WALL_EDGE := "#6d6d73"
const RAMP := "#f28c28"
const GRID := "#2f6fb5"
const GATE := "#c0392b"
const BOT_LINE := "#f5d33c"
const BOX := "#ffcc40"
const DECK_SHADOW := "#2a2c30"
const OBSTACLE := "#bf2a1f"
const RAIL := "#e4e4e8"
const INK := "#1d1f24"
const MARGIN: float = 25.0
const LEGEND_HEIGHT: float = 50.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <track.tres> <out.svg>")
		quit(1)
		return
	var definition := load(args[0]) as TrackDef
	var track := Track.new()
	track.definition = definition
	track.build()
	var use_portal := args.has("--cle") and definition.portal != null
	if use_portal:
		track.apply_portal_layout(true)
	var svg := _plan(track, use_portal)
	track.free()
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	if file == null:
		push_error("cannot write " + args[1])
		quit(1)
		return
	file.store_string(svg)
	file.close()
	print("Plan écrit : ", args[1])
	quit()


func _plan(track: Track, use_portal: bool = false) -> String:
	var definition := track.definition
	var path := track.path
	var all := path.sample_between(0.0, path.total_length)
	var walls := track.wall_offsets()
	var wall_middle := absf(walls.x + walls.y) * 0.5

	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var routes: Array[TrackPath] = [path]
	routes.append_array(path.branches)
	for route: TrackPath in routes:
		for distance: float in route.sample_between(0.0, route.total_length):
			var frame := route.frame_at(distance)
			for side: float in [walls.y, -walls.y]:
				var point := _flat(frame.origin + frame.basis.x * side)
				low = Vector2(minf(low.x, point.x), minf(low.y, point.y))
				high = Vector2(maxf(high.x, point.x), maxf(high.y, point.y))
	low -= Vector2.ONE * MARGIN
	high += Vector2(MARGIN, MARGIN + LEGEND_HEIGHT)
	var size := high - low

	var out := PackedStringArray()
	out.append('<?xml version="1.0" encoding="UTF-8"?>')
	out.append('<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s %s %s %s" width="%d" height="%d" font-family="Segoe UI, Arial, sans-serif">'
			% [_n(low.x), _n(low.y), _n(size.x), _n(size.y), roundi(size.x * 4.0), roundi(size.y * 4.0)])
	out.append('<rect x="%s" y="%s" width="%s" height="%s" fill="%s"/>' % [_n(low.x), _n(low.y), _n(size.x), _n(size.y), GRASS])

	# Road and the branches of its forks, then the sand stretches and the
	# shortcut on top of it. Loops are drawn on their own, further down.
	var runs := _runs_without_loops(path)
	if runs.size() == 1 and runs[0].size() == all.size():
		out.append(_stroke(_line_through(path, all, 0.0, true), ROAD, definition.road_width, "round"))
	else:
		for run: PackedFloat64Array in runs:
			out.append(_stroke(_line_through(path, run, 0.0, false), ROAD, definition.road_width, "butt"))
	for branch: TrackPath in path.branches:
		out.append(_stroke(_line_through(branch, branch.sample_between(0.0, branch.total_length), 0.0, false),
				ROAD, definition.road_width, "butt"))
	for i: int in definition.segments.size():
		var segment := definition.segments[i]
		if segment.surface != null and segment.surface.speed_factor < 1.0:
			var span := path.segment_range(i)
			out.append(_stroke(_line_through(path, path.sample_between(span.x, span.y), 0.0, false),
					SAND, definition.road_width, "butt"))
	var shortcut_from := _flat(path.frame_at(definition.shortcut_from).origin)
	var shortcut_to := _flat(path.frame_at(definition.shortcut_to).origin)
	if definition.has_shortcut():
		out.append(_stroke("M %s L %s" % [_p(shortcut_from), _p(shortcut_to)], SAND,
				definition.shortcut_width, "butt"))
		out.append('<path d="M %s L %s" stroke="%s" stroke-width="0.5" stroke-dasharray="2 2" fill="none"/>'
				% [_p(shortcut_from), _p(shortcut_to), INK])

	if use_portal:
		var portal := definition.portal
		var frame := path.frame_at(portal.key_distance)
		var key := _flat(frame.origin + frame.basis.x * portal.key_offset)
		var direction := (shortcut_to - shortcut_from).normalized()
		var gate := shortcut_from + direction * portal.gate_distance
		var across_gate := direction.orthogonal() * portal.gate_width * 0.5
		out.append(_stroke("M %s L %s" % [_p(gate - across_gate), _p(gate + across_gate)],
				GATE, 1.3, "butt"))
		out.append('<circle cx="%s" cy="%s" r="2" fill="%s" stroke="%s" stroke-width="0.5"/>'
				% [_n(key.x), _n(key.y), BOX, INK])
		out.append(_label(key + Vector2(0, 7), "Clé"))
		out.append(_label(gate - Vector2(0, 7), "Portail"))

	# Patches of other ground on the road: booster pads, ice, mud.
	var patch_kinds: Array[SurfaceDef] = []
	for route: TrackPath in routes:
		var k := path.branches.find(route)
		var segments := definition.segments if k < 0 else definition.branches[k].segments
		for i: int in segments.size():
			for patch: TrackPatch in segments[i].patches:
				var corners := PackedStringArray()
				for corner: Vector3 in track.patch_outline(route, i, patch):
					corners.append(_p(_flat(corner)))
				out.append('<polygon points="%s" fill="%s" stroke="%s" stroke-width="0.3"/>'
						% [" ".join(corners), _patch_color(patch.surface), INK])
				if not patch_kinds.has(patch.surface):
					patch_kinds.append(patch.surface)

	# Walls, on the sides each piece says, centre line, direction arrows.
	for i: int in definition.segments.size():
		if not path.is_bridge(i) and not path.is_retrace(i) and not path.is_loop(i):
			out.append(_walls_along(track, path, i, wall_middle))
	for branch: TrackPath in path.branches:
		for i: int in branch.segment_count():
			out.append(_walls_along(track, branch, i, wall_middle))
		out.append('<path d="%s" stroke="white" stroke-opacity="0.45" stroke-width="0.4" stroke-dasharray="3 3" fill="none"/>'
				% _line_through(branch, branch.sample_between(0.0, branch.total_length), 0.0, false))
	if runs.size() == 1 and runs[0].size() == all.size():
		out.append('<path d="%s" stroke="white" stroke-opacity="0.45" stroke-width="0.4" stroke-dasharray="3 3" fill="none"/>'
				% _line_through(path, all, 0.0, true))
	else:
		for run: PackedFloat64Array in runs:
			out.append('<path d="%s" stroke="white" stroke-opacity="0.45" stroke-width="0.4" stroke-dasharray="3 3" fill="none"/>'
					% _line_through(path, run, 0.0, false))
	var along := 30.0
	while along < path.total_length:
		if path.is_loop(path.segment_at(along)):
			along += 80.0
			continue
		var frame := path.frame_at(along)
		var forward := -frame.basis.z
		var tip := _flat(frame.origin + forward * 3.0)
		var left := _flat(frame.origin - forward * 1.5 - frame.basis.x * 2.0)
		var right := _flat(frame.origin - forward * 1.5 + frame.basis.x * 2.0)
		out.append('<polygon points="%s %s %s" fill="white" fill-opacity="0.8"/>' % [_p(tip), _p(left), _p(right)])
		along += 80.0

	# Bridges over the road below: a shadow for the deck, the road, its
	# verges, walls and centre line again on top.
	for i: int in definition.segments.size():
		if path.is_bridge(i):
			var span := path.segment_range(i)
			var deck := path.sample_between(span.x, span.y)
			out.append(_stroke(_line_through(path, deck, 0.0, false), DECK_SHADOW, absf(walls.y) * 2.0 + 2.0, "butt"))
			out.append(_stroke(_line_through(path, deck, 0.0, false), GRASS, absf(walls.y) * 2.0, "butt"))
			out.append(_stroke(_line_through(path, deck, 0.0, false), ROAD, definition.road_width, "butt"))
			out.append(_walls_along(track, path, i, wall_middle))
			out.append('<path d="%s" stroke="white" stroke-opacity="0.45" stroke-width="0.4" stroke-dasharray="3 3" fill="none"/>'
					% _line_through(path, deck, 0.0, false))

	# Loops: the half under the axis, then the half over it, on top, edged
	# with the deck's shadow; rails along both edges.
	for i: int in definition.segments.size():
		if path.is_loop(i):
			out.append(_loop_drawing(track, i))

	# Jump ramps.
	for i: int in definition.segments.size():
		var segment := definition.segments[i]
		if segment.ramp_height <= 0.0 or segment.is_arc():
			continue
		var span := path.segment_range(i)
		var middle := (span.x + span.y) * 0.5
		var front := path.frame_at(middle - segment.ramp_length * 0.5)
		var back := path.frame_at(middle + segment.ramp_length * 0.5)
		var half := definition.road_width * 0.5
		out.append('<polygon points="%s %s %s %s" fill="%s"/>' % [
				_p(_flat(front.origin - front.basis.x * half)), _p(_flat(front.origin + front.basis.x * half)),
				_p(_flat(back.origin + back.basis.x * half)), _p(_flat(back.origin - back.basis.x * half)), RAMP])

	# The bots' racing lines, then the gates that make a lap count.
	var lines := RacingLine.lines_of(track)
	for line: RacingLine in lines:
		var parts := PackedStringArray()
		for i: int in line.points.size():
			parts.append(("M " if i == 0 else "L ") + _p(_flat(line.points[i])))
		parts.append("Z")
		out.append('<path d="%s" stroke="%s" stroke-width="0.5" stroke-opacity="0.9" fill="none"%s/>'
				% [" ".join(parts), BOT_LINE, ' stroke-dasharray="2 1.5"' if line.through_shortcut else ""])
	var gates := TrackCheckpoints.new(track, RaceManager.OFF_COURSE_DISTANCE, use_portal)
	for i: int in range(1, gates.count()):
		var from := _flat(gates.origins[i] + gates.rights[i] * gates.lows[i])
		var to := _flat(gates.origins[i] + gates.rights[i] * gates.highs[i])
		out.append('<path d="M %s L %s" stroke="%s" stroke-width="0.6" stroke-dasharray="1.5 1"/>'
				% [_p(from), _p(to), GATE])

	# Item boxes, as the race places them, in the colour of their family.
	var families := track.item_box_families()
	var boxes := track.item_box_positions(RaceItems.BOX_HEIGHT)
	for box: int in boxes.size():
		var at := _flat(boxes[box])
		var color := "#" + ItemDef.FAMILY_COLORS[families[box]].to_html(false) if families[box] >= 0 else BOX
		out.append('<rect x="%s" y="%s" width="2" height="2" fill="%s" stroke="%s" stroke-width="0.3"/>'
				% [_n(at.x - 1.0), _n(at.y - 1.0), color, INK])

	# Moving obstacles: a pendulum's gantry across the road, the sweep of
	# its ball, the ball where it hangs lowest.
	for o: int in definition.obstacles.size():
		var obstacle := definition.obstacles[o]
		var pivot := track.obstacle_pivots[o]
		var reach := definition.road_width * 0.5 + definition.shoulder_width + definition.wall_thickness + 1.5
		out.append('<path d="M %s L %s" stroke="%s" stroke-width="0.8"/>'
				% [_p(_flat(pivot.origin - pivot.basis.x * reach)), _p(_flat(pivot.origin + pivot.basis.x * reach)), INK])
		var sweep := obstacle.chain_length * sin(deg_to_rad(obstacle.swing)) + obstacle.ball_radius
		out.append('<path d="M %s L %s" stroke="%s" stroke-width="%s" stroke-opacity="0.35" stroke-linecap="round"/>'
				% [_p(_flat(pivot.origin - pivot.basis.x * sweep)), _p(_flat(pivot.origin + pivot.basis.x * sweep)),
				OBSTACLE, _n(obstacle.ball_radius * 2.0)])
		var lowest := _flat(pivot.origin)
		out.append('<circle cx="%s" cy="%s" r="%s" fill="%s" stroke="%s" stroke-width="0.3"/>'
				% [_n(lowest.x), _n(lowest.y), _n(obstacle.ball_radius), OBSTACLE, INK])
		var side := _label_side(path, path.segment_at(obstacle.distance))
		out.append(_label(_flat(pivot.origin + pivot.basis.x * side * (definition.road_width * 0.5 + 9.0)), obstacle.label))

	# Start line and grid.
	var start := path.frame_at(definition.start_distance)
	var half_road := definition.road_width * 0.5
	out.append('<path d="M %s L %s" stroke="white" stroke-width="1.2"/>'
			% [_p(_flat(start.origin - start.basis.x * half_road)), _p(_flat(start.origin + start.basis.x * half_road))])
	for slot: int in 12:
		var place := track.grid_transform(slot)
		var forward := -place.basis.z
		var angle := rad_to_deg(atan2(forward.x, -forward.z))
		var at := _flat(place.origin)
		out.append('<g transform="translate(%s) rotate(%s)"><rect x="-0.6" y="-0.9" width="1.2" height="1.8" fill="%s"/></g>'
				% [_p(at), _n(angle), GRID])
		out.append('<text x="%s" y="%s" font-size="1.6" fill="white" text-anchor="middle">%d</text>'
				% [_n(at.x + place.basis.x.x * 1.8), _n(at.y + place.basis.x.z * 1.8 + 0.5), slot + 1])

	# Labels: turns named toward the centre of their curve, the rest on
	# their open grass.
	for i: int in definition.segments.size():
		var segment := definition.segments[i]
		var worth_naming := segment.is_arc() or segment.ramp_height > 0.0 or segment.surface != null \
				or path.is_bridge(i) or segment.is_retrace() or segment.is_loop() or segment.stick
		if not worth_naming or segment.label.is_empty():
			continue
		var span := path.segment_range(i)
		# A bridge is named at its start, clear of the road below; a loop at
		# its foot, on the side away from where it comes out.
		var frame := path.frame_at(span.x if path.is_bridge(i) or path.is_loop(i) else (span.x + span.y) * 0.5)
		var side := signf(segment.angle) if segment.is_arc() else _label_side(path, i)
		if segment.is_loop():
			side = -signf(segment.loop_shift)
		out.append(_label(_flat(frame.origin + frame.basis.x * side * (half_road + 9.0)), segment.label))
	var start_side := _label_side(path, path.segment_at(definition.start_distance))
	out.append(_label(_flat(start.origin + start.basis.x * start_side * (half_road + 9.0)), "Départ"))
	if definition.has_shortcut():
		var across := (shortcut_to - shortcut_from).orthogonal().normalized()
		var toward_inside := across if across.dot(Vector2(0.0, -1.0)) > 0.0 else -across
		out.append(_label((shortcut_from + shortcut_to) * 0.5 + toward_inside * 9.0, "Raccourci (sable)"))
	for k: int in path.branches.size():
		var branch := path.branches[k]
		var middle := branch.frame_at(branch.total_length * 0.5)
		var side := _label_side(branch, branch.segment_at(branch.total_length * 0.5))
		out.append(_label(_flat(middle.origin + middle.basis.x * -side * (half_road + 9.0)),
				definition.branches[k].label))

	# Title, scale and legend under the circuit.
	var base := Vector2(low.x + MARGIN, high.y - LEGEND_HEIGHT + 14.0)
	out.append('<text x="%s" y="%s" font-size="7" font-weight="600" fill="%s">%s : %d m, %d tours</text>'
			% [_n(base.x), _n(base.y), INK, _escape(definition.display_name), roundi(path.total_length), definition.laps])
	var bar := base + Vector2(0.0, 10.0)
	out.append('<path d="M %s L %s" stroke="%s" stroke-width="1"/>' % [_p(bar), _p(bar + Vector2(50.0, 0.0)), INK])
	out.append('<text x="%s" y="%s" font-size="4" fill="%s">50 m</text>' % [_n(bar.x + 52.0), _n(bar.y + 1.4), INK])
	var legend: Array[Array] = [[ROAD, "route"], [SAND, "sable (plus lent)"], [GRASS, "herbe (lente)"],
			[WALL, "mur"], [DECK_SHADOW, "bord d'un pont (passe au-dessus)"], [RAMP, "rampe de saut"], [GRID, "grille de départ (12 karts)"],
			[GATE, "point de passage"], [BOT_LINE, "ligne des bots (tirets : par le raccourci)"],
			["#" + ItemDef.FAMILY_COLORS[0].to_html(false), "boîte attaque"],
			["#" + ItemDef.FAMILY_COLORS[1].to_html(false), "boîte défense"],
			["#" + ItemDef.FAMILY_COLORS[2].to_html(false), "boîte turbo (en boîtes mystère : toutes dorées)"]]
	for kind: SurfaceDef in patch_kinds:
		legend.append([_patch_color(kind), kind.display_name.to_lower() if kind != null else "route"])
	if not definition.obstacles.is_empty():
		legend.append([OBSTACLE, "pendule (boule au plus bas, et tout son balancement)"])
	for i: int in definition.segments.size():
		if path.is_loop(i):
			legend.append([DECK_SHADOW, "looping (le haut dessiné par-dessus le bas)"])
			break
	var x := base.x
	var y := bar.y + 9.0
	for entry: Array in legend:
		var entry_width := 9.0 + String(entry[1]).length() * 2.1
		if x + entry_width > high.x - MARGIN and x > base.x:
			# On to a second row.
			x = base.x
			y += 6.0
		out.append('<rect x="%s" y="%s" width="5" height="4" fill="%s" stroke="%s" stroke-width="0.3"/>'
				% [_n(x), _n(y - 3.2), entry[0], INK])
		out.append('<text x="%s" y="%s" font-size="4" fill="%s">%s</text>' % [_n(x + 6.5), _n(y), INK, entry[1]])
		x += entry_width
	out.append("</svg>")
	return "\n".join(out)


## The walls of segment `index` of `path` (the loop or a branch), `offset`
## metres from its centre line, on the sides that have one.
func _walls_along(track: Track, path: TrackPath, index: int, offset: float) -> String:
	var span := path.segment_range(index)
	var samples := path.sample_between(span.x, span.y)
	var inside := path.segment_inside_side(index)
	var sides: Array[float] = [-1.0, 1.0]
	if inside != 0.0:
		sides = [-inside]
	var parts := PackedStringArray()
	for side: float in sides:
		var points := PackedStringArray()
		for i: int in samples.size():
			var frame := path.frame_at(samples[i])
			var across := track.barrier_across(path, index, samples[i], frame)
			points.append(("M " if i == 0 else "L ") + _p(_flat(frame.origin + across * (offset * side))))
		var d := " ".join(points)
		parts.append(_stroke(d, WALL_EDGE, track.definition.wall_thickness + 0.6, "round"))
		parts.append(_stroke(d, WALL, track.definition.wall_thickness, "round"))
	return "
".join(parts)


## Samples of the loop of `path` in runs that leave out its loops: one run of
## every sample when there is none.
func _runs_without_loops(path: TrackPath) -> Array[PackedFloat64Array]:
	var all := path.sample_between(0.0, path.total_length)
	var runs: Array[PackedFloat64Array] = []
	var run := PackedFloat64Array([all[0]])
	for k: int in range(1, all.size()):
		if path.is_loop(path.segment_at((all[k - 1] + all[k]) * 0.5)):
			if run.size() > 1:
				runs.append(run)
			run = PackedFloat64Array([all[k]])
		else:
			run.append(all[k])
	if run.size() > 1:
		if not runs.is_empty() and runs[0][0] == all[0]:
			# The run through the start joins the first one.
			run.append_array(runs[0].slice(1))
			runs[0] = run
		else:
			runs.append(run)
	return runs


## Loop `index` seen from above: its band in quads, edges along its axis,
## the half under the axis first, then the half over it, edged with the
## deck's shadow; then its rails along both edges.
func _loop_drawing(track: Track, index: int) -> String:
	var path := track.path
	var span := path.segment_range(index)
	var samples := path.sample_between(span.x, span.y)
	var across := path.loop_across(index)
	var half := track.definition.road_width * 0.5
	var rail := (absf(track.wall_offsets().x) + absf(track.wall_offsets().y)) * 0.5
	var under := PackedStringArray()
	var over := PackedStringArray()
	for k: int in range(1, samples.size()):
		var a := path.frame_at(samples[k - 1])
		var b := path.frame_at(samples[k])
		var corners := PackedStringArray()
		for corner: Vector3 in [a.origin - across * half, a.origin + across * half,
				b.origin + across * half, b.origin - across * half]:
			corners.append(_p(_flat(corner)))
		var quad := '<polygon points="%s" fill="%s" stroke="%s" stroke-width="0.15"/>' \
				% [" ".join(corners), ROAD, ROAD]
		# Over the axis where the road faces down.
		if a.basis.y.y + b.basis.y.y < 0.0:
			over.append(quad)
		else:
			under.append(quad)
	var parts := PackedStringArray(under)
	var top := PackedFloat64Array()
	for distance: float in samples:
		if path.frame_at(distance).basis.y.y < 0.0:
			top.append(distance)
	if top.size() > 1:
		for side: float in [-1.0, 1.0]:
			parts.append(_stroke(_line_across(path, top, across * side * (rail + 1.0)), DECK_SHADOW, 2.0, "butt"))
	parts.append_array(over)
	for side: float in [-1.0, 1.0]:
		var line := _line_across(path, samples, across * side * rail)
		parts.append(_stroke(line, WALL_EDGE, track.definition.wall_thickness + 0.6, "round"))
		parts.append(_stroke(line, RAIL, track.definition.wall_thickness, "round"))
	parts.append('<path d="%s" stroke="white" stroke-opacity="0.45" stroke-width="0.4" stroke-dasharray="3 3" fill="none"/>'
			% _line_across(path, samples, Vector3.ZERO))
	return "\n".join(parts)


## Path through the centre line at `samples`, shifted by `shift`.
func _line_across(path: TrackPath, samples: PackedFloat64Array, shift: Vector3) -> String:
	var parts := PackedStringArray()
	for i: int in samples.size():
		parts.append(("M " if i == 0 else "L ") + _p(_flat(path.frame_at(samples[i]).origin + shift)))
	return " ".join(parts)


## Colour of a patch of `surface` on the plan: its own colour on screen.
func _patch_color(surface: SurfaceDef) -> String:
	if surface == null or surface.color.a <= 0.0:
		return SAND if surface != null and surface.speed_factor < 1.0 else ROAD
	return "#" + surface.color.to_html(false)


## Side where the label of segment `index` goes: its open grass, else the
## inside of the loop.
func _label_side(path: TrackPath, index: int) -> float:
	var side := path.segment_inside_side(index)
	return side if side != 0.0 else path.inside_side()


## Path through the centre line shifted sideways by `offset` (+ right).
func _line_through(path: TrackPath, samples: PackedFloat64Array, offset: float, closed: bool) -> String:
	var parts := PackedStringArray()
	for i: int in samples.size():
		var frame := path.frame_at(samples[i])
		parts.append(("M " if i == 0 else "L ") + _p(_flat(frame.origin + frame.basis.x * offset)))
	if closed:
		parts.append("Z")
	return " ".join(parts)


func _stroke(d: String, color: String, width: float, cap: String) -> String:
	return '<path d="%s" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="%s" fill="none"/>' \
			% [d, color, _n(width), cap]


func _label(at: Vector2, text: String) -> String:
	return '<text x="%s" y="%s" font-size="4.5" fill="%s" text-anchor="middle" stroke="white" stroke-width="1.2" paint-order="stroke">%s</text>' \
			% [_n(at.x), _n(at.y), INK, _escape(text)]


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _p(point: Vector2) -> String:
	return "%s,%s" % [_n(point.x), _n(point.y)]


func _n(value: float) -> String:
	return "%.2f" % value


func _escape(text: String) -> String:
	return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

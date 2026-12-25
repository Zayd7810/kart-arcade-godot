class_name HazardsView
extends Node3D
## Grey-block look of the hazards on the track (docs §5.3, the Danger brick,
## HazardEffect): balls when they run along the road and cones when they lie
## on it, in the colour of their power. A hazard with a blast is a dark ball
## that throbs faster and faster, over a disc as wide as its blast (on the
## spot where it will land, while it flies), and its explosion a quick
## swelling ball. Cosmetic only: it reads RacePowers each tick and never
## changes it. Updated on physics ticks, so the engine's interpolation
## smooths it.

const BOMB_COLOR := Color(0.12, 0.1, 0.12)
## Throbs of a bomb on the ground, per second: slow at first, fast at the end.
const THROB_RATE := Vector2(2.0, 9.0)
const BLAST_COLOR := Color(1.0, 0.55, 0.2, 0.55)
## How long an explosion shows.
const BLAST_TIME: float = 0.35

var race_manager: RaceManager

## Hazard -> its mesh, and the disc of its blast. Keyed by the hazard
## itself: ids start again with each race.
var _hazards: Dictionary[RacePowers.Hazard, MeshInstance3D] = {}
var _discs: Dictionary[RacePowers.Hazard, MeshInstance3D] = {}
var _meteor_fills: Dictionary[RacePowers.Hazard, MeshInstance3D] = {}
var _seeker_marks: Dictionary[int, MeshInstance3D] = {}
## By brick: the hazards of one brick look alike.
var _materials: Dictionary[HazardEffect, StandardMaterial3D] = {}
var _disc_materials: Dictionary[HazardEffect, StandardMaterial3D] = {}
var _bomb_material := StandardMaterial3D.new()
var _blast_material := StandardMaterial3D.new()
var _meteor_fill_material := StandardMaterial3D.new()
## Explosions showing, and the ticks each has left.
var _blasts: Array[MeshInstance3D] = []
var _blast_ticks := PackedInt32Array()


func _ready() -> void:
	_bomb_material.albedo_color = BOMB_COLOR
	_bomb_material.emission_enabled = true
	_blast_material = RaceItemsView.see_through(BLAST_COLOR)
	_blast_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_meteor_fill_material = RaceItemsView.see_through(Color(1.0, 0.35, 0.1, 0.28))
	_meteor_fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_meteor_fill_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	race_manager.powers.hazard_exploded.connect(_on_hazard_exploded)
	race_manager.powers.potato_exploded.connect(_show_blast.bind(1.45))


func _physics_process(_delta: float) -> void:
	_show_hazards(race_manager.powers)
	_show_blasts()


func _show_hazards(powers: RacePowers) -> void:
	var alive: Dictionary[RacePowers.Hazard, bool] = {}
	var marked: Dictionary[int, bool] = {}
	for hazard: RacePowers.Hazard in powers.hazards:
		alive[hazard] = true
		var mesh: MeshInstance3D = _hazards.get(hazard)
		var spot := hazard.position
		if hazard.effect is SlipHazardEffect:
			spot.y -= hazard.effect.radius
			spot += hazard.ground_normal * 0.045
		var spawned := mesh == null
		if mesh == null:
			mesh = _hazard_mesh(hazard)
			add_child(mesh)
			if hazard.effect is SlipHazardEffect:
				mesh.basis = Basis(Quaternion(Vector3.UP, hazard.ground_normal))
			_hazards[hazard] = mesh
			if hazard.effect.explodes():
				var disc := _blast_disc(hazard)
				add_child(disc)
				_discs[hazard] = disc
		mesh.position = spot
		if hazard.effect is BoomerangEffect:
			var road := powers.race.track.path.frame_at(hazard.along, hazard.route)
			var turns := (powers.world_tick() - hazard.born_tick) * Simulation.DT * 3.5
			mesh.basis = road.basis.rotated(road.basis.y, fposmod(turns, 1.0) * TAU)
		elif hazard.effect is SeekerEffect:
			var copy := hazard.target_decoy
			var target := -copy.id if copy != null else hazard.target_index
			if not marked.has(target) and (target >= 0 or (copy != null and powers.decoys.has(copy))):
				var centre := copy.frame.origin if copy != null else powers.race.karts[target].state.transform.origin
				marked[target] = true
				_show_seeker_mark(hazard, target, centre)
		if spawned:
			mesh.reset_physics_interpolation()
		if _discs.has(hazard):
			if hazard.effect is MeteorEffect:
				_show_meteor(hazard, mesh, _discs[hazard])
			else:
				_show_bomb(powers, hazard, mesh, _discs[hazard])
	for hazard: RacePowers.Hazard in _hazards.keys():
		if not alive.has(hazard):
			_hazards[hazard].queue_free()
			_hazards.erase(hazard)
			if _discs.has(hazard):
				_discs[hazard].queue_free()
				_discs.erase(hazard)
				_meteor_fills.erase(hazard)
	for target: int in _seeker_marks.keys():
		if not marked.has(target):
			_seeker_marks[target].queue_free()
			_seeker_marks.erase(target)


func _show_seeker_mark(hazard: RacePowers.Hazard, target: int, centre: Vector3) -> void:
	var mark: MeshInstance3D = _seeker_marks.get(target)
	var spot := centre + Vector3.UP * 1.65
	if mark == null:
		mark = MeshInstance3D.new()
		var arrow := CylinderMesh.new()
		arrow.top_radius = 0.28
		arrow.bottom_radius = 0.0
		arrow.height = 0.4
		arrow.radial_segments = 8
		mark.mesh = arrow
		var material := StandardMaterial3D.new()
		material.albedo_color = hazard.power.color
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mark.material_override = material
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mark)
		mark.position = spot
		mark.reset_physics_interpolation()
		_seeker_marks[target] = mark
	else:
		mark.position = spot


## The disc of its blast where the bomb lies or will land, the bomb
## throbbing once on the ground, faster as its end nears.
func _show_bomb(powers: RacePowers, hazard: RacePowers.Hazard, mesh: MeshInstance3D,
		disc: MeshInstance3D) -> void:
	var spot := hazard.landing if powers.is_flying(hazard) else hazard.position
	disc.position = spot + Vector3.DOWN * (hazard.effect.radius - 0.04)
	disc.reset_physics_interpolation()
	if powers.is_flying(hazard):
		mesh.scale = Vector3.ONE
		return
	var tick := powers.world_tick()
	var span := maxi(hazard.end_tick - hazard.land_tick, 1)
	var through := clampf(float(tick - hazard.land_tick) / span, 0.0, 1.0)
	var phase := float(tick - hazard.land_tick) * Simulation.DT \
			* lerpf(THROB_RATE.x, THROB_RATE.y, through) * TAU
	mesh.scale = Vector3.ONE * (1.0 + 0.18 * maxf(sin(phase), 0.0))


func _show_meteor(hazard: RacePowers.Hazard, mesh: MeshInstance3D, disc: MeshInstance3D) -> void:
	var tick := race_manager.tick
	var span := maxi(hazard.land_tick - hazard.born_tick, 1)
	var through := clampf(float(tick - hazard.born_tick) / span, 0.0, 1.0)
	disc.position = hazard.landing - hazard.ground_normal * (hazard.effect.radius - 0.05)
	disc.basis = Basis(Quaternion(Vector3.UP, hazard.ground_normal))
	disc.reset_physics_interpolation()
	var fill: MeshInstance3D = _meteor_fills.get(hazard)
	if fill != null:
		var fill_scale := maxf(through, 0.08)
		fill.scale = Vector3(fill_scale, 1.0, fill_scale)
	mesh.scale = Vector3.ONE * lerpf(0.7, 1.15, through)


func _on_hazard_exploded(hazard: RacePowers.Hazard) -> void:
	_show_blast(hazard.position, hazard.effect.blast_radius)


func _show_blast(where: Vector3, radius: float) -> void:
	var blast := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	blast.mesh = ball
	blast.material_override = _blast_material
	add_child(blast)
	blast.position = where
	blast.scale = Vector3.ONE * 0.3
	blast.reset_physics_interpolation()
	_blasts.append(blast)
	_blast_ticks.append(Simulation.ticks(BLAST_TIME))


## Explosions swell to the size of their blast, then go.
func _show_blasts() -> void:
	var total := Simulation.ticks(BLAST_TIME)
	for k: int in range(_blasts.size() - 1, -1, -1):
		_blast_ticks[k] -= 1
		if _blast_ticks[k] <= 0:
			_blasts[k].queue_free()
			_blasts.remove_at(k)
			_blast_ticks.remove_at(k)
			continue
		_blasts[k].scale = Vector3.ONE * lerpf(1.0, 0.3, float(_blast_ticks[k]) / total)


## A see-through disc as wide as the blast of `hazard`, flat on the ground.
## For a meteor, an outer warning ring with an inner expanding fill disc.
func _blast_disc(hazard: RacePowers.Hazard) -> MeshInstance3D:
	var effect := hazard.effect
	if effect is MeteorEffect:
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh(effect.blast_radius, 0.3)
		if not _disc_materials.has(effect):
			var ring_mat := RaceItemsView.see_through(Color(hazard.power.color, 0.9))
			ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			ring_mat.emission_energy_multiplier = 1.2
			_disc_materials[effect] = ring_mat
		ring.material_override = _disc_materials[effect]
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fill := MeshInstance3D.new()
		var fill_mesh := CylinderMesh.new()
		fill_mesh.top_radius = effect.blast_radius
		fill_mesh.bottom_radius = effect.blast_radius
		fill_mesh.height = 0.03
		fill_mesh.radial_segments = 24
		fill.mesh = fill_mesh
		fill.material_override = _meteor_fill_material
		fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(fill)
		_meteor_fills[hazard] = fill
		return ring
	var disc := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = effect.blast_radius
	cylinder.bottom_radius = effect.blast_radius
	cylinder.height = 0.04
	disc.mesh = cylinder
	if not _disc_materials.has(effect):
		_disc_materials[effect] = RaceItemsView.see_through(Color(hazard.power.color, 0.3))
	disc.material_override = _disc_materials[effect]
	return disc


static func _ring_mesh(outer_radius: float, thickness: float) -> ArrayMesh:
	var inner_radius := maxf(outer_radius - thickness, 0.05)
	var segments := 32
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for k: int in segments + 1:
		var angle := TAU * float(k) / float(segments)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		vertices.append(dir * inner_radius)
		vertices.append(dir * outer_radius)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
	for k: int in segments:
		var a := k * 2
		indices.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A ball for a hazard that runs along the road or has a blast (dark, its
## power's colour glowing through), a cone for one that lies.
func _hazard_mesh(hazard: RacePowers.Hazard) -> MeshInstance3D:
	var effect := hazard.effect
	var color := (effect as DuelShotEffect).shot_color if effect is DuelShotEffect \
			else (effect.contact_power.color if effect.contact_power != null else hazard.power.color)
	var instance := MeshInstance3D.new()
	if effect.explodes():
		var bomb := SphereMesh.new()
		bomb.radius = effect.radius
		bomb.height = effect.radius * 2.0
		instance.mesh = bomb
		if not _materials.has(effect):
			if effect is MeteorEffect:
				var meteor_mat := StandardMaterial3D.new()
				meteor_mat.albedo_color = color
				meteor_mat.emission_enabled = true
				meteor_mat.emission = Color(1.0, 0.45, 0.1)
				meteor_mat.emission_energy_multiplier = 1.4
				_materials[effect] = meteor_mat
			else:
				var material := _bomb_material.duplicate() as StandardMaterial3D
				material.emission = color
				material.emission_energy_multiplier = 0.5
				_materials[effect] = material
		instance.material_override = _materials[effect]
		return instance
	if effect is SlipHazardEffect:
		var patch := CylinderMesh.new()
		patch.top_radius = effect.radius
		patch.bottom_radius = effect.radius
		patch.height = 0.06
		patch.radial_segments = 24
		instance.mesh = patch
	elif effect is BoomerangEffect:
		# A bent silhouette, with both wings inside the contact radius.
		for side: float in [-1.0, 1.0]:
			var wing := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = Vector3(0.32, 0.23, 1.2) * effect.radius
			wing.mesh = shape
			wing.rotation.y = side * deg_to_rad(48.0)
			wing.position = Vector3(0.0, 0.0, 0.42) * effect.radius \
					- wing.basis.z * shape.size.z * 0.43
			instance.add_child(wing)
	elif effect.moves():
		var ball := SphereMesh.new()
		ball.radius = effect.radius
		ball.height = effect.radius * 2.0
		instance.mesh = ball
	else:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = effect.radius
		cone.height = effect.radius * 2.0
		instance.mesh = cone
	if not _materials.has(effect):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.3
		if effect is SlipHazardEffect:
			material.roughness = 0.22
		_materials[effect] = material
	instance.material_override = _materials[effect]
	if effect is BoomerangEffect:
		for wing: Node in instance.get_children():
			(wing as MeshInstance3D).material_override = _materials[effect]
	return instance

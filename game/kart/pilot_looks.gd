class_name PilotLooks
extends RefCounted
## Looks of the characters' pilots and of their matching karts (30/11, first
## world): about 3.5 heads tall, a big pilot in a small kart, and never a face
## (no eyes, no mouth: a smooth barrel head, a bomb-shaped helmet with a
## visor). Cosmetic only: KartVisual adds them; the race never reads them. A
## kart is made in pieces: the chassis (the kart type) keeps its wheels, the
## set adds its own hull and fittings (plain shapes made by code).
##   tonneau: Capitaine Tonneau, an automaton with a barrel body, a small
##     barrel head, a huge black tricorne with a gold edge and a red feather,
##     a red scarf, a ship's wheel on his back: a model made by TRELLIS (image
##     to 3D, 01/12), see _tonneau_model(); wooden crate kart, two barrels on
##     the back.
##   meche (plain shapes made by code): Mèche, a black suit with orange stripes, a round bomb helmet with
##     an orange visor and a lit fuse; black kart with orange stripes, two
##     fireworks rockets on the back.
##   comte: Comte Minuit (Noctambule), a vampire in a black suit and a red-lined
##     cape, a high pointed collar, a full black helmet with a dark red visor (no
##     face); black kart with red stripes, two exhaust pipes on the back.

const LOOKS: Array[StringName] = [&"tonneau", &"meche", &"rouage", &"comte"]
## Height of a head (m): the pilot is about 3.5 of them standing.
const HEAD: float = 0.42
const TONNEAU_MODEL: PackedScene = preload("res://kart/pilots/tonneau-trellis.glb")
## Size and height of the model so that it stands on the seat like the plain pilots.
const TONNEAU_MODEL_SCALE: float = 2.5
const TONNEAU_MODEL_LIFT: float = 0.3
const COMTE_MODEL: PackedScene = preload("res://kart/pilots/comte-trellis.glb")
const CAPE_RED := Color(0.7, 0.08, 0.1)
const PIPE_GREY := Color(0.28, 0.28, 0.32)
## The pilot is drawn at this share of the sizes below (chosen by the user on
## 30/11 among 1.18, 1.0, 0.85 and 0.7 captures): still a big pilot in a small
## kart, no longer towering over it.
const PILOT_SCALE: float = 0.85
## Fittings on the back of the kart (barrels, rockets), scaled with the pilot
## so they never hide him.
const BACK_SCALE: float = 0.8

const WOOD := Color(0.62, 0.41, 0.22)
const WOOD_DARK := Color(0.42, 0.26, 0.13)
const METAL := Color(0.55, 0.57, 0.6)
const SUIT_BLACK := Color(0.1, 0.1, 0.12)
const STRIPE_ORANGE := Color(1.0, 0.5, 0.08)
const ROCKET_RED := Color(0.88, 0.15, 0.15)
const ROCKET_WHITE := Color(0.96, 0.95, 0.92)
const SPARK := Color(1.0, 0.86, 0.3)
const COPPER := Color(0.76, 0.44, 0.22)
const COPPER_DARK := Color(0.48, 0.27, 0.14)
const BRASS := Color(0.88, 0.72, 0.28)
const DIAL_CREAM := Color(0.94, 0.9, 0.8)


## True when `look` names a set of this file.
static func has(look: StringName) -> bool:
	return LOOKS.has(look)


## The set `look`: a node holding the kart's hull and fittings ("Habillage")
## and the pilot ("Pilote", leaning in KartVisual). `body_size`, `body_bottom`
## and `seat_z` give the chassis's plain hull; `paint` the kart's own colour,
## kept on its number plate so every kart stays told apart.
static func build(look: StringName, body_size: Vector3, body_bottom: float, seat_z: float,
		paint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Look"
	var dressing := Node3D.new()
	dressing.name = "Habillage"
	root.add_child(dressing)
	var pilot := Node3D.new()
	pilot.name = "Pilote"
	var seat := body_bottom + body_size.y
	pilot.position = Vector3(0.0, seat, seat_z)
	pilot.scale = Vector3.ONE * PILOT_SCALE
	root.add_child(pilot)
	match look:
		&"tonneau":
			_tonneau_kart(dressing, body_size, body_bottom, seat_z)
			pilot.add_child(_tonneau_model())
		&"meche":
			_meche_kart(dressing, body_size, body_bottom, seat_z)
			_meche(pilot)
		&"rouage":
			_rouage_kart(dressing, body_size, body_bottom, seat_z)
			_rouage(pilot)
		&"comte":
			_comte_kart(dressing, body_size, body_bottom, seat_z)
			pilot.add_child(_comte_model())
	# The kart's own colour on a plate at the front.
	dressing.add_child(_box(Vector3(body_size.x * 0.45, 0.2, 0.05),
			Vector3(0.0, body_bottom + body_size.y * 0.55, -body_size.z * 0.5 - 0.05), paint))
	return root


# --- Capitaine Tonneau ------------------------------------------------------

static func _tonneau_kart(dressing: Node3D, size: Vector3, bottom: float, seat_z: float) -> void:
	var top := bottom + size.y
	dressing.add_child(_box(size, Vector3(0.0, bottom + size.y * 0.5, 0.0), WOOD))
	# Planks: dark lines along both sides, metal bands at the corners.
	for side: float in [-1.0, 1.0]:
		for k: int in 2:
			dressing.add_child(_box(Vector3(0.03, 0.025, size.z * 0.98),
					Vector3(side * (size.x * 0.5 + 0.005), bottom + size.y * (0.35 + 0.33 * float(k)), 0.0),
					WOOD_DARK))
		for end: float in [-1.0, 1.0]:
			dressing.add_child(_box(Vector3(0.06, size.y + 0.02, 0.1),
					Vector3(side * size.x * 0.5, bottom + size.y * 0.5, end * (size.z * 0.5 - 0.05)), METAL))
	# Ship's wheel in front of the pilot.
	var wheel := Node3D.new()
	wheel.name = "Gouvernail"
	wheel.position = Vector3(0.0, top + 0.42, seat_z - 0.62)
	wheel.rotation.x = -0.5
	dressing.add_child(wheel)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.18
	rim.outer_radius = 0.23
	rim.rings = 16
	rim.ring_segments = 6
	var ring := _mesh(rim, WOOD_DARK, Vector3.ZERO)
	ring.rotation.x = PI * 0.5
	wheel.add_child(ring)
	for k: int in 4:
		var spoke := _box(Vector3(0.6, 0.04, 0.04), Vector3.ZERO, WOOD_DARK)
		spoke.rotation.z = PI * 0.25 * float(k)
		wheel.add_child(spoke)
	dressing.add_child(_box(Vector3(0.06, 0.42, 0.06), Vector3(0.0, top + 0.18, seat_z - 0.62), WOOD_DARK))
	# Two barrels on the back, beside the seat: seen from behind.
	for side: float in [-1.0, 1.0]:
		var barrel := _barrel(0.17 * BACK_SCALE, 0.4 * BACK_SCALE)
		barrel.position = Vector3(side * (size.x * 0.5 - 0.12), top + 0.2 * BACK_SCALE, size.z * 0.5 - 0.2)
		dressing.add_child(barrel)


## Capitaine Tonneau himself: a model made by TRELLIS (image to 3D) from the back
## view of his character sheet, cleaned in Blender (legs cut off, 4,000 triangles,
## 512 px texture, non-metallic material). The model's front is the sheet's back,
## ship's wheel and all, so it faces the chase camera as it is. Method and files:
## made with TRELLIS, then simplified in Blender.
static func _tonneau_model() -> Node3D:
	var model := TONNEAU_MODEL.instantiate() as Node3D
	model.name = "ModeleIA"
	model.scale = Vector3.ONE * TONNEAU_MODEL_SCALE
	model.position = Vector3(0.0, TONNEAU_MODEL_LIFT, 0.0)
	return model


## Barrel standing up: wood, wider in the middle, two iron hoops.
static func _barrel(radius: float, height: float) -> Node3D:
	var barrel := Node3D.new()
	barrel.add_child(_cylinder(radius * 0.88, radius * 0.88, height, WOOD, Vector3.ZERO))
	barrel.add_child(_cylinder(radius, radius, height * 0.5, WOOD, Vector3.ZERO))
	for at: float in [-0.3, 0.3]:
		barrel.add_child(_cylinder(radius * 1.02, radius * 1.02, height * 0.08, METAL,
				Vector3(0.0, at * height, 0.0)))
	return barrel


# --- Mèche ------------------------------------------------------------------

static func _meche_kart(dressing: Node3D, size: Vector3, bottom: float, seat_z: float) -> void:
	var top := bottom + size.y
	dressing.add_child(_box(size, Vector3(0.0, bottom + size.y * 0.5, 0.0), SUIT_BLACK))
	for side: float in [-1.0, 1.0]:
		dressing.add_child(_box(Vector3(0.03, 0.07, size.z * 0.96),
				Vector3(side * (size.x * 0.5 + 0.005), bottom + size.y * 0.7, 0.0), STRIPE_ORANGE))
	dressing.add_child(_box(Vector3(0.12, 0.03, size.z * 0.5),
			Vector3(0.0, top + 0.005, -size.z * 0.25), STRIPE_ORANGE))
	# Small round steering wheel.
	var rim := TorusMesh.new()
	rim.inner_radius = 0.13
	rim.outer_radius = 0.17
	rim.rings = 14
	rim.ring_segments = 5
	var wheel := _mesh(rim, SUIT_BLACK, Vector3(0.0, top + 0.38, seat_z - 0.55))
	wheel.rotation.x = PI * 0.5 - 0.5
	dressing.add_child(wheel)
	dressing.add_child(_box(Vector3(0.05, 0.36, 0.05), Vector3(0.0, top + 0.17, seat_z - 0.58), SUIT_BLACK))
	# Two fireworks rockets standing behind the shoulders, red and white.
	for side: float in [-1.0, 1.0]:
		var rocket := Node3D.new()
		rocket.name = "Fusee"
		rocket.position = Vector3(side * 0.34, top + 0.12, seat_z + 0.32)
		rocket.rotation.x = 0.25
		rocket.scale = Vector3.ONE * BACK_SCALE
		dressing.add_child(rocket)
		for k: int in 4:
			rocket.add_child(_cylinder(0.09, 0.09, 0.16, ROCKET_RED if k % 2 == 0 else ROCKET_WHITE,
					Vector3(0.0, 0.08 + 0.16 * float(k), 0.0)))
		rocket.add_child(_cylinder(0.0, 0.11, 0.2, ROCKET_RED, Vector3(0.0, 0.74, 0.0)))


static func _meche(pilot: Node3D) -> void:
	# Black suit, orange stripes down the back and round the waist.
	var torso := CapsuleMesh.new()
	torso.radius = 0.3
	torso.height = 0.8
	pilot.add_child(_mesh(torso, SUIT_BLACK, Vector3(0.0, 0.4, 0.0)))
	for side: float in [-1.0, 1.0]:
		var stripe := _box(Vector3(0.06, 0.5, 0.04), Vector3(side * 0.12, 0.42, 0.29), STRIPE_ORANGE)
		pilot.add_child(stripe)
	pilot.add_child(_cylinder(0.305, 0.305, 0.06, STRIPE_ORANGE, Vector3(0.0, 0.2, 0.0)))
	# Round bomb helmet, an orange visor in front: no face behind it.
	var middle := 0.78 + HEAD * 0.5
	var helmet := Node3D.new()
	helmet.name = "Casque"
	helmet.position = Vector3(0.0, middle, 0.0)
	pilot.add_child(helmet)
	helmet.add_child(_mesh(_sphere(HEAD * 0.68), SUIT_BLACK, Vector3.ZERO))
	var visor := _mesh(_sphere(0.24), STRIPE_ORANGE, Vector3(0.0, -0.01, -0.16))
	visor.scale = Vector3(1.0, 0.62, 0.62)
	helmet.add_child(visor)
	helmet.add_child(_cylinder(0.08, 0.08, 0.08, METAL, Vector3(0.0, HEAD * 0.68 + 0.02, 0.0)))
	var fuse := _cylinder(0.018, 0.018, 0.2, WOOD_DARK, Vector3(0.04, HEAD * 0.68 + 0.13, 0.03))
	fuse.rotation.z = -0.45
	helmet.add_child(fuse)
	var spark := _mesh(_sphere(0.07), SPARK, Vector3(0.09, HEAD * 0.68 + 0.23, 0.05))
	spark.name = "Etincelle"
	(spark.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	helmet.add_child(spark)
	# Black arms, orange gloves on the wheel.
	for side: float in [-1.0, 1.0]:
		var shoulder := Vector3(side * 0.3, 0.62, 0.0)
		var hand := Vector3(side * 0.13, 0.5, -0.5)
		pilot.add_child(_limb(shoulder, hand, 0.075, SUIT_BLACK))
		pilot.add_child(_mesh(_sphere(0.085), STRIPE_ORANGE, hand))


# --- Maître Rouage (Rembobineur) --------------------------------------------

static func _rouage_kart(dressing: Node3D, size: Vector3, bottom: float, seat_z: float) -> void:
	var top := bottom + size.y
	dressing.add_child(_box(size, Vector3(0.0, bottom + size.y * 0.5, 0.0), COPPER_DARK))
	for side: float in [-1.0, 1.0]:
		dressing.add_child(_box(Vector3(0.03, 0.06, size.z * 0.96),
				Vector3(side * (size.x * 0.5 + 0.005), bottom + size.y * 0.65, 0.0), BRASS))
	# Brass steering wheel.
	var rim := TorusMesh.new()
	rim.inner_radius = 0.14
	rim.outer_radius = 0.18
	rim.rings = 14
	rim.ring_segments = 5
	var wheel := _mesh(rim, BRASS, Vector3(0.0, top + 0.38, seat_z - 0.55))
	wheel.rotation.x = PI * 0.5 - 0.5
	dressing.add_child(wheel)
	dressing.add_child(_box(Vector3(0.05, 0.36, 0.05), Vector3(0.0, top + 0.17, seat_z - 0.58), COPPER_DARK))
	# Two brass gears mounted behind the seat.
	for side: float in [-1.0, 1.0]:
		var gear := _gear(0.24 * BACK_SCALE, 0.07 * BACK_SCALE)
		gear.position = Vector3(side * 0.34, top + 0.28 * BACK_SCALE, size.z * 0.5 - 0.12)
		gear.rotation.x = PI * 0.5
		dressing.add_child(gear)


static func _rouage(pilot: Node3D) -> void:
	# Copper coat and brass belt, slim silhouette.
	var torso := CapsuleMesh.new()
	torso.radius = 0.27
	torso.height = 0.82
	pilot.add_child(_mesh(torso, COPPER, Vector3(0.0, 0.41, 0.0)))
	pilot.add_child(_cylinder(0.28, 0.28, 0.07, BRASS, Vector3(0.0, 0.24, 0.0)))
	# Smooth clock-dial automaton head (no eyes, no mouth) under a copper top hat.
	var middle := 0.8 + HEAD * 0.45
	var head := Node3D.new()
	head.name = "Cadran"
	head.position = Vector3(0.0, middle, 0.0)
	pilot.add_child(head)
	var dial := _cylinder(HEAD * 0.58, HEAD * 0.58, 0.18, DIAL_CREAM, Vector3.ZERO)
	dial.rotation.x = PI * 0.5
	head.add_child(dial)
	var casing := _cylinder(HEAD * 0.64, HEAD * 0.64, 0.14, BRASS, Vector3.ZERO)
	casing.rotation.x = PI * 0.5
	head.add_child(casing)
	# Top hat with brass band and small gear on the back.
	var hat_y := HEAD * 0.52
	head.add_child(_cylinder(0.32, 0.32, 0.05, COPPER_DARK, Vector3(0.0, hat_y, 0.0)))
	head.add_child(_cylinder(0.2, 0.21, 0.34, COPPER_DARK, Vector3(0.0, hat_y + 0.18, 0.0)))
	head.add_child(_cylinder(0.215, 0.215, 0.06, BRASS, Vector3(0.0, hat_y + 0.06, 0.0)))
	var hat_gear := _gear(0.11, 0.03)
	hat_gear.position = Vector3(0.14, hat_y + 0.16, 0.16)
	hat_gear.rotation.x = PI * 0.5
	head.add_child(hat_gear)
	for side: float in [-1.0, 1.0]:
		var shoulder := Vector3(side * 0.28, 0.62, 0.0)
		var hand := Vector3(side * 0.13, 0.5, -0.5)
		pilot.add_child(_limb(shoulder, hand, 0.07, COPPER))
		pilot.add_child(_mesh(_sphere(0.08), COPPER_DARK, hand))


static func _gear(radius: float, thickness: float) -> Node3D:
	var gear := Node3D.new()
	gear.add_child(_cylinder(radius, radius, thickness, BRASS, Vector3.ZERO))
	gear.add_child(_cylinder(radius * 0.35, radius * 0.35, thickness * 1.2, COPPER_DARK, Vector3.ZERO))
	for k: int in 4:
		var tooth := _box(Vector3(radius * 2.35, thickness * 0.9, radius * 0.3), Vector3.ZERO, BRASS)
		tooth.rotation.y = PI * 0.25 * float(k)
		gear.add_child(tooth)
	return gear


# --- Comte Minuit -----------------------------------------------------------

## Black kart, red stripes, a small wheel, two exhaust pipes on the back.
static func _comte_kart(dressing: Node3D, size: Vector3, bottom: float, seat_z: float) -> void:
	var top := bottom + size.y
	dressing.add_child(_box(size, Vector3(0.0, bottom + size.y * 0.5, 0.0), SUIT_BLACK))
	for side: float in [-1.0, 1.0]:
		dressing.add_child(_box(Vector3(0.03, 0.07, size.z * 0.96),
				Vector3(side * (size.x * 0.5 + 0.005), bottom + size.y * 0.7, 0.0), CAPE_RED))
	dressing.add_child(_box(Vector3(0.12, 0.03, size.z * 0.5), Vector3(0.0, top + 0.005, -size.z * 0.25), CAPE_RED))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.13
	rim.outer_radius = 0.17
	rim.rings = 14
	rim.ring_segments = 5
	var wheel := _mesh(rim, SUIT_BLACK, Vector3(0.0, top + 0.38, seat_z - 0.55))
	wheel.rotation.x = PI * 0.5 - 0.5
	dressing.add_child(wheel)
	dressing.add_child(_box(Vector3(0.05, 0.36, 0.05), Vector3(0.0, top + 0.17, seat_z - 0.58), SUIT_BLACK))
	for side: float in [-1.0, 1.0]:
		var pipe := _cylinder(0.07, 0.07, 0.32, PIPE_GREY, Vector3(side * (size.x * 0.5 - 0.1), top + 0.1, size.z * 0.5 - 0.1))
		pipe.rotation.x = PI * 0.5 - 0.25
		dressing.add_child(pipe)


## The Count himself: a model made by TRELLIS from the front view of his sheet and
## the back view made by Gemini (02/12), legs cut off like the others. The model's
## front is the helmet's visor, so it is turned round to show his back.
static func _comte_model() -> Node3D:
	var model := COMTE_MODEL.instantiate() as Node3D
	model.name = "ModeleIA"
	model.scale = Vector3.ONE * TONNEAU_MODEL_SCALE
	model.position = Vector3(0.0, TONNEAU_MODEL_LIFT, 0.0)
	model.rotation.y = PI
	return model


# --- Shapes -----------------------------------------------------------------

## Upright cylinder centred on `at`.
static func _cylinder(top: float, bottom: float, height: float, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 1
	return _mesh(mesh, color, at)


## Cylinder from `from` to `to`.
static func _limb(from: Vector3, to: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var limb := _cylinder(radius, radius, from.distance_to(to), color, (from + to) * 0.5)
	var along := (to - from).normalized()
	var side := along.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized()
	limb.basis = Basis(side, along, side.cross(along))
	return limb


static func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	return mesh


static func _box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(mesh, color, at)


static func _mesh(mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	instance.material_override = material
	instance.position = at
	return instance

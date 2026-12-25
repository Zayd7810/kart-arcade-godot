extends GutTest
## What shows of the effects of items and ultis under way (docs §5.3, "la
## prise": every brick shows on screen): a bubble round the kart while an
## effect with an aura lasts on it, a ring on the ground while it charges a
## power, wider as it nears going off, and a tint over the screen of the
## view of the kart an effect with a screen colour lasts on, that view only.
## All of it reads the kart's state and changes nothing.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	Track.ground(_world)
	await wait_physics_frames(2)


func _lasting(kart: Kart, aura: Color, screen: Color) -> RunningEffect:
	var lever := LeverEffect.new()
	lever.aura_color = aura
	lever.screen_color = screen
	var running := RunningEffect.create(RunningEffect.Kind.LASTING, null, lever, Simulation.ticks(30.0), -1)
	kart.add_effect(running)
	return running


func test_a_kart_shows_a_bubble_while_an_aura_lasts_and_a_ring_while_it_charges() -> void:
	var kart := Lab.spawn(_world)
	var visual := KartVisual.new()
	kart.add_child(visual)
	await wait_physics_frames(2)
	assert_false(visual._aura.visible, "nothing under way: no bubble")
	assert_false(visual._charge.visible, "nor ring")
	var colour := Color(0.3, 0.7, 1.0, 0.35)
	var running := _lasting(kart, colour, Color(0.0, 0.0, 0.0, 0.0))
	var before := kart.capture_state()
	await wait_physics_frames(1)
	assert_true(visual._aura.visible, "a bubble round the kart")
	assert_eq(visual._aura_material.albedo_color, colour, "in the effect's colour")
	assert_true(kart.state.equals(before), "only read")
	kart.remove_effect(running)
	await wait_physics_frames(1)
	assert_false(visual._aura.visible, "gone with the effect")
	var power := PowerDef.new()
	power.charge_time = 1.0
	power.color = Color(1.0, 0.3, 0.2)
	var charge := RunningEffect.create(RunningEffect.Kind.CHARGE, power, null, Simulation.ticks(1.0), 0)
	kart.add_effect(charge)
	await wait_physics_frames(1)
	assert_true(visual._charge.visible, "a ring while it charges")
	var early := visual._charge.scale.x
	charge.ticks_left = 5
	await wait_physics_frames(1)
	assert_gt(visual._charge.scale.x, early * 2.0, "wider as it nears going off")


func test_only_the_view_of_the_kart_an_effect_lasts_on_is_tinted() -> void:
	var mine := Lab.spawn(_world, Vector3(-5.0, 0.0, 0.0))
	var theirs := Lab.spawn(_world, Vector3(5.0, 0.0, 0.0))
	var screens: Array[ScreenEffects] = []
	for kart: Kart in [mine, theirs]:
		var screen := ScreenEffects.new()
		screen.kart = kart
		add_child_autofree(screen)
		screens.append(screen)
	await wait_process_frames(2)
	assert_false(screens[0]._tint.visible, "nothing under way: a clear view")
	var ink := Color(0.05, 0.05, 0.1, 0.7)
	_lasting(mine, Color(0.0, 0.0, 0.0, 0.0), ink)
	await wait_process_frames(2)
	assert_true(screens[0]._tint.visible, "the view of the kart it lasts on")
	assert_eq(screens[0]._tint.color, ink)
	assert_false(screens[1]._tint.visible, "not the other's")


func test_semeur_hazards_show_their_own_colours_and_oil_is_flat() -> void:
	var semeur: PowerDef = preload("res://abilities/ultis/semeur.tres")
	var oil: PowerDef = preload("res://items/objets/flaque_huile.tres")
	var trail := semeur.hazard() as TrapTrailEffect
	var view := autofree(HazardsView.new()) as HazardsView
	var effects: Array[HazardEffect] = [trail, trail.ink, oil.hazard(), trail.flash]
	var colours: Array[Color] = [semeur.color, trail.ink.contact_power.color,
			oil.color, trail.flash.contact_power.color]
	for i: int in effects.size():
		var hazard := RacePowers.Hazard.new()
		hazard.effect = effects[i]
		hazard.power = oil if effects[i] is SlipHazardEffect else semeur
		var mesh := autofree(view._hazard_mesh(hazard)) as MeshInstance3D
		var material := mesh.material_override as StandardMaterial3D
		assert_eq(material.albedo_color, colours[i])
		var shape := mesh.mesh as CylinderMesh
		assert_eq(shape.top_radius > 0.0, effects[i] is SlipHazardEffect)

extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const SHOT: ItemDef = preload("res://items/objets/projectile.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const CLOUD: ItemDef = preload("res://items/objets/nuage.tres")
const AVERSE: ItemDef = preload("res://items/objets/averse.tres")
const SOIN: ItemDef = preload("res://items/objets/soin.tres")
const FLASH: ItemDef = preload("res://items/objets/flash.tres")
const HOOK: ItemDef = preload("res://items/objets/grappin.tres")
const DECOY: ItemDef = preload("res://items/objets/leurre.tres")
const MARK: ItemDef = preload("res://items/objets/inversion.tres")
const PUPPET: PowerDef = preload("res://abilities/ultis/marionnettiste.tres")
const REWIND: PowerDef = preload("res://abilities/ultis/rembobinage.tres")
const DUEL: PowerDef = preload("res://abilities/ultis/isolement.tres")
const CLONE: PowerDef = preload("res://abilities/ultis/clone.tres")
const RIFT: PowerDef = preload("res://abilities/ultis/faille.tres")
const METEOR: PowerDef = preload("res://abilities/ultis/meteores.tres")
const SEMEUR: PowerDef = preload("res://abilities/ultis/semeur.tres")


func test_reliable_item_messages_use_only_validated_variant_values() -> void:
	var shot := _world_rows()[0] as Array
	var events: Array[Array] = [
		[0, 1, 60], [0, SHOT.resource_path, 1, 45], [0, SHOT.resource_path], [0, SHOT.resource_path],
		[0, 1, SHOT.resource_path], [1, RaceItems.StealFailure.PROTECTED],
		[0, RacePowers.KartAction.KEEP_EFFECT, [MARK.resource_path, 0, 180, 1, 0, true]],
		[0, -1], [0, 1], [0, 1, MARK.resource_path], [shot], [shot],
		[0, Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3.UP), Color.RED],
		[Vector3.ONE], [Vector3.ONE],
		[0, PUPPET.resource_path], [1, 120],
		[0, 1, Transform3D.IDENTITY, Transform3D.IDENTITY, Color.RED], [0, 1, true],
		[0, 1, Transform3D.IDENTITY, Transform3D.IDENTITY, REWIND.resource_path],
		[0, 1, DUEL.resource_path], [1, 0, DUEL.resource_path],
		[0, 1, true],
		[0, DUEL.resource_path],
		[Vector3.UP, Color.WHITE],
	]
	assert_eq(events.size(), NetItemWire.Event.size())
	var received: Array = bytes_to_var(var_to_bytes(events))
	assert_eq(received, events)
	for kind: int in events.size():
		assert_true(NetItemWire.valid_event(kind, received[kind]), "event %d" % kind)
		var truncated := events[kind].slice(0, -1)
		assert_false(NetItemWire.valid_event(kind, truncated), "truncated event %d" % kind)
	assert_true(NetItemWire.valid_event(NetItemWire.Event.HAND, [0, "", 0, 0]))
	assert_false(NetItemWire.valid_event(NetItemWire.Event.HAND, [0, "", 1, 0]))
	assert_false(NetItemWire.valid_event(NetItemWire.Event.SWAP_CANCELLED, [1, 1, true]))
	assert_true(NetItemWire.valid_event(NetItemWire.Event.ISOLATION_ENDED, [-1, -1, DUEL.resource_path]))
	assert_false(NetItemWire.valid_event(NetItemWire.Event.DUEL_SHOT, [-1, DUEL.resource_path]))
	assert_false(NetItemWire.valid_event(NetItemWire.Event.USED, [0, "res://items/objets/../regles/competition.tres"]))
	assert_false(NetItemWire.valid_event(NetItemWire.Event.KART,
		[0, RacePowers.KartAction.KEEP_EFFECT, [MARK.resource_path, 99, 180, 1, 0, true]]))
	assert_false(NetItemWire.valid_event(NetItemWire.Event.KART, [0, RacePowers.KartAction.SPIN, [-1]]))
	assert_true(NetItemWire.valid_event(NetItemWire.Event.KART,
			[0, RacePowers.KartAction.KEEP_EFFECT, [SOIN.resource_path, 0, 120, 0, 0, true]]))
	assert_true(NetItemWire.valid_request(7, 12, 7))
	assert_false(NetItemWire.valid_request(6, 12, 7))
	assert_false(NetItemWire.valid_request(7, -1, 7))


func test_ulti_operations_resolve_nested_bricks_and_validate_owners() -> void:
	var autopilot := (PUPPET.effects[0] as PuppetEffect).autopilot
	var index := NetItemWire.brick_index(PUPPET, autopilot)
	assert_gte(index, 1)
	assert_same(NetItemWire.brick(PUPPET.resource_path, index), autopilot)
	var trail := SEMEUR.hazard() as TrapTrailEffect
	for hazard: HazardEffect in [trail.ink, trail.flash]:
		var trap_index := NetItemWire.brick_index(SEMEUR, hazard)
		assert_gte(trap_index, 1)
		assert_same(NetItemWire.brick(SEMEUR.resource_path, trap_index), hazard)
	assert_true(NetItemWire.valid_event(NetItemWire.Event.KART,
		[0, RacePowers.KartAction.KEEP_EFFECT, [PUPPET.resource_path, index, 120, 1, 0, true]]))
	assert_true(NetItemWire.valid_event(NetItemWire.Event.KART,
		[0, RacePowers.KartAction.REWIND, [1, REWIND.resource_path, 0, 20]]))
	assert_false(NetItemWire.valid_event(NetItemWire.Event.KART,
		[0, RacePowers.KartAction.REWIND, [1, PUPPET.resource_path, 0, 20]]))
	assert_false(NetItemWire.valid_rewind_result(-1, Transform3D.IDENTITY, Transform3D.IDENTITY))


func _world_rows() -> Array:
	return [
		[NetItemWire.World.HAZARD, 1, SHOT.resource_path, 0, 1, Vector3.ZERO, Vector3.UP,
			Vector3.ZERO, 10.0, 0, -1, 0, 4, 4, 184],
		[NetItemWire.World.CLOUD, 2, CLOUD.resource_path, 0, 1, 0, 0.0, 0, 0.0,
			0.0, 0.0, 4, 8, 90],
		[NetItemWire.World.WALL, 3, WALL.resource_path, 0, 1, Transform3D.IDENTITY, -3.0, 3.0, 90, 2],
		[NetItemWire.World.HOOK, 4, HOOK.resource_path, 0, 1, Vector3.ZERO, Vector3.FORWARD, 0, false],
		[NetItemWire.World.DECOY, 1, DECOY.resource_path, 0, 0, Transform3D.IDENTITY, Vector3.ONE],
		[NetItemWire.World.CLONE, 2, CLONE.resource_path, 0, 0, Transform3D.IDENTITY, Vector3.ONE,
			SHOT.resource_path, 3],
		[NetItemWire.World.RIFT, 6, RIFT.resource_path, 0, 0, Transform3D.IDENTITY,
			Transform3D(Basis.IDENTITY, Vector3.FORWARD * 50.0), -2.5, 2.5, 190],
		[NetItemWire.World.HAZARD, 7, METEOR.resource_path, 0, 0, Vector3.UP * 26.0, Vector3.UP,
			Vector3.ZERO, 10.0, 0, -1, 0, 4, 76, 76],
		[NetItemWire.World.FLASH, 8, FLASH.resource_path, 0, 1, Vector3(0.0, 2.0, 0.0), 4, 34],
		[NetItemWire.World.CLOUD, 9, AVERSE.resource_path, 0, 1, -1, 0.0, 0, 0.0,
			0.0, 0.0, 4, 8, 90],
	]


func test_world_snapshots_round_trip_and_reject_bad_rows_before_display() -> void:
	var original := _world_rows()
	var received: Array = bytes_to_var(var_to_bytes(original))
	assert_eq(received, original)
	assert_true(NetItemWire.valid_world(4, received))
	assert_false(NetItemWire.valid_world(-1, received))
	assert_false(NetItemWire.valid_world(4, [received[0], received[0]]))
	assert_false(NetItemWire.valid_world(4, [17]))
	received[0][5] = Vector3(NAN, 0.0, 0.0)
	assert_false(NetItemWire.valid_world(4, received))
	received = original.duplicate(true)
	received[1][2] = SHOT.resource_path
	assert_false(NetItemWire.valid_world(4, received))
	received = original.duplicate(true)
	received[3][7] = -1
	received[3][8] = true
	assert_false(NetItemWire.valid_world(4, received))


func test_world_smooths_motion_keeps_identity_and_removes_items_on_the_host_timeline() -> void:
	var lab := Lab.build(self, Lab.bots(2, Lab.EASY), 1)
	var powers := lab.manager.powers
	powers.begin(lab.manager)
	powers.authoritative = false
	var world := NetItemWorld.new()
	var first := _world_rows()
	var next := first.duplicate(true)
	next[0][5] = Vector3(2.0, 0.0, 0.0)
	next[3][5] = Vector3(0.0, 0.0, -2.0)
	next[4][5] = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 2.0))
	next[8][5] = Vector3(0.0, 3.0, 0.0)
	assert_true(world.receive(10, first, lab.track.path))
	assert_true(world.receive(12, next, lab.track.path))
	assert_false(world.receive(11, [], lab.track.path))
	world.present(9.0, powers)
	assert_true(powers.hazards.is_empty())
	world.present(10.0, powers)
	assert_eq(powers.hazards.size(), 2)
	assert_eq(powers.walls.size(), 1)
	assert_eq(powers.clouds.size(), 2)
	assert_eq(powers.clouds[0].over, 0)
	assert_true(powers.clouds[1].effect.whole_track)
	assert_true(powers.clouds[1].frames.is_empty())
	assert_eq(powers.clouds[0].reached.size(), lab.manager.kart_count())
	assert_eq(powers.hooks.size(), 1)
	assert_eq(powers.decoys.size(), 2)
	assert_eq(powers.clones.size(), 1)
	assert_true(powers.decoys.has(powers.clones[0]))
	assert_same(powers.clones[0].held_item, SHOT)
	assert_eq(powers.rifts.size(), 1)
	assert_eq(powers.rifts[0].exit_frame.origin, Vector3.FORWARD * 50.0)
	assert_true(powers.hazards[1].effect is MeteorEffect)
	var clone := powers.clones[0]
	var hazard := powers.hazards[0]
	var wall := powers.walls[0]
	world.present(11.0, powers)
	assert_same(powers.hazards[0], hazard)
	assert_same(powers.clones[0], clone)
	assert_same(powers.walls[0], wall)
	assert_eq(hazard.position, Vector3.RIGHT)
	assert_eq(powers.hooks[0].position, Vector3.FORWARD)
	assert_eq(powers.decoys[0].frame.origin, Vector3.BACK)
	assert_true(powers.is_wet(powers.clouds[0]))
	assert_eq(powers.flashes.size(), 1)
	assert_eq(powers.flashes[0].position, Vector3(0.0, 2.5, 0.0))
	world.present(30.0, powers)
	assert_eq(hazard.position, Vector3(8.0, 0.0, 0.0), "extrapolation stops after six ticks")
	assert_true(world.receive(32, [], lab.track.path))
	world.present(32.0, powers)
	assert_true(powers.hazards.is_empty())
	assert_true(powers.walls.is_empty())
	assert_true(powers.clones.is_empty())
	assert_true(powers.rifts.is_empty())
	assert_true(powers.flashes.is_empty())
	lab.dispose()

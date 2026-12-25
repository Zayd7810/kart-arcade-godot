class_name KartContacts
extends RefCounted
## Kart to kart contact (docs §4.4), resolved by the simulation itself, not
## by the physics engine, so it is the same on every run. Seen from above,
## each kart is a capsule along its length, as wide as its chassis. Karts
## that overlap are pushed apart and trade their speed along the contact,
## with a small bounce at most: they push, they do not ping off each other.
## The effects of every pair are summed first and applied after, so the
## outcome does not depend on the order the pairs are looked at.
## Two levers of the karts (KartLevers, set by items and ultis) play a part:
## a ghost goes through the others, and the weight factor makes a kart push
## harder and be pushed less.

## Share of the closing speed sent back: low, so karts push rather than bounce.
const BOUNCE: float = 0.15
## Karts further apart in height than this pass over one another (a jump).
const HEIGHT_CLEARANCE: float = 0.8
## Most a kart is moved per tick to undo an overlap, so a deep one (a kart
## put back onto another) eases out over a few ticks instead of throwing it.
const MAX_SHIFT: float = 0.25
## Overlap left alone, so that karts resting against each other do not jitter.
const SLOP: float = 0.01
const EPSILON: float = 1e-6


## Pushes apart every pair of overlapping karts. Optionally reports the pairs,
## in slot order, and their closing speeds before the response.
## The mask discards a remote kart's share without changing the pair calculation.
static func resolve(karts: Array[Kart], pairs: Array[Vector2i] = [],
		impact_speeds: Array[float] = [], driven_elsewhere: PackedByteArray = [],
		swapped_contacts_until: Dictionary[Vector2i, int] = {},
		excluded: PackedByteArray = []) -> int:
	var count := karts.size()
	var centres := PackedVector2Array()
	var heads := PackedVector2Array()
	var tails := PackedVector2Array()
	var radii := PackedFloat64Array()
	var reaches := PackedFloat64Array()
	var lightness := PackedFloat64Array()
	var ghosts := PackedByteArray()
	for kart_index: int in count:
		var kart := karts[kart_index]
		var levers := kart.levers()
		var xform := kart.state.transform
		var size := kart.stats.chassis_size
		var centre := Vector2(xform.origin.x, xform.origin.z)
		var forward := Vector2(-xform.basis.z.x, -xform.basis.z.z)
		forward = forward.normalized() if forward.length_squared() > EPSILON else Vector2(0.0, -1.0)
		var radius := size.x * 0.5
		var half := maxf(0.0, size.z * 0.5 - radius)
		centres.append(centre)
		heads.append(centre + forward * half)
		tails.append(centre - forward * half)
		radii.append(radius)
		reaches.append(half + radius)
		lightness.append(1.0 / (kart.stats.weight * levers.weight_factor))
		var skip_contacts := levers.ghost or (kart_index < excluded.size() and excluded[kart_index] != 0)
		if not skip_contacts:
			for running: RunningEffect in kart.state.effects:
				if running.kind == RunningEffect.Kind.LASTING and running.effect.ignores_kart_contacts():
					skip_contacts = true
					break
		ghosts.append(1 if skip_contacts else 0)
	var isolated_partners: Array[int] = []
	for kart: Kart in karts:
		isolated_partners.append(IsolationEffect.partner_of(kart))

	var shifts: Array[Vector3] = []
	var kicks: Array[Vector3] = []
	shifts.resize(count)
	shifts.fill(Vector3.ZERO)
	kicks.resize(count)
	kicks.fill(Vector3.ZERO)
	var touching := 0
	for i: int in count:
		for j: int in range(i + 1, count):
			if ghosts[i] == 1 or ghosts[j] == 1:
				continue
			if (isolated_partners[i] >= 0 or isolated_partners[j] >= 0) \
					and (isolated_partners[i] != j or isolated_partners[j] != i):
				continue
			if absf(karts[i].state.transform.origin.y - karts[j].state.transform.origin.y) > HEIGHT_CLEARANCE:
				continue
			if centres[i].distance_to(centres[j]) > reaches[i] + reaches[j]:
				continue
			if not swapped_contacts_until.is_empty() and swapped_contacts_until.has(Vector2i(i, j)):
				continue
			var closest := closest_points(tails[i], heads[i], tails[j], heads[j])
			var gap := closest[1] - closest[0]
			var distance := gap.length()
			var overlap := radii[i] + radii[j] - distance
			if overlap <= SLOP:
				continue
			touching += 1
			pairs.append(Vector2i(i, j))
			var flat_normal := gap / distance if distance > EPSILON else centres[j] - centres[i]
			if flat_normal.length_squared() <= EPSILON:
				# Exactly on top of each other: part them sideways.
				flat_normal = Vector2(karts[i].state.transform.basis.x.x, karts[i].state.transform.basis.x.z)
			flat_normal = flat_normal.normalized()
			var normal := Vector3(flat_normal.x, 0.0, flat_normal.y)
			var total := lightness[i] + lightness[j]
			var closing := (karts[j].state.velocity - karts[i].state.velocity).dot(normal)
			impact_speeds.append(maxf(-closing, 0.0))
			if closing < 0.0:
				var impulse := -(1.0 + BOUNCE) * closing / total
				kicks[i] -= normal * impulse * lightness[i]
				kicks[j] += normal * impulse * lightness[j]
			var push := (overlap - SLOP) / total
			shifts[i] -= normal * push * lightness[i]
			shifts[j] += normal * push * lightness[j]

	for i: int in count:
		if i < driven_elsewhere.size() and driven_elsewhere[i] != 0:
			continue
		if shifts[i] == Vector3.ZERO and kicks[i] == Vector3.ZERO:
			continue
		karts[i].apply_contact(shifts[i].limit_length(MAX_SHIFT), kicks[i])
	return touching


## Closest points between segments [p1, q1] and [p2, q2] (Ericson, Real-Time
## Collision Detection, 5.1.9): [on the first, on the second].
static func closest_points(p1: Vector2, q1: Vector2, p2: Vector2, q2: Vector2) -> PackedVector2Array:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= EPSILON and e <= EPSILON:
		return PackedVector2Array([p1, p2])
	if a <= EPSILON:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= EPSILON:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denominator := a * e - b * b
			if denominator > EPSILON:
				s = clampf((b * f - c * e) / denominator, 0.0, 1.0)
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return PackedVector2Array([p1 + d1 * s, p2 + d2 * t])

class_name BotEffects
extends RefCounted
## Read-only observations of effects, shared by consecutive bots polling the
## same tick. Rebuilt from the live KartStates before any bot uses them.

enum Traffic { INVISIBLE = 1, GIANT = 2, SHRUNK = 4, HIDDEN = INVISIBLE | SHRUNK }

var puppet_victims := PackedInt32Array()
var isolation_partners := PackedInt32Array()
var traffic := PackedByteArray()
var has_traffic_effects: bool
var has_potato: bool
var has_charge: bool


func refresh(karts: Array[Kart]) -> void:
	var count := karts.size()
	puppet_victims.resize(count)
	puppet_victims.fill(-1)
	isolation_partners.resize(count)
	isolation_partners.fill(-1)
	traffic.resize(count)
	traffic.fill(0)
	has_traffic_effects = false
	has_potato = false
	has_charge = false
	for i: int in count:
		var effects := karts[i].state.effects
		if effects.is_empty():
			continue
		var puppet_found := false
		var isolation_found := false
		for running: RunningEffect in effects:
			if running.kind == RunningEffect.Kind.CHARGE:
				has_charge = true
			if running.kind != RunningEffect.Kind.LASTING:
				continue
			var effect := running.effect
			if effect is HotPotatoEffect:
				has_potato = true
			elif effect is InvisibilityEffect:
				traffic[i] |= Traffic.INVISIBLE
				has_traffic_effects = true
			elif effect is ShrinkEffect:
				traffic[i] |= Traffic.SHRUNK
				has_traffic_effects = true
			elif effect is GiantEffect:
				traffic[i] |= Traffic.GIANT
				has_traffic_effects = true
			elif effect is PuppetEffect and not puppet_found:
				puppet_found = true
				var master := running.source
				if master >= 0 and master < count and puppet_victims[master] < 0:
					puppet_victims[master] = i
			elif effect is IsolationEffect and not isolation_found:
				isolation_found = true
				isolation_partners[i] = running.count % IsolationEffect.PARTNER_STRIDE
				has_traffic_effects = true

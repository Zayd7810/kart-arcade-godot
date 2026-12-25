class_name JoinRoster
extends RefCounted
## Who plays on this PC (docs §4.5): player 1 always has the keyboard, and
## each gamepad joins by pressing A, up to 4 players. The first gamepad to
## join goes to player 1, with the keyboard, so that four gamepads make four
## players; Y on that gamepad then gives it a player of its own, for a
## keyboard against gamepad race. B leaves.
## Only the devices are kept here; sources() turns them into input sources.

const NO_PAD: int = -1

## Gamepad device of each player, in player order; only player 1 may have
## NO_PAD (keyboard alone).
var pads: Array[int] = [NO_PAD]


func player_count() -> int:
	return pads.size()


func is_full() -> bool:
	return pads.size() >= PlayerSlot.MAX_LOCAL_PLAYERS


## Player number (1 to 4) of `device`, 0 when it has not joined.
func player_of(device: int) -> int:
	return pads.find(device) + 1


## A pressed on `device`: it joins player 1 if player 1 has no gamepad yet,
## otherwise as a new player. True when something changed.
func press_join(device: int) -> bool:
	if player_of(device) > 0:
		return false
	if pads[0] == NO_PAD:
		pads[0] = device
		return true
	if is_full():
		return false
	pads.append(device)
	return true


## Y pressed on `device`: player 1's gamepad leaves the keyboard for a
## player of its own. True when something changed.
func press_split(device: int) -> bool:
	if pads[0] != device or is_full():
		return false
	pads[0] = NO_PAD
	pads.append(device)
	return true


## B pressed on `device` (or the gamepad unplugged): it leaves; the players
## after it move up one place. Player 1 stays, keyboard alone.
func press_leave(device: int) -> bool:
	var player := player_of(device)
	if player == 0:
		return false
	if player == 1:
		pads[0] = NO_PAD
	else:
		pads.remove_at(player - 1)
	return true


## What drives each player, in player order. With no gamepad joined at all,
## player 1 listens to every gamepad, as when playing alone (no need to
## join first).
func sources() -> Array[InputSource]:
	var result: Array[InputSource] = []
	for player: int in pads.size():
		var pad := pads[player]
		if player == 0:
			var devices: Array[InputSource] = [KeyboardInputSource.new()]
			if pad != NO_PAD:
				devices.append(GamepadInputSource.new(pad))
			elif pads.size() == 1:
				devices.append(GamepadInputSource.new(GamepadInputSource.ANY_DEVICE))
			result.append(CombinedInputSource.new(devices))
		else:
			result.append(GamepadInputSource.new(pad))
	return result


## What player `player` (1 to 4) plays with, in words.
func describe(player: int) -> String:
	if player > pads.size():
		return ""
	var pad := pads[player - 1]
	if player == 1:
		if pad != NO_PAD:
			return "Clavier et manette %d" % (pad + 1)
		return "Clavier" if pads.size() > 1 else "Clavier (et toute manette)"
	return "Manette %d" % (pad + 1)

extends SceneTree
## Fingerprints of reference races (docs §4.3), to prove that a change meant
## to leave races alone (a rework of the code) does: run it before the
## change to save them, then after it to compare. Bots only, no window: the
## full races of the tests, with items and without, both presets, both kinds
## of boxes, 8 and 12 karts, on the grey circuit and on the limits circuit
## (since 01/11: files saved before hold six lines and no longer compare).
##   godot --headless --path game --script res://tools/empreinte_courses.gd -- [<file>]
## Without <file>: prints them. With a <file> that does not exist yet: saves
## them there. With one that exists: compares, exit code 1 if a race differs.
## Like a replay, it only holds on the same machine.
## Pass --visee-devant-seulement to keep bots from aiming items behind.
## Pass --aspiration to measure the reference races with slipstream turned on.

const Fingerprint := preload("res://core/race_fingerprint.gd")


func _initialize() -> void:
	_run()


func _run() -> void:
	var options := Fingerprint.parse_args(OS.get_cmdline_user_args(), false)
	if not options.error.is_empty():
		push_error(options.error)
		quit(1)
		return
	var runner := Fingerprint.new()
	var code: int = await runner.run_and_apply(root, self, options)
	quit(code)

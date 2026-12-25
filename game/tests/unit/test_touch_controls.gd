extends GutTest
## On-screen touch buttons (variant A) and the input they produce.

const Pad := TouchControls.Pad
const HINT_SETTINGS := "user://test_visee_tactile.cfg"

var _controls: TouchControls


func before_each() -> void:
	# Spans the whole screen; positions below come from pad_center().
	_controls = TouchControls.new()
	_controls.race_settings_path = HINT_SETTINGS
	add_child_autofree(_controls)


func after_each() -> void:
	if FileAccess.file_exists(HINT_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HINT_SETTINGS))


func _touch(index: int, pad: Pad, pressed: bool = true, offset: Vector2 = Vector2.ZERO) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _controls.pad_center(pad) + offset
	event.pressed = pressed
	_controls._input(event)


func _drag(index: int, pad: Pad, offset: Vector2 = Vector2.ZERO) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _controls.pad_center(pad) + offset
	_controls._input(event)


## Found on the phone (27/10): the overlay kept a zero size and drew every
## button off screen, while the tests above still passed.
func test_the_buttons_cover_the_screen_and_sit_inside_it() -> void:
	var screen := _controls.get_viewport_rect()
	assert_eq(_controls.size, screen.size, "the overlay spans the whole screen")
	var outside: Array[String] = []
	for pad: Pad in [Pad.LEFT, Pad.RIGHT, Pad.BRAKE, Pad.DRIFT, Pad.ITEM, Pad.ULTI, Pad.SETTINGS, Pad.RESTART]:
		if not screen.has_point(_controls.pad_center(pad)):
			outside.append(Pad.keys()[pad])
	assert_eq(outside, [] as Array[String], "buttons off screen")


func test_two_thumbs_hold_two_buttons() -> void:
	_touch(0, Pad.LEFT)
	_touch(1, Pad.DRIFT)
	assert_true(_controls.is_held(Pad.LEFT))
	assert_true(_controls.is_held(Pad.DRIFT))
	_touch(1, Pad.DRIFT, false)
	assert_false(_controls.is_held(Pad.DRIFT), "lifting a thumb releases its button")
	assert_true(_controls.is_held(Pad.LEFT), "the other stays held")


func test_a_thumb_slides_from_left_to_right() -> void:
	_touch(0, Pad.LEFT)
	_drag(0, Pad.RIGHT)
	assert_false(_controls.is_held(Pad.LEFT))
	assert_true(_controls.is_held(Pad.RIGHT))


func test_a_touch_near_a_button_still_counts_but_far_away_does_not() -> void:
	var near := _controls.pad_center(Pad.BRAKE) + Vector2(TouchControls.RADIUS * 1.1, 0.0)
	assert_eq(_controls.pad_at(near), Pad.BRAKE, "thumbs are imprecise")
	assert_eq(_controls.pad_at(Vector2(640.0, 300.0)), -1, "the middle of the screen is free")


func test_corner_buttons_ask_for_settings_and_restart() -> void:
	watch_signals(_controls)
	_touch(0, Pad.SETTINGS)
	_touch(1, Pad.RESTART)
	assert_signal_emitted(_controls, "settings_requested")
	assert_signal_emitted(_controls, "restart_requested")
	assert_false(_controls.is_held(Pad.SETTINGS), "they are not held like driving buttons")


func test_driving_buttons_stand_down_while_the_menu_is_open() -> void:
	_touch(0, Pad.LEFT)
	_controls.blocked = true
	assert_false(_controls.is_held(Pad.LEFT), "opening the menu lets go")
	_touch(1, Pad.DRIFT)
	assert_false(_controls.is_held(Pad.DRIFT), "touching a slider over a button drives nothing")
	watch_signals(_controls)
	_touch(2, Pad.SETTINGS)
	assert_signal_emitted(_controls, "settings_requested", "the menu can still be closed")


func test_touch_source_accelerates_by_itself() -> void:
	var source := TouchInputSource.new(_controls)
	var idle := source.poll(0)
	assert_eq(idle.throttle, 1.0, "nothing touched: full throttle")
	assert_eq(idle.steer, 0.0)
	_touch(0, Pad.RIGHT)
	_touch(1, Pad.DRIFT)
	var turning := source.poll(1)
	assert_eq(turning.steer, 1.0)
	assert_true(turning.drift)
	_touch(2, Pad.BRAKE)
	var braking := source.poll(2)
	assert_eq(braking.throttle, 0.0, "the brake cuts the throttle")
	assert_eq(braking.brake, 1.0)
	_controls.visible = false
	assert_true(source.poll(3).is_neutral(), "hidden buttons drive nothing")


func test_the_item_button_uses_the_item_and_stays_clear_of_the_others() -> void:
	var source := TouchInputSource.new(_controls)
	assert_false(source.poll(0).use_item)
	_touch(0, Pad.ITEM)
	var using := source.poll(1)
	assert_true(using.use_item)
	assert_false(using.drift, "only the item")
	assert_eq(using.brake, 0.0)
	for pad: Pad in [Pad.BRAKE, Pad.DRIFT]:
		assert_gt(_controls.pad_center(Pad.ITEM).distance_to(_controls.pad_center(pad)),
				TouchControls.RADIUS * TouchControls.SLACK * 2.0, "no touch near one button can reach the other")


func test_the_ulti_button_uses_the_ulti_and_stays_clear_of_the_others() -> void:
	var source := TouchInputSource.new(_controls)
	assert_false(source.poll(0).use_ability)
	_touch(0, Pad.ULTI)
	var using := source.poll(1)
	assert_true(using.use_ability)
	assert_false(using.use_item, "only the ulti")
	assert_false(using.drift)
	for pad: Pad in [Pad.BRAKE, Pad.DRIFT, Pad.ITEM, Pad.SETTINGS]:
		assert_gt(_controls.pad_center(Pad.ULTI).distance_to(_controls.pad_center(pad)),
				TouchControls.RADIUS * TouchControls.SLACK * 2.0, "no touch near one button can reach the other")


func test_swiping_down_past_the_threshold_sends_one_rear_press() -> void:
	_controls.item_can_aim_back = true
	var source := TouchInputSource.new(_controls)
	var swipe := Vector2(0.0, _controls.item_swipe_threshold() * 1.1)
	_touch(0, Pad.LEFT)
	_touch(1, Pad.ITEM)
	assert_false(source.poll(0).use_item, "waits to distinguish tap from swipe")
	_drag(1, Pad.ITEM, swipe)
	_touch(1, Pad.ITEM, false, swipe)
	var firing := source.poll(1)
	assert_true(firing.use_item)
	assert_true(firing.aim_item_back)
	assert_eq(firing.steer, -1.0, "the other thumb still steers")
	assert_false(source.poll(2).use_item, "one use only")


func test_small_swipe_fires_forward_even_with_the_brake_held() -> void:
	_controls.item_can_aim_back = true
	var source := TouchInputSource.new(_controls)
	var swipe := Vector2(0.0, _controls.item_swipe_threshold() * 0.9)
	_touch(0, Pad.BRAKE)
	_touch(1, Pad.ITEM)
	_drag(1, Pad.ITEM, swipe)
	_touch(1, Pad.ITEM, false, swipe)
	_touch(1, Pad.ITEM)
	_touch(1, Pad.ITEM, false)
	var firing := source.poll(0)
	assert_true(firing.use_item)
	assert_false(firing.aim_item_back)
	assert_eq(firing.brake, 1.0)
	assert_false(source.poll(1).use_item, "fast gestures leave a released tick")
	assert_true(source.poll(2).use_item, "the next tap still registers")


func test_opening_the_menu_cancels_an_item_swipe() -> void:
	_controls.item_can_aim_back = true
	_touch(0, Pad.ITEM)
	_controls.blocked = true
	_touch(0, Pad.ITEM, false)
	_controls.blocked = false
	assert_false(TouchInputSource.new(_controls).poll(0).use_item)

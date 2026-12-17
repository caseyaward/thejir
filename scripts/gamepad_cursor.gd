class_name GamepadCursor
extends CanvasLayer
## A second, on-screen cursor driven by a gamepad, for player 2.
##
## Left stick (or d-pad) moves it, A clicks (same as a left mouse click),
## B right-clicks, LB/RB scroll like the mouse wheel (nudges Power on a card).
## Clicks are sent to Godot as mouse events tagged with VIRTUAL_DEVICE, so the
## game can tell them apart from the real mouse.

const VIRTUAL_DEVICE := 77
const SPEED := 1500.0         # canvas pixels per second at full stick
const DPAD_SPEED := 600.0
const DEADZONE := 0.18
const COLOR := Color("4dc3ff")

var pos := Vector2(1330, 400)  # canvas coordinates (2660 x 1470 table space)
var active := false
var _arrow: Control
var _held := false


func _ready() -> void:
	layer = 100
	_arrow = Control.new()
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	add_child(_arrow)
	set_active(false)


func set_active(on: bool) -> void:
	active = on
	_arrow.visible = on
	set_process(on)
	set_process_input(on)


func pad_connected() -> bool:
	return not Input.get_connected_joypads().is_empty()


func _process(delta: float) -> void:
	var v := Vector2.ZERO
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		pads = [0]
	for d in pads:
		var s := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
		if s.length() > DEADZONE:
			v += s * (s.length() - DEADZONE) / (1.0 - DEADZONE) * SPEED
		var dp := Vector2(
			int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_RIGHT)) - int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_LEFT)),
			int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_DOWN)) - int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_UP)))
		v += dp * DPAD_SPEED
	if v != Vector2.ZERO:
		move_to(pos + v * delta)


func move_to(p: Vector2) -> void:
	var rel := p - pos
	pos = p.clamp(Vector2.ZERO, Vector2(2659, 1469))
	_arrow.position = pos
	_arrow.queue_redraw()
	var ev := InputEventMouseMotion.new()
	ev.device = VIRTUAL_DEVICE
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.relative = rel
	if _held:
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(ev)


func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton):
		return
	var map := {
		JOY_BUTTON_A: MOUSE_BUTTON_LEFT,
		JOY_BUTTON_B: MOUSE_BUTTON_RIGHT,
		JOY_BUTTON_LEFT_SHOULDER: MOUSE_BUTTON_WHEEL_DOWN,
		JOY_BUTTON_RIGHT_SHOULDER: MOUSE_BUTTON_WHEEL_UP,
	}
	if not map.has(event.button_index):
		return
	get_viewport().set_input_as_handled()
	click(map[event.button_index], event.pressed)


## Sends a mouse button event at the cursor (pressed, then released).
func click(button: int, pressed: bool) -> void:
	if button == MOUSE_BUTTON_LEFT:
		_held = pressed
		_arrow.queue_redraw()
	var ev := InputEventMouseButton.new()
	ev.device = VIRTUAL_DEVICE
	ev.button_index = button
	ev.pressed = pressed
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _to_window(p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * p


func _draw_arrow() -> void:
	# Arrow drawn in canvas space; the layer follows the window's stretch.
	var s := 1.6
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(0, 34), Vector2(9, 26), Vector2(16, 42),
		Vector2(23, 39), Vector2(16, 23), Vector2(28, 23)])
	for i in pts.size():
		pts[i] *= s
	var outline := pts.duplicate()
	outline.append(pts[0])
	_arrow.draw_colored_polygon(pts, COLOR.lightened(0.4) if _held else COLOR)
	_arrow.draw_polyline(outline, Color.BLACK, 3.0)
	var font := ThemeDB.fallback_font
	_arrow.draw_string_outline(font, Vector2(46, 70), "P2", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color.BLACK)
	_arrow.draw_string(font, Vector2(46, 70), "P2", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, COLOR)

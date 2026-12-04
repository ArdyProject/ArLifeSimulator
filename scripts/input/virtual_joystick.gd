extends Control
class_name VirtualJoystick

signal joystick_changed(direction: Vector2)

@export var max_radius: float = 64.0
@export var knob_radius: float = 26.0
@export var deadzone: float = 0.14

var output: Vector2 = Vector2.ZERO

var _touch_index: int = -1
var _mouse_active: bool = false
var _knob_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return

	if event is InputEventScreenTouch:
		var touch_event := event as InputEventScreenTouch
		if touch_event.pressed:
			if _touch_index == -1 and _is_point_inside(touch_event.position):
				_touch_index = touch_event.index
				_update_from_global_pos(touch_event.position)
				get_viewport().set_input_as_handled()
		else:
			if touch_event.index == _touch_index:
				_reset_joystick()
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag_event := event as InputEventScreenDrag
		if drag_event.index == _touch_index:
			_update_from_global_pos(drag_event.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		var mouse_btn := event as InputEventMouseButton
		if mouse_btn.device >= 0 and mouse_btn.button_index == MOUSE_BUTTON_LEFT:
			if mouse_btn.pressed and _touch_index == -1 and _is_point_inside(mouse_btn.position):
				_mouse_active = true
				_update_from_global_pos(mouse_btn.position)
				get_viewport().set_input_as_handled()
			elif not mouse_btn.pressed and _mouse_active:
				_mouse_active = false
				_reset_joystick()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _mouse_active:
		var motion := event as InputEventMouseMotion
		if motion.device >= 0:
			_update_from_global_pos(motion.position)
			get_viewport().set_input_as_handled()


func _is_point_inside(global_pos: Vector2) -> bool:
	return get_global_rect().has_point(global_pos)


func _update_from_global_pos(global_pos: Vector2) -> void:
	var center := get_global_rect().get_center()
	var delta := global_pos - center
	var dist := delta.length()
	if dist > max_radius and dist > 0.0001:
		delta = delta.normalized() * max_radius
	_knob_offset = delta

	var raw := delta / max_radius
	var mag := raw.length()
	if mag < deadzone:
		output = Vector2.ZERO
	else:
		var scaled := (mag - deadzone) / (1.0 - deadzone)
		output = raw.normalized() * clampf(scaled, 0.0, 1.0)

	joystick_changed.emit(output)
	queue_redraw()


func reset_state() -> void:
	_reset_joystick()


func _reset_joystick() -> void:
	_touch_index = -1
	_mouse_active = false
	_knob_offset = Vector2.ZERO
	output = Vector2.ZERO
	joystick_changed.emit(Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var base_fill := Color(0.08, 0.10, 0.13, 0.34)
	var base_ring := Color(1.0, 1.0, 1.0, 0.28)
	var knob_fill := Color(0.96, 0.97, 0.98, 0.62 if _touch_index != -1 or _mouse_active else 0.42)
	var knob_ring := Color(1.0, 1.0, 1.0, 0.45)

	draw_circle(center, max_radius, base_fill)
	draw_arc(center, max_radius, 0.0, TAU, 40, base_ring, 2.0, true)
	draw_circle(center + _knob_offset, knob_radius, knob_fill)
	draw_arc(center + _knob_offset, knob_radius, 0.0, TAU, 28, knob_ring, 1.5, true)

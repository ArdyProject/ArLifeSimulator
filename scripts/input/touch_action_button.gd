extends Control
class_name TouchActionButton

signal action_down
signal action_up

@export var label_text: String = "ACTION"
@export var is_toggle: bool = false
@export var base_color: Color = Color(0.08, 0.10, 0.13, 0.42)
@export var active_color: Color = Color(0.20, 0.46, 0.72, 0.72)
@export var border_color: Color = Color(1.0, 1.0, 1.0, 0.34)
@export var corner_radius: float = 18.0

var is_active: bool = false

var _touch_index: int = -1
var _mouse_pressed: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _touch_index == -1 and get_global_rect().has_point(touch.position):
				_touch_index = touch.index
				_handle_press()
				get_viewport().set_input_as_handled()
		else:
			if touch.index == _touch_index:
				_touch_index = -1
				_handle_release()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		var mb := event as InputEventMouseButton
		if mb.device >= 0 and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _touch_index == -1 and get_global_rect().has_point(mb.position):
				_mouse_pressed = true
				_handle_press()
				get_viewport().set_input_as_handled()
			elif not mb.pressed and _mouse_pressed:
				_mouse_pressed = false
				_handle_release()
				get_viewport().set_input_as_handled()


func _handle_press() -> void:
	if is_toggle:
		is_active = not is_active
		if is_active:
			action_down.emit()
		else:
			action_up.emit()
	else:
		is_active = true
		action_down.emit()
	queue_redraw()


func _handle_release() -> void:
	if not is_toggle:
		is_active = false
		action_up.emit()
		queue_redraw()


func reset_state() -> void:
	_touch_index = -1
	_mouse_pressed = false
	if is_active:
		is_active = false
		action_up.emit()
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var style := StyleBoxFlat.new()
	style.bg_color = active_color if is_active else base_color
	style.border_color = border_color
	style.set_border_width_all(2)
	style.set_corner_radius_all(int(corner_radius))
	style.draw(get_canvas_item(), rect)

	var font := ThemeDB.fallback_font
	var font_size := 16
	var text_size := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var text_pos := Vector2(
		(size.x - text_size.x) * 0.5,
		(size.y + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	draw_string(font, text_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.96, 0.97, 0.99, 0.95))

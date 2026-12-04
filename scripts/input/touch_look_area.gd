extends Control
class_name TouchLookArea

signal look_delta(delta: Vector2)

var _touch_index: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reset_state() -> void:
	_touch_index = -1


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return

	if event is InputEventScreenTouch:
		var touch_event := event as InputEventScreenTouch
		if touch_event.pressed:
			if _touch_index == -1 and get_global_rect().has_point(touch_event.position):
				_touch_index = touch_event.index
				get_viewport().set_input_as_handled()
		else:
			if touch_event.index == _touch_index:
				_touch_index = -1
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag_event := event as InputEventScreenDrag
		if drag_event.index == _touch_index:
			look_delta.emit(drag_event.relative)
			get_viewport().set_input_as_handled()

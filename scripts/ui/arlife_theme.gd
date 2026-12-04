extends RefCounted
class_name ArLifeTheme


static func get_skin_palette(skin_id: String) -> Dictionary:
	match skin_id:
		"crimson":
			return {"label": "Crimson", "jacket": Color(0.86, 0.15, 0.15), "accent": Color(0.98, 0.75, 0.14)}
		"tactical":
			return {"label": "Tactical", "jacket": Color(0.09, 0.64, 0.29), "accent": Color(0.80, 0.84, 0.88)}
		"hazard":
			return {"label": "Hazard", "jacket": Color(0.85, 0.47, 0.02), "accent": Color(0.06, 0.09, 0.16)}
		"stealth":
			return {"label": "Stealth", "jacket": Color(0.20, 0.25, 0.33), "accent": Color(0.22, 0.74, 0.97)}
		_:
			return {"label": "Cobalt", "jacket": Color(0.15, 0.39, 0.92), "accent": Color(0.94, 0.27, 0.27)}


static func create_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 17

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.06, 0.09, 0.16, 0.96)
	panel_sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(16)
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.12, 0.16, 0.24, 1.0)
	btn_normal.border_color = Color(1.0, 1.0, 1.0, 0.14)
	btn_normal.set_border_width_all(1)
	btn_normal.set_corner_radius_all(10)
	btn_normal.content_margin_left = 14
	btn_normal.content_margin_right = 14
	btn_normal.content_margin_top = 8
	btn_normal.content_margin_bottom = 8

	var btn_hover := StyleBoxFlat.new()
	btn_hover.bg_color = Color(0.18, 0.24, 0.35, 1.0)
	btn_hover.border_color = Color(0.38, 0.65, 0.98, 0.55)
	btn_hover.set_border_width_all(1)
	btn_hover.set_corner_radius_all(10)
	btn_hover.content_margin_left = 14
	btn_hover.content_margin_right = 14
	btn_hover.content_margin_top = 8
	btn_hover.content_margin_bottom = 8

	var btn_pressed := StyleBoxFlat.new()
	btn_pressed.bg_color = Color(0.15, 0.39, 0.92, 1.0)
	btn_pressed.set_corner_radius_all(10)
	btn_pressed.content_margin_left = 14
	btn_pressed.content_margin_right = 14
	btn_pressed.content_margin_top = 8
	btn_pressed.content_margin_bottom = 8

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("focus", "Button", btn_hover)
	t.set_color("font_color", "Button", Color(0.96, 0.98, 1.0, 1.0))
	t.set_color("font_hover_color", "Button", Color(1.0, 1.0, 1.0, 1.0))

	var input_sb := StyleBoxFlat.new()
	input_sb.bg_color = Color(0.04, 0.06, 0.12, 1.0)
	input_sb.border_color = Color(1.0, 1.0, 1.0, 0.20)
	input_sb.set_border_width_all(1)
	input_sb.set_corner_radius_all(10)
	input_sb.content_margin_left = 12
	input_sb.content_margin_right = 12
	t.set_stylebox("normal", "LineEdit", input_sb)
	t.set_color("font_color", "LineEdit", Color(0.97, 0.98, 1.0, 1.0))

	var prog_bg := StyleBoxFlat.new()
	prog_bg.bg_color = Color(0.11, 0.15, 0.22, 1.0)
	prog_bg.set_corner_radius_all(6)
	var prog_fill := StyleBoxFlat.new()
	prog_fill.bg_color = Color(0.86, 0.15, 0.15, 1.0)
	prog_fill.set_corner_radius_all(6)
	t.set_stylebox("background", "ProgressBar", prog_bg)
	t.set_stylebox("fill", "ProgressBar", prog_fill)

	t.set_color("font_color", "Label", Color(0.95, 0.97, 1.0, 1.0))
	return t

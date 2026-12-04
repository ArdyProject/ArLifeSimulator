extends CanvasLayer
class_name MobileHUD

signal sensitivity_changed(value: float)
signal fps_toggled(enabled: bool)
signal invert_y_toggled(enabled: bool)
signal audio_prefs_changed(muted: bool, volume: float)
signal settings_opened(is_open: bool)
signal start_game_requested(player_name: String, npc_count: int, initial_monsters: int)
signal room_config_changed(npc_count: int, initial_monsters: int)
signal skin_changed(skin_id: String)
signal player_name_edited(player_name: String)
signal bluetooth_scan_requested
signal room_create_requested
signal room_join_ip_requested(ip: String, code: String)
signal room_ready_toggled
signal room_start_mabar_requested
signal room_leave_requested
signal respawn_requested
signal back_to_lobby_requested
signal loading_finished
signal shoot_changed(active: bool)
signal spectate_requested
signal rematch_requested
signal rematch_responded(accepted: bool)
signal return_lobby_together_requested

const SKIN_ORDER: Array[String] = ["cobalt", "crimson", "tactical", "hazard", "stealth"]
const PLAYER_AVATAR_SCENE: PackedScene = preload("res://assets/models/player_avatar.glb")

@onready var joystick: VirtualJoystick = $ControlsRoot/VirtualJoystick
@onready var touch_look_area: TouchLookArea = $ControlsRoot/TouchLookArea
@onready var sprint_button: TouchActionButton = $ControlsRoot/ActionButtons/SprintButton
@onready var jump_button: TouchActionButton = $ControlsRoot/ActionButtons/JumpButton
@onready var settings_button: TouchActionButton = $TopBar/SettingsButton
@onready var fps_label: Label = $TopBar/FPSLabel
@onready var countdown_banner: PanelContainer = $TopBar/CountdownBanner
@onready var countdown_label: Label = $TopBar/CountdownBanner/Label
@onready var danger_banner: PanelContainer = $TopBar/DangerBanner
@onready var danger_label: Label = $TopBar/DangerBanner/Label
@onready var crosshair: Control = $Crosshair
@onready var settings_panel: PanelContainer = $SettingsOverlay
@onready var sensitivity_slider: HSlider = $SettingsOverlay/Margin/VBox/SensitivityRow/SensitivitySlider
@onready var sensitivity_value_label: Label = $SettingsOverlay/Margin/VBox/SensitivityRow/SensitivityValue
@onready var fps_checkbox: CheckButton = $SettingsOverlay/Margin/VBox/FPSToggle
@onready var invert_y_checkbox: CheckButton = $SettingsOverlay/Margin/VBox/InvertYToggle
@onready var resume_button: Button = $SettingsOverlay/Margin/VBox/ResumeButton
@onready var game_over_overlay: PanelContainer = $GameOverOverlay
@onready var game_over_desc: Label = $GameOverOverlay/Margin/VBox/Desc
@onready var respawn_button: Button = $GameOverOverlay/Margin/VBox/RespawnButton

var _ui_theme: Theme
var _player: PlayerController = null
var _fps_timer: float = 0.0
var _show_fps: bool = false
var _is_playing: bool = false

var _wave_status_label: Label
var _home_top_btn: Button
var _mute_toggle: CheckButton
var _volume_slider: HSlider

var _loading_overlay: ColorRect
var _loading_bar: ProgressBar
var _loading_pct_label: Label
var _loading_elapsed: float = 0.0
var _loading_done: bool = false

var _lobby_overlay: ColorRect
var _name_input: LineEdit
var _npc_val_label: Label
var _monster_val_label: Label
var _lobby_record_label: Label
var _lobby_mute_btn: Button

var _active_tab: int = 0
var _tab_buttons: Array[Button] = []
var _glb_stage_panel: PanelContainer
var _glb_stage_title: Label
var _skin_picker_row: HBoxContainer
var _skin_buttons: Dictionary = {}
var _tab_main_right: VBoxContainer
var _tab_bt_body: VBoxContainer
var _tab_room_right: VBoxContainer

var _preview_viewport: SubViewport
var _preview_camera: Camera3D
var _preview_turntable: Node3D
var _preview_local_avatar: Node3D
var _preview_peer_avatar: Node3D
var _preview_dragging: bool = false

var _bt_status_lbl: Label
var _bt_devices_box: VBoxContainer
var _bt_rooms_box: VBoxContainer
var _bt_ip_input: LineEdit

var _room_code_lbl: Label
var _room_status_lbl: Label
var _room_slot1_lbl: Label
var _room_slot2_lbl: Label
var _room_ready_btn: Button
var _room_start_btn: Button
var _room_leave_btn: Button

var _leaderboard_overlay: ColorRect
var _leaderboard_rows_box: VBoxContainer

var _game_over_rank_label: Label
var _game_over_title_label: Label
var _game_over_home_btn: Button
var _game_over_lb_btn: Button
var _game_over_btn_row: HBoxContainer
var _spectate_btn: Button
var _rematch_btn: Button
var _return_lobby_btn: Button

var _shoot_button: TouchActionButton
var _radar_panel: PanelContainer
var _radar_canvas: RadarCanvas
var _radar_friend_lbl: Label
var _radar_monster_lbl: Label

var _spectate_banner: PanelContainer
var _spectate_label: Label

var _rematch_overlay: ColorRect
var _rematch_title_lbl: Label
var _rematch_desc_lbl: Label
var _rematch_btn_row: HBoxContainer
var _rematch_wait_cancel_btn: Button

var _countdown_overlay: ColorRect
var _countdown_num_lbl: Label

var _room_validation_lbl: Label

var _npc_count: int = 10
var _initial_monsters: int = 10
var _audio_muted: bool = false
var _audio_volume: float = 0.75
var _player_name: String = "Player"
var _skin_id: String = "cobalt"
var _mabar_state: Dictionary = {}
var _is_mabar_match: bool = false
var _is_spectating: bool = false


class RadarCanvas extends Control:
	const MAP_HALF_SPAN := 44.0
	var local_pos: Vector2 = Vector2.ZERO
	var local_yaw: float = 0.0
	var has_friend: bool = false
	var friend_pos: Vector2 = Vector2.ZERO
	var friend_alive: bool = false
	var monsters: Array[Vector2] = []

	func _to_map(wx: float, wz: float) -> Vector2:
		var half := size.x * 0.5
		var span := maxf(8.0, half - 8.0)
		var cx := clampf(wx, -MAP_HALF_SPAN, MAP_HALF_SPAN) / MAP_HALF_SPAN
		var cz := clampf(wz, -MAP_HALF_SPAN, MAP_HALF_SPAN) / MAP_HALF_SPAN
		return Vector2(half + cx * span, half + cz * span)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := w * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.055, 0.10, 1.0))
		draw_rect(Rect2(0.0, c - 6.0, w, 12.0), Color(0.12, 0.16, 0.23, 1.0))
		draw_rect(Rect2(c - 6.0, 0.0, 12.0, h), Color(0.12, 0.16, 0.23, 1.0))
		draw_line(Vector2(0.0, c), Vector2(w, c), Color(0.20, 0.25, 0.33, 1.0), 1.0)
		draw_line(Vector2(c, 0.0), Vector2(c, h), Color(0.20, 0.25, 0.33, 1.0), 1.0)
		draw_rect(Rect2(3.0, 3.0, w - 6.0, h - 6.0), Color(0.58, 0.64, 0.72, 0.25), false, 1.0)

		for m in monsters:
			draw_circle(_to_map(m.x, m.y), 2.8, Color(0.94, 0.27, 0.27, 0.92))

		if has_friend:
			var fp := _to_map(friend_pos.x, friend_pos.y)
			var halo_col := Color(0.06, 0.72, 0.50, 0.28) if friend_alive else Color(0.97, 0.44, 0.44, 0.25)
			var dot_col := Color(0.20, 0.83, 0.60, 1.0) if friend_alive else Color(0.97, 0.44, 0.44, 1.0)
			draw_circle(fp, 6.2, halo_col)
			draw_circle(fp, 4.0, Color.WHITE)
			draw_circle(fp, 3.0, dot_col)

		var lp := _to_map(local_pos.x, local_pos.y)
		var rot := -local_yaw
		var pts := PackedVector2Array([
			lp + Vector2(0.0, -5.8).rotated(rot),
			lp + Vector2(4.2, 4.4).rotated(rot),
			lp + Vector2(0.0, 2.0).rotated(rot),
			lp + Vector2(-4.2, 4.4).rotated(rot),
		])
		draw_colored_polygon(pts, Color(0.38, 0.65, 0.98, 1.0))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color.WHITE, 1.0)


func _ready() -> void:
	_ui_theme = ArLifeTheme.create_theme()
	settings_panel.theme = _ui_theme
	game_over_overlay.theme = _ui_theme

	settings_panel.visible = false
	game_over_overlay.visible = false
	danger_banner.visible = false
	countdown_banner.visible = false
	fps_label.visible = _show_fps

	joystick.joystick_changed.connect(_on_joystick_changed)
	touch_look_area.look_delta.connect(_on_look_delta)
	sprint_button.action_down.connect(_on_sprint_down)
	sprint_button.action_up.connect(_on_sprint_up)
	jump_button.action_down.connect(_on_jump_pressed)
	settings_button.action_down.connect(func() -> void: set_settings_visible(true))
	resume_button.pressed.connect(func() -> void: set_settings_visible(false))
	respawn_button.pressed.connect(func() -> void: respawn_requested.emit())
	sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	fps_checkbox.toggled.connect(_on_fps_toggled)
	invert_y_checkbox.toggled.connect(_on_invert_y_toggled)

	_augment_gameplay_hud()
	_build_lobby_overlay()
	_build_leaderboard_overlay()
	_build_rematch_and_countdown_overlays()
	_build_loading_overlay()

	# Keep HUD order clean: Controls/TopBar/Crosshair < Lobby < GameOver < Settings < Leaderboard < Rematch < Countdown < Loading
	move_child(_lobby_overlay, crosshair.get_index() + 1)
	move_child(game_over_overlay, _lobby_overlay.get_index() + 1)
	move_child(settings_panel, game_over_overlay.get_index() + 1)
	move_child(_leaderboard_overlay, settings_panel.get_index() + 1)
	move_child(_rematch_overlay, _leaderboard_overlay.get_index() + 1)
	move_child(_countdown_overlay, _rematch_overlay.get_index() + 1)
	move_child(_loading_overlay, _countdown_overlay.get_index() + 1)

	set_gameplay_controls_visible(false)
	show_loading_screen()


func _augment_gameplay_hud() -> void:
	_wave_status_label = Label.new()
	_wave_status_label.position = Vector2(20.0, 44.0)
	_wave_status_label.add_theme_font_size_override("font_size", 15)
	_wave_status_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.95))
	_wave_status_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_wave_status_label.add_theme_constant_override("shadow_offset_x", 1)
	_wave_status_label.add_theme_constant_override("shadow_offset_y", 1)
	_wave_status_label.text = "Wave 1 · 0.0s"
	$TopBar.add_child(_wave_status_label)

	_home_top_btn = Button.new()
	_home_top_btn.text = "Home"
	_home_top_btn.theme = _ui_theme
	_home_top_btn.custom_minimum_size = Vector2(78, 38)
	_home_top_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_home_top_btn.offset_left = -212.0
	_home_top_btn.offset_top = 16.0
	_home_top_btn.offset_right = -132.0
	_home_top_btn.offset_bottom = 54.0
	_home_top_btn.pressed.connect(func() -> void: back_to_lobby_requested.emit())
	$TopBar.add_child(_home_top_btn)

	# Top-left Minimap Radar
	_radar_panel = PanelContainer.new()
	var r_sb := StyleBoxFlat.new()
	r_sb.bg_color = Color(0.06, 0.09, 0.16, 0.78)
	r_sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	r_sb.set_border_width_all(1)
	r_sb.set_corner_radius_all(10)
	_radar_panel.add_theme_stylebox_override("panel", r_sb)
	_radar_panel.position = Vector2(20.0, 70.0)
	_radar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_panel.visible = false
	$TopBar.add_child(_radar_panel)

	var r_pad := MarginContainer.new()
	r_pad.add_theme_constant_override("margin_left", 6)
	r_pad.add_theme_constant_override("margin_top", 6)
	r_pad.add_theme_constant_override("margin_right", 6)
	r_pad.add_theme_constant_override("margin_bottom", 5)
	r_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_panel.add_child(r_pad)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 3)
	r_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r_pad.add_child(r_vbox)

	_radar_canvas = RadarCanvas.new()
	_radar_canvas.custom_minimum_size = Vector2(104.0, 104.0)
	_radar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r_vbox.add_child(_radar_canvas)

	var r_info_row := HBoxContainer.new()
	r_info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_friend_lbl = Label.new()
	_radar_friend_lbl.text = "Solo Radar"
	_radar_friend_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_radar_friend_lbl.add_theme_font_size_override("font_size", 11)
	_radar_friend_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94, 1.0))
	_radar_monster_lbl = Label.new()
	_radar_monster_lbl.text = "0M"
	_radar_monster_lbl.add_theme_font_size_override("font_size", 11)
	_radar_monster_lbl.add_theme_color_override("font_color", Color(0.98, 0.50, 0.50, 1.0))
	r_info_row.add_child(_radar_friend_lbl)
	r_info_row.add_child(_radar_monster_lbl)
	r_vbox.add_child(r_info_row)

	# Long-Range Blaster Shoot Button
	_shoot_button = TouchActionButton.new()
	_shoot_button.label_text = "TEMBAK"
	_shoot_button.base_color = Color(0.56, 0.10, 0.10, 0.68)
	_shoot_button.active_color = Color(0.92, 0.22, 0.14, 0.92)
	_shoot_button.border_color = Color(0.99, 0.65, 0.45, 0.85)
	_shoot_button.corner_radius = 44.0
	_shoot_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_shoot_button.offset_left = -92.0
	_shoot_button.offset_top = 20.0
	_shoot_button.offset_right = 0.0
	_shoot_button.offset_bottom = 112.0
	_shoot_button.action_down.connect(func() -> void: shoot_changed.emit(true))
	_shoot_button.action_up.connect(func() -> void: shoot_changed.emit(false))
	$ControlsRoot/ActionButtons.add_child(_shoot_button)

	# Spectating Friend Bottom Banner
	_spectate_banner = PanelContainer.new()
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = Color(0.03, 0.30, 0.22, 0.86)
	sp_sb.border_color = Color(0.20, 0.83, 0.60, 0.70)
	sp_sb.set_border_width_all(2)
	sp_sb.set_corner_radius_all(14)
	_spectate_banner.add_theme_stylebox_override("panel", sp_sb)
	_spectate_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_spectate_banner.offset_left = -220.0
	_spectate_banner.offset_top = -78.0
	_spectate_banner.offset_right = 220.0
	_spectate_banner.offset_bottom = -26.0
	_spectate_banner.visible = false
	$ControlsRoot.add_child(_spectate_banner)

	var sp_pad := MarginContainer.new()
	sp_pad.add_theme_constant_override("margin_left", 18)
	sp_pad.add_theme_constant_override("margin_top", 10)
	sp_pad.add_theme_constant_override("margin_right", 18)
	sp_pad.add_theme_constant_override("margin_bottom", 10)
	_spectate_banner.add_child(sp_pad)

	_spectate_label = Label.new()
	_spectate_label.text = "Menonton Teman · Bertahan Hidup"
	_spectate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectate_label.add_theme_font_size_override("font_size", 16)
	_spectate_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.92, 1.0))
	sp_pad.add_child(_spectate_label)

	var vbox := $SettingsOverlay/Margin/VBox as VBoxContainer
	_mute_toggle = CheckButton.new()
	_mute_toggle.text = "Matikan Semua Suara (Mute)"
	_mute_toggle.toggled.connect(func(pressed: bool) -> void:
		_audio_muted = pressed
		_sync_audio_ui()
		audio_prefs_changed.emit(_audio_muted, _audio_volume)
	)
	vbox.add_child(_mute_toggle)
	vbox.move_child(_mute_toggle, 4)

	var vol_row := HBoxContainer.new()
	var vol_lbl := Label.new()
	vol_lbl.text = "Volume Audio"
	_volume_slider = HSlider.new()
	_volume_slider.custom_minimum_size = Vector2(120, 0)
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 1.0
	_volume_slider.step = 0.05
	_volume_slider.value = _audio_volume
	_volume_slider.value_changed.connect(func(val: float) -> void:
		_audio_volume = val
		audio_prefs_changed.emit(_audio_muted, _audio_volume)
	)
	vol_row.add_child(vol_lbl)
	vol_row.add_child(_volume_slider)
	vbox.add_child(vol_row)
	vbox.move_child(vol_row, 5)

	var go_vbox := $GameOverOverlay/Margin/VBox as VBoxContainer
	_game_over_title_label = $GameOverOverlay/Margin/VBox/Title as Label
	_game_over_rank_label = Label.new()
	_game_over_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_rank_label.add_theme_font_size_override("font_size", 18)
	_game_over_rank_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.25, 1.0))
	_game_over_rank_label.text = "Peringkat #1"
	go_vbox.add_child(_game_over_rank_label)
	go_vbox.move_child(_game_over_rank_label, 1)

	_spectate_btn = Button.new()
	_spectate_btn.text = "Tonton Teman"
	_spectate_btn.custom_minimum_size = Vector2(0, 50)
	var sp_btn_sb := StyleBoxFlat.new()
	sp_btn_sb.bg_color = Color(0.05, 0.56, 0.40, 1.0)
	sp_btn_sb.set_corner_radius_all(10)
	_spectate_btn.add_theme_stylebox_override("normal", sp_btn_sb)
	_spectate_btn.visible = false
	_spectate_btn.pressed.connect(func() -> void: spectate_requested.emit())
	go_vbox.add_child(_spectate_btn)

	_rematch_btn = Button.new()
	_rematch_btn.text = "Main Lagi (Minta Persetujuan Teman)"
	_rematch_btn.custom_minimum_size = Vector2(0, 50)
	var rm_btn_sb := StyleBoxFlat.new()
	rm_btn_sb.bg_color = Color(0.86, 0.15, 0.15, 1.0)
	rm_btn_sb.set_corner_radius_all(10)
	_rematch_btn.add_theme_stylebox_override("normal", rm_btn_sb)
	_rematch_btn.visible = false
	_rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	go_vbox.add_child(_rematch_btn)

	_return_lobby_btn = Button.new()
	_return_lobby_btn.text = "Kembali ke Lobby Bersama"
	_return_lobby_btn.custom_minimum_size = Vector2(0, 46)
	_return_lobby_btn.visible = false
	_return_lobby_btn.pressed.connect(func() -> void: return_lobby_together_requested.emit())
	go_vbox.add_child(_return_lobby_btn)

	_game_over_btn_row = HBoxContainer.new()
	_game_over_btn_row.add_theme_constant_override("separation", 10)
	_game_over_lb_btn = Button.new()
	_game_over_lb_btn.text = "Leaderboard"
	_game_over_lb_btn.custom_minimum_size = Vector2(0, 46)
	_game_over_lb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_over_lb_btn.pressed.connect(func() -> void: show_leaderboard(true))

	_game_over_home_btn = Button.new()
	_game_over_home_btn.text = "Home Room"
	_game_over_home_btn.custom_minimum_size = Vector2(0, 46)
	_game_over_home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_over_home_btn.pressed.connect(func() -> void: back_to_lobby_requested.emit())

	_game_over_btn_row.add_child(_game_over_lb_btn)
	_game_over_btn_row.add_child(_game_over_home_btn)
	go_vbox.add_child(_game_over_btn_row)


func _build_loading_overlay() -> void:
	_loading_overlay = ColorRect.new()
	_loading_overlay.theme = _ui_theme
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.color = Color(0.035, 0.055, 0.10, 1.0)
	add_child(_loading_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(360, 0)
	vbox.add_theme_constant_override("separation", 12)
	center.add_child(vbox)

	var logo_rect := TextureRect.new()
	logo_rect.custom_minimum_size = Vector2(120, 120)
	logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_rect.texture = load("res://assets/textures/arlife_logo.jpg") as Texture2D
	vbox.add_child(logo_rect)

	var title := Label.new()
	title.text = "ArLife Simulator"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Ardenton City · 3D Survival Sandbox (100% Offline)"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82, 1))
	vbox.add_child(sub)

	_loading_bar = ProgressBar.new()
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 100.0
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size = Vector2(320, 14)
	vbox.add_child(_loading_bar)

	_loading_pct_label = Label.new()
	_loading_pct_label.text = "Memuat Kota & Aset 3D... 0%"
	_loading_pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_pct_label.add_theme_font_size_override("font_size", 13)
	_loading_pct_label.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88, 1))
	vbox.add_child(_loading_pct_label)

	var dev_title := Label.new()
	dev_title.text = "Developer\nARDY LASRO GANDA SIHOMBING"
	dev_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dev_title.add_theme_font_size_override("font_size", 15)
	dev_title.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1))
	vbox.add_child(dev_title)


func _build_lobby_overlay() -> void:
	_lobby_overlay = ColorRect.new()
	_lobby_overlay.theme = _ui_theme
	_lobby_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_overlay.color = Color(0.03, 0.05, 0.10, 0.72)
	_lobby_overlay.visible = false
	add_child(_lobby_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1120, 610)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 16)
	margin.add_child(root_vbox)

	# --- Top Header + Tabs + Utility Buttons ---
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 14)
	root_vbox.add_child(top_bar)

	var brand_row := HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 12)
	var logo := TextureRect.new()
	logo.custom_minimum_size = Vector2(58, 58)
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.texture = load("res://assets/textures/arlife_logo.jpg") as Texture2D
	brand_row.add_child(logo)

	var brand_txt := VBoxContainer.new()
	brand_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	var game_t := Label.new()
	game_t.text = "ArLife Simulator"
	game_t.add_theme_font_size_override("font_size", 24)
	var dev_lbl := Label.new()
	dev_lbl.text = "ARDY LASRO GANDA SIHOMBING · Offline"
	dev_lbl.add_theme_font_size_override("font_size", 12)
	dev_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.92, 1))
	brand_txt.add_child(game_t)
	brand_txt.add_child(dev_lbl)
	brand_row.add_child(brand_txt)
	top_bar.add_child(brand_row)

	var tabs_box := HBoxContainer.new()
	tabs_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_box.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs_box.add_theme_constant_override("separation", 8)
	var tab_titles := ["Karakter & Main", "Bluetooth Mabar", "Room"]
	_tab_buttons.clear()
	for i in tab_titles.size():
		var tb := Button.new()
		tb.text = tab_titles[i]
		tb.custom_minimum_size = Vector2(158, 46)
		tb.add_theme_font_size_override("font_size", 16)
		var tab_idx := i
		tb.pressed.connect(func() -> void: _switch_lobby_tab(tab_idx))
		tabs_box.add_child(tb)
		_tab_buttons.append(tb)
	top_bar.add_child(tabs_box)

	_lobby_mute_btn = Button.new()
	_lobby_mute_btn.text = "Audio Aktif"
	_lobby_mute_btn.custom_minimum_size = Vector2(118, 46)
	_lobby_mute_btn.pressed.connect(func() -> void:
		_audio_muted = not _audio_muted
		_sync_audio_ui()
		audio_prefs_changed.emit(_audio_muted, _audio_volume)
	)
	var lb_btn := Button.new()
	lb_btn.text = "Rekor"
	lb_btn.custom_minimum_size = Vector2(88, 46)
	lb_btn.pressed.connect(func() -> void: show_leaderboard(true))
	var set_btn := Button.new()
	set_btn.text = "Settings"
	set_btn.custom_minimum_size = Vector2(98, 46)
	set_btn.pressed.connect(func() -> void: set_settings_visible(true))
	top_bar.add_child(_lobby_mute_btn)
	top_bar.add_child(lb_btn)
	top_bar.add_child(set_btn)

	# --- Main Content Area ---
	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 22)
	root_vbox.add_child(body_hbox)

	# Persistent Left 3D GLB Avatar Stage (shown on Tab 0 & Tab 2)
	_glb_stage_panel = _make_card_panel()
	_glb_stage_panel.custom_minimum_size = Vector2(390, 0)
	body_hbox.add_child(_glb_stage_panel)
	_build_glb_stage_inside(_glb_stage_panel)

	# Right Column: Tab 0 (Solo/Profile & Wave Config)
	_tab_main_right = VBoxContainer.new()
	_tab_main_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_main_right.add_theme_constant_override("separation", 14)
	body_hbox.add_child(_tab_main_right)
	_build_tab_main_right(_tab_main_right)

	# Tab 1 (Bluetooth Mabar - full width when active)
	_tab_bt_body = VBoxContainer.new()
	_tab_bt_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bt_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_bt_body.add_theme_constant_override("separation", 14)
	_tab_bt_body.visible = false
	body_hbox.add_child(_tab_bt_body)
	_build_tab_bluetooth(_tab_bt_body)

	# Tab 2 Right Column (Room Squad Status & Ready/Start)
	_tab_room_right = VBoxContainer.new()
	_tab_room_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_room_right.add_theme_constant_override("separation", 14)
	_tab_room_right.visible = false
	body_hbox.add_child(_tab_room_right)
	_build_tab_room_right(_tab_room_right)

	_switch_lobby_tab(0)
	_refresh_skin_buttons()


func _make_card_panel(bg: Color = Color(0.04, 0.06, 0.12, 0.95)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _build_glb_stage_inside(container: PanelContainer) -> void:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_bottom", 12)
	container.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	pad.add_child(vbox)

	_glb_stage_title = Label.new()
	_glb_stage_title.text = "Karakter 3D Kamu (.glb)"
	_glb_stage_title.add_theme_font_size_override("font_size", 17)
	_glb_stage_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_glb_stage_title)

	var vp_container := SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vp_container.mouse_filter = Control.MOUSE_FILTER_STOP
	vbox.add_child(vp_container)

	_preview_viewport = SubViewport.new()
	_preview_viewport.own_world_3d = true
	_preview_viewport.world_3d = World3D.new()
	_preview_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vp_container.add_child(_preview_viewport)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.055, 0.085, 0.145, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.90, 1.0, 1.0)
	env.ambient_light_energy = 0.72
	world_env.environment = env
	_preview_viewport.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	key_light.light_energy = 1.25
	_preview_viewport.add_child(key_light)

	_preview_camera = Camera3D.new()
	_preview_camera.position = Vector3(0.0, 1.08, 2.85)
	_preview_camera.look_at_from_position(_preview_camera.position, Vector3(0.0, 0.92, 0.0), Vector3.UP)
	_preview_camera.fov = 42.0
	_preview_camera.current = true
	_preview_viewport.add_child(_preview_camera)

	_preview_turntable = Node3D.new()
	_preview_viewport.add_child(_preview_turntable)

	var ped_mesh := CylinderMesh.new()
	ped_mesh.top_radius = 1.15
	ped_mesh.bottom_radius = 1.25
	ped_mesh.height = 0.10
	var ped_mat := StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.10, 0.14, 0.22, 1.0)
	ped_mat.roughness = 0.75
	var ped := MeshInstance3D.new()
	ped.mesh = ped_mesh
	ped.material_override = ped_mat
	ped.position = Vector3(0.0, -0.05, 0.0)
	_preview_turntable.add_child(ped)

	_preview_local_avatar = PLAYER_AVATAR_SCENE.instantiate() as Node3D
	_preview_turntable.add_child(_preview_local_avatar)

	_preview_peer_avatar = PLAYER_AVATAR_SCENE.instantiate() as Node3D
	_preview_peer_avatar.visible = false
	_preview_turntable.add_child(_preview_peer_avatar)

	vp_container.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_preview_dragging = mb.pressed
		elif event is InputEventMouseMotion and _preview_dragging:
			var mm := event as InputEventMouseMotion
			_preview_turntable.rotation.y += mm.relative.x * 0.014
		elif event is InputEventScreenDrag:
			var sd := event as InputEventScreenDrag
			_preview_turntable.rotation.y += sd.relative.x * 0.014
	)

	var hint := Label.new()
	hint.text = "Geser untuk memutar model .glb (tidak tampak di mode POV)"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.68, 0.76, 0.88, 1))
	vbox.add_child(hint)

	_skin_picker_row = HBoxContainer.new()
	_skin_picker_row.add_theme_constant_override("separation", 6)
	vbox.add_child(_skin_picker_row)

	for sid in SKIN_ORDER:
		var pal := ArLifeTheme.get_skin_palette(sid)
		var btn := Button.new()
		btn.text = str(pal["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_size_override("font_size", 13)
		var chosen := sid
		btn.pressed.connect(func() -> void:
			_skin_id = chosen
			_refresh_skin_buttons()
			_recolor_avatar_model(_preview_local_avatar, _skin_id)
			skin_changed.emit(_skin_id)
		)
		_skin_picker_row.add_child(btn)
		_skin_buttons[sid] = btn


func _build_tab_main_right(col: VBoxContainer) -> void:
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 12)
	var name_lbl := Label.new()
	name_lbl.text = "Nama Pemain"
	name_lbl.custom_minimum_size = Vector2(130, 0)
	name_lbl.add_theme_font_size_override("font_size", 17)
	_name_input = LineEdit.new()
	_name_input.text = _player_name
	_name_input.max_length = 18
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0, 50)
	_name_input.add_theme_font_size_override("font_size", 19)
	_name_input.text_changed.connect(func(txt: String) -> void:
		_player_name = txt
		player_name_edited.emit(txt)
	)
	name_row.add_child(name_lbl)
	name_row.add_child(_name_input)
	col.add_child(name_row)

	# NPC Stepper
	var npc_panel := _make_card_panel()
	var npc_pad := MarginContainer.new()
	npc_pad.add_theme_constant_override("margin_left", 16)
	npc_pad.add_theme_constant_override("margin_top", 12)
	npc_pad.add_theme_constant_override("margin_right", 16)
	npc_pad.add_theme_constant_override("margin_bottom", 12)
	npc_panel.add_child(npc_pad)
	var npc_row := HBoxContainer.new()
	npc_row.add_theme_constant_override("separation", 10)
	var npc_lbl := Label.new()
	npc_lbl.text = "Jumlah NPC Warga (5-20)"
	npc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	npc_lbl.add_theme_font_size_override("font_size", 17)
	var npc_minus := Button.new()
	npc_minus.text = "-"
	npc_minus.custom_minimum_size = Vector2(54, 48)
	_npc_val_label = Label.new()
	_npc_val_label.text = str(_npc_count)
	_npc_val_label.custom_minimum_size = Vector2(46, 0)
	_npc_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_npc_val_label.add_theme_font_size_override("font_size", 22)
	var npc_plus := Button.new()
	npc_plus.text = "+"
	npc_plus.custom_minimum_size = Vector2(54, 48)
	npc_minus.pressed.connect(func() -> void:
		_npc_count = maxi(5, _npc_count - 1)
		_npc_val_label.text = str(_npc_count)
		room_config_changed.emit(_npc_count, _initial_monsters)
	)
	npc_plus.pressed.connect(func() -> void:
		_npc_count = mini(20, _npc_count + 1)
		_npc_val_label.text = str(_npc_count)
		room_config_changed.emit(_npc_count, _initial_monsters)
	)
	npc_row.add_child(npc_lbl)
	npc_row.add_child(npc_minus)
	npc_row.add_child(_npc_val_label)
	npc_row.add_child(npc_plus)
	npc_pad.add_child(npc_row)
	col.add_child(npc_panel)

	# Monster Stepper
	var mon_panel := _make_card_panel()
	var mon_pad := MarginContainer.new()
	mon_pad.add_theme_constant_override("margin_left", 16)
	mon_pad.add_theme_constant_override("margin_top", 12)
	mon_pad.add_theme_constant_override("margin_right", 16)
	mon_pad.add_theme_constant_override("margin_bottom", 12)
	mon_panel.add_child(mon_pad)
	var mon_row := HBoxContainer.new()
	mon_row.add_theme_constant_override("separation", 10)
	var mon_lbl := Label.new()
	mon_lbl.text = "Monster Awal Wave 1 (1-12)"
	mon_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mon_lbl.add_theme_font_size_override("font_size", 17)
	var mon_minus := Button.new()
	mon_minus.text = "-"
	mon_minus.custom_minimum_size = Vector2(54, 48)
	_monster_val_label = Label.new()
	_monster_val_label.text = str(_initial_monsters)
	_monster_val_label.custom_minimum_size = Vector2(46, 0)
	_monster_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_monster_val_label.add_theme_font_size_override("font_size", 22)
	_monster_val_label.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45, 1))
	var mon_plus := Button.new()
	mon_plus.text = "+"
	mon_plus.custom_minimum_size = Vector2(54, 48)
	mon_minus.pressed.connect(func() -> void:
		_initial_monsters = maxi(1, _initial_monsters - 1)
		_monster_val_label.text = str(_initial_monsters)
		room_config_changed.emit(_npc_count, _initial_monsters)
	)
	mon_plus.pressed.connect(func() -> void:
		_initial_monsters = mini(12, _initial_monsters + 1)
		_monster_val_label.text = str(_initial_monsters)
		room_config_changed.emit(_npc_count, _initial_monsters)
	)
	mon_row.add_child(mon_lbl)
	mon_row.add_child(mon_minus)
	mon_row.add_child(_monster_val_label)
	mon_row.add_child(mon_plus)
	mon_pad.add_child(mon_row)
	col.add_child(mon_panel)

	var rules_lbl := Label.new()
	rules_lbl.text = "Aturan Wave: 15s persiapan -> 2:00 monster berburu -> 15s istirahat -> Wave +1 Monster. Warga gugur tidak hidup lagi. Tembak monster ~2s hingga tumbang!"
	rules_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules_lbl.add_theme_font_size_override("font_size", 14)
	rules_lbl.add_theme_color_override("font_color", Color(0.78, 0.83, 0.90, 1))
	col.add_child(rules_lbl)

	_lobby_record_label = Label.new()
	_lobby_record_label.text = "Belum ada catatan skor."
	_lobby_record_label.add_theme_font_size_override("font_size", 16)
	_lobby_record_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.25, 1))
	col.add_child(_lobby_record_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 12)
	var start_btn := Button.new()
	start_btn.text = "MULAI BERMAIN (SOLO)"
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.custom_minimum_size = Vector2(0, 62)
	start_btn.add_theme_font_size_override("font_size", 20)
	var start_normal := StyleBoxFlat.new()
	start_normal.bg_color = Color(0.86, 0.15, 0.15, 1.0)
	start_normal.set_corner_radius_all(12)
	var start_hover := StyleBoxFlat.new()
	start_hover.bg_color = Color(0.94, 0.22, 0.22, 1.0)
	start_hover.set_corner_radius_all(12)
	start_btn.add_theme_stylebox_override("normal", start_normal)
	start_btn.add_theme_stylebox_override("hover", start_hover)
	start_btn.add_theme_stylebox_override("pressed", start_hover)
	start_btn.pressed.connect(func() -> void:
		start_game_requested.emit(_name_input.text, _npc_count, _initial_monsters)
	)
	var mabar_btn := Button.new()
	mabar_btn.text = "Mabar Bluetooth"
	mabar_btn.custom_minimum_size = Vector2(180, 62)
	mabar_btn.add_theme_font_size_override("font_size", 17)
	mabar_btn.pressed.connect(func() -> void: _switch_lobby_tab(1))
	action_row.add_child(start_btn)
	action_row.add_child(mabar_btn)
	col.add_child(action_row)


func _build_tab_bluetooth(col: VBoxContainer) -> void:
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 12)
	var scan_btn := Button.new()
	scan_btn.text = "Pindai Bluetooth / Sekitar"
	scan_btn.custom_minimum_size = Vector2(240, 50)
	scan_btn.pressed.connect(func() -> void: bluetooth_scan_requested.emit())
	var create_btn := Button.new()
	create_btn.text = "+ Buat Room Host"
	create_btn.custom_minimum_size = Vector2(200, 50)
	var host_sb := StyleBoxFlat.new()
	host_sb.bg_color = Color(0.15, 0.39, 0.92, 1.0)
	host_sb.set_corner_radius_all(10)
	create_btn.add_theme_stylebox_override("normal", host_sb)
	create_btn.pressed.connect(func() -> void:
		room_create_requested.emit()
		_switch_lobby_tab(2)
	)
	_bt_status_lbl = Label.new()
	_bt_status_lbl.text = "Aktifkan Bluetooth Tethering (PAN) / Hotspot lalu tekan Pindai."
	_bt_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bt_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bt_status_lbl.add_theme_font_size_override("font_size", 14)
	_bt_status_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96, 1))
	ctrl_row.add_child(scan_btn)
	ctrl_row.add_child(create_btn)
	ctrl_row.add_child(_bt_status_lbl)
	col.add_child(ctrl_row)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	col.add_child(split)

	# Left Panel: Detected Bluetooth Users/Devices
	var dev_card := _make_card_panel()
	dev_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(dev_card)
	var dev_pad := MarginContainer.new()
	dev_pad.add_theme_constant_override("margin_left", 16)
	dev_pad.add_theme_constant_override("margin_top", 14)
	dev_pad.add_theme_constant_override("margin_right", 16)
	dev_pad.add_theme_constant_override("margin_bottom", 14)
	dev_card.add_child(dev_pad)
	var dev_vbox := VBoxContainer.new()
	dev_vbox.add_theme_constant_override("separation", 10)
	dev_pad.add_child(dev_vbox)
	var dev_title := Label.new()
	dev_title.text = "User & Perangkat Terhubung"
	dev_title.add_theme_font_size_override("font_size", 18)
	dev_vbox.add_child(dev_title)
	var dev_scroll := ScrollContainer.new()
	dev_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dev_vbox.add_child(dev_scroll)
	_bt_devices_box = VBoxContainer.new()
	_bt_devices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bt_devices_box.add_theme_constant_override("separation", 8)
	dev_scroll.add_child(_bt_devices_box)

	# Right Panel: Active Rooms + Manual Host IP
	var rm_card := _make_card_panel()
	rm_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(rm_card)
	var rm_pad := MarginContainer.new()
	rm_pad.add_theme_constant_override("margin_left", 16)
	rm_pad.add_theme_constant_override("margin_top", 14)
	rm_pad.add_theme_constant_override("margin_right", 16)
	rm_pad.add_theme_constant_override("margin_bottom", 14)
	rm_card.add_child(rm_pad)
	var rm_vbox := VBoxContainer.new()
	rm_vbox.add_theme_constant_override("separation", 10)
	rm_pad.add_child(rm_vbox)
	var rm_title := Label.new()
	rm_title.text = "Room Tersedia & Gabung IP Bluetooth PAN"
	rm_title.add_theme_font_size_override("font_size", 18)
	rm_vbox.add_child(rm_title)

	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	_bt_ip_input = LineEdit.new()
	_bt_ip_input.text = "192.168.44.1"
	_bt_ip_input.placeholder_text = "IP Host (192.168.44.1)"
	_bt_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bt_ip_input.custom_minimum_size = Vector2(0, 44)
	var join_ip_btn := Button.new()
	join_ip_btn.text = "Gabung IP"
	join_ip_btn.custom_minimum_size = Vector2(120, 44)
	join_ip_btn.pressed.connect(func() -> void:
		room_join_ip_requested.emit(_bt_ip_input.text, "")
		_switch_lobby_tab(2)
	)
	ip_row.add_child(_bt_ip_input)
	ip_row.add_child(join_ip_btn)
	rm_vbox.add_child(ip_row)

	var rm_scroll := ScrollContainer.new()
	rm_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rm_vbox.add_child(rm_scroll)
	_bt_rooms_box = VBoxContainer.new()
	_bt_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bt_rooms_box.add_theme_constant_override("separation", 8)
	rm_scroll.add_child(_bt_rooms_box)


func _build_tab_room_right(col: VBoxContainer) -> void:
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 10)
	_room_code_lbl = Label.new()
	_room_code_lbl.text = "Belum Masuk Room"
	_room_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_lbl.add_theme_font_size_override("font_size", 22)
	_room_leave_btn = Button.new()
	_room_leave_btn.text = "Keluar Room"
	_room_leave_btn.custom_minimum_size = Vector2(138, 46)
	_room_leave_btn.pressed.connect(func() -> void: room_leave_requested.emit())
	head_row.add_child(_room_code_lbl)
	head_row.add_child(_room_leave_btn)
	col.add_child(head_row)

	_room_status_lbl = Label.new()
	_room_status_lbl.text = "Buat Room atau gabung lewat tab Bluetooth Mabar agar berdua muncul di panggung .glb."
	_room_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_status_lbl.add_theme_font_size_override("font_size", 14)
	_room_status_lbl.add_theme_color_override("font_color", Color(0.75, 0.84, 0.96, 1))
	col.add_child(_room_status_lbl)

	var slot1_panel := _make_card_panel()
	var s1_pad := MarginContainer.new()
	s1_pad.add_theme_constant_override("margin_left", 16)
	s1_pad.add_theme_constant_override("margin_top", 14)
	s1_pad.add_theme_constant_override("margin_right", 16)
	s1_pad.add_theme_constant_override("margin_bottom", 14)
	slot1_panel.add_child(s1_pad)
	_room_slot1_lbl = Label.new()
	_room_slot1_lbl.text = "Slot 1 (Kamu): -"
	_room_slot1_lbl.add_theme_font_size_override("font_size", 18)
	s1_pad.add_child(_room_slot1_lbl)
	col.add_child(slot1_panel)

	var slot2_panel := _make_card_panel()
	var s2_pad := MarginContainer.new()
	s2_pad.add_theme_constant_override("margin_left", 16)
	s2_pad.add_theme_constant_override("margin_top", 14)
	s2_pad.add_theme_constant_override("margin_right", 16)
	s2_pad.add_theme_constant_override("margin_bottom", 14)
	slot2_panel.add_child(s2_pad)
	_room_slot2_lbl = Label.new()
	_room_slot2_lbl.text = "Slot 2 (Teman Bluetooth): Menunggu..."
	_room_slot2_lbl.add_theme_font_size_override("font_size", 18)
	s2_pad.add_child(_room_slot2_lbl)
	col.add_child(slot2_panel)

	_room_validation_lbl = Label.new()
	_room_validation_lbl.text = ""
	_room_validation_lbl.visible = false
	_room_validation_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_validation_lbl.add_theme_font_size_override("font_size", 15)
	_room_validation_lbl.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45, 1))
	col.add_child(_room_validation_lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	_room_ready_btn = Button.new()
	_room_ready_btn.text = "Tandai Siap"
	_room_ready_btn.custom_minimum_size = Vector2(180, 60)
	_room_ready_btn.add_theme_font_size_override("font_size", 18)
	_room_ready_btn.pressed.connect(func() -> void: room_ready_toggled.emit())

	_room_start_btn = Button.new()
	_room_start_btn.text = "MULAI MABAR"
	_room_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_start_btn.custom_minimum_size = Vector2(0, 60)
	_room_start_btn.add_theme_font_size_override("font_size", 20)
	var go_sb := StyleBoxFlat.new()
	go_sb.bg_color = Color(0.86, 0.15, 0.15, 1.0)
	go_sb.set_corner_radius_all(12)
	_room_start_btn.add_theme_stylebox_override("normal", go_sb)
	_room_start_btn.pressed.connect(func() -> void: room_start_mabar_requested.emit())

	btn_row.add_child(_room_ready_btn)
	btn_row.add_child(_room_start_btn)
	col.add_child(btn_row)


func _switch_lobby_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	_glb_stage_panel.visible = (tab_idx == 0 or tab_idx == 2)
	_tab_main_right.visible = (tab_idx == 0)
	_tab_bt_body.visible = (tab_idx == 1)
	_tab_room_right.visible = (tab_idx == 2)
	if _skin_picker_row != null:
		_skin_picker_row.visible = (tab_idx == 0)

	for i in _tab_buttons.size():
		var btn := _tab_buttons[i]
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.15, 0.39, 0.92, 1.0) if i == tab_idx else Color(0.11, 0.15, 0.24, 1.0)
		sb.set_corner_radius_all(10)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)

	_sync_preview_stage()


func _refresh_skin_buttons() -> void:
	for sid in SKIN_ORDER:
		var btn := _skin_buttons.get(sid) as Button
		if btn == null:
			continue
		var pal := ArLifeTheme.get_skin_palette(sid)
		var is_sel := (sid == _skin_id)
		var sb := StyleBoxFlat.new()
		var col: Color = pal["jacket"]
		sb.bg_color = col.darkened(0.25) if is_sel else Color(0.10, 0.14, 0.22, 1.0)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.95) if is_sel else col
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(8)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)


func _recolor_avatar_model(node: Node, skin_id: String) -> void:
	if node == null:
		return
	var pal := ArLifeTheme.get_skin_palette(skin_id)
	_recolor_recursive(node, pal["jacket"], pal["accent"])


func _recolor_recursive(node: Node, jacket_col: Color, accent_col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var mname := mat.resource_name
					if mname == "Jacket" or mname == "Accent":
						var dup := mat.duplicate() as BaseMaterial3D
						dup.albedo_color = jacket_col if mname == "Jacket" else accent_col
						mi.set_surface_override_material(s, dup)
	for child in node.get_children():
		_recolor_recursive(child, jacket_col, accent_col)


func _sync_preview_stage() -> void:
	if _preview_local_avatar == null or _preview_peer_avatar == null:
		return
	_recolor_avatar_model(_preview_local_avatar, _skin_id)

	var peer: Dictionary = _mabar_state.get("peer", {})
	var show_duo := (_active_tab == 2 and bool(_mabar_state.get("in_room", false)) and not peer.is_empty())
	if show_duo:
		_glb_stage_title.text = "Squad Mabar (.glb) — 2 Pemain"
		_preview_local_avatar.position = Vector3(-0.56, 0.0, 0.0)
		_preview_local_avatar.rotation.y = 0.24
		_preview_peer_avatar.visible = true
		_preview_peer_avatar.position = Vector3(0.56, 0.0, 0.0)
		_preview_peer_avatar.rotation.y = -0.24
		_recolor_avatar_model(_preview_peer_avatar, str(peer.get("skin", "crimson")))
		_preview_camera.position = Vector3(0.0, 1.12, 3.45)
	else:
		_glb_stage_title.text = "Karakter 3D Kamu (.glb)"
		_preview_local_avatar.position = Vector3.ZERO
		_preview_local_avatar.rotation.y = 0.0
		_preview_peer_avatar.visible = false
		_preview_camera.position = Vector3(0.0, 1.08, 2.85)
	_preview_camera.look_at_from_position(_preview_camera.position, Vector3(0.0, 0.92, 0.0), Vector3.UP)


func update_mabar_state(state: Dictionary) -> void:
	_mabar_state = state.duplicate(true)
	if _bt_status_lbl != null:
		_bt_status_lbl.text = str(state.get("status", ""))

	# Populate detected Bluetooth devices
	if _bt_devices_box != null:
		for c in _bt_devices_box.get_children():
			c.queue_free()
		var devs: Array = state.get("devices", [])
		if devs.is_empty():
			var empty_d := Label.new()
			empty_d.text = "Belum ada user terdeteksi. Pastikan kedua HP saling terhubung Bluetooth PAN / Hotspot."
			empty_d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			empty_d.add_theme_font_size_override("font_size", 14)
			empty_d.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84, 1))
			_bt_devices_box.add_child(empty_d)
		else:
			for d in devs:
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 8)
				var lbl := Label.new()
				lbl.text = str(d.get("name", "Device"))
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lbl.add_theme_font_size_override("font_size", 15)
				var btn := Button.new()
				btn.text = "Gabung"
				btn.custom_minimum_size = Vector2(96, 40)
				var ip_str := str(d.get("ip", ""))
				btn.pressed.connect(func() -> void:
					room_join_ip_requested.emit(ip_str, "")
					_switch_lobby_tab(2)
				)
				row.add_child(lbl)
				row.add_child(btn)
				_bt_devices_box.add_child(row)

	# Populate discovered Rooms
	if _bt_rooms_box != null:
		for c in _bt_rooms_box.get_children():
			c.queue_free()
		var rooms: Array = state.get("rooms", [])
		if rooms.is_empty():
			var empty_r := Label.new()
			empty_r.text = "Belum ada Room aktif terdeteksi di jaringan."
			empty_r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			empty_r.add_theme_font_size_override("font_size", 14)
			empty_r.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84, 1))
			_bt_rooms_box.add_child(empty_r)
		else:
			for r in rooms:
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 8)
				var lbl := Label.new()
				lbl.text = "%s · Host: %s (%dN/%dM)" % [
					str(r.get("code", "ARD")),
					str(r.get("host_name", "Host")),
					int(r.get("npc", 10)),
					int(r.get("mon", 1)),
				]
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lbl.add_theme_font_size_override("font_size", 15)
				var btn := Button.new()
				btn.text = "Masuk Room"
				btn.custom_minimum_size = Vector2(124, 42)
				var r_ip := str(r.get("ip", ""))
				var r_code := str(r.get("code", ""))
				btn.pressed.connect(func() -> void:
					room_join_ip_requested.emit(r_ip, r_code)
					_switch_lobby_tab(2)
				)
				row.add_child(lbl)
				row.add_child(btn)
				_bt_rooms_box.add_child(row)

	# Update Room Tab
	var in_room := bool(state.get("in_room", false))
	var code := str(state.get("room_code", ""))
	var is_host := bool(state.get("is_host", false))
	var local_ready := bool(state.get("local_ready", false))
	var peer: Dictionary = state.get("peer", {})

	if _room_code_lbl != null:
		if in_room:
			_room_code_lbl.text = "Room %s (%s)" % [code, "Host" if is_host else "Tamu"]
		else:
			_room_code_lbl.text = "Belum Masuk Room"
	if _room_status_lbl != null:
		_room_status_lbl.text = str(state.get("status", ""))
	if _room_slot1_lbl != null:
		var pal1 := ArLifeTheme.get_skin_palette(_skin_id)
		_room_slot1_lbl.text = "Slot 1 (Kamu): %s · Skin %s · %s" % [
			_player_name,
			pal1["label"],
			"SIAP" if local_ready else "BELUM SIAP",
		]
	if _room_slot2_lbl != null:
		if peer.is_empty():
			_room_slot2_lbl.text = "Slot 2 (Teman Bluetooth): Menunggu teman masuk Room..."
		else:
			var pskin := ArLifeTheme.get_skin_palette(str(peer.get("skin", "crimson")))
			_room_slot2_lbl.text = "Slot 2 (Teman): %s · Skin %s · %s" % [
				str(peer.get("name", "Teman")),
				pskin["label"],
				"SIAP" if bool(peer.get("ready", false)) else "BELUM SIAP",
			]
	if _room_validation_lbl != null:
		var err_txt := str(state.get("validation_error", ""))
		_room_validation_lbl.text = err_txt
		_room_validation_lbl.visible = not err_txt.is_empty()
	if _room_ready_btn != null:
		_room_ready_btn.disabled = not in_room
		_room_ready_btn.text = "Batal Siap" if local_ready else "Tandai Siap"
	if _room_start_btn != null:
		_room_start_btn.disabled = not in_room
		_room_start_btn.text = "MULAI MABAR" if is_host else "MULAI BERSAMA"
	if _room_leave_btn != null:
		_room_leave_btn.disabled = not in_room

	_sync_preview_stage()


func _build_leaderboard_overlay() -> void:
	_leaderboard_overlay = ColorRect.new()
	_leaderboard_overlay.theme = _ui_theme
	_leaderboard_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_leaderboard_overlay.color = Color(0.01, 0.02, 0.08, 0.78)
	_leaderboard_overlay.visible = false
	add_child(_leaderboard_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_leaderboard_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 490)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Leaderboard Survival"
	title.add_theme_font_size_override("font_size", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 290)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_leaderboard_rows_box = VBoxContainer.new()
	_leaderboard_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leaderboard_rows_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_leaderboard_rows_box)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	var reset_btn := Button.new()
	reset_btn.text = "Reset Skor"
	reset_btn.custom_minimum_size = Vector2(150, 52)
	reset_btn.add_theme_font_size_override("font_size", 17)
	reset_btn.pressed.connect(func() -> void:
		LeaderboardStore.clear_all()
		refresh_leaderboard_entries([])
	)
	var close_btn := Button.new()
	close_btn.text = "Tutup"
	close_btn.custom_minimum_size = Vector2(0, 52)
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(func() -> void: show_leaderboard(false))
	btn_row.add_child(reset_btn)
	btn_row.add_child(close_btn)
	vbox.add_child(btn_row)

	settings_panel.custom_minimum_size = Vector2(560, 0)
	resume_button.custom_minimum_size = Vector2(0, 54)
	resume_button.add_theme_font_size_override("font_size", 18)


func _build_rematch_and_countdown_overlays() -> void:
	_rematch_overlay = ColorRect.new()
	_rematch_overlay.theme = _ui_theme
	_rematch_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rematch_overlay.color = Color(0.01, 0.02, 0.06, 0.80)
	_rematch_overlay.visible = false
	add_child(_rematch_overlay)

	var rm_center := CenterContainer.new()
	rm_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rematch_overlay.add_child(rm_center)

	var rm_panel := PanelContainer.new()
	rm_panel.custom_minimum_size = Vector2(460, 0)
	rm_center.add_child(rm_panel)

	var rm_pad := MarginContainer.new()
	rm_pad.add_theme_constant_override("margin_left", 24)
	rm_pad.add_theme_constant_override("margin_top", 22)
	rm_pad.add_theme_constant_override("margin_right", 24)
	rm_pad.add_theme_constant_override("margin_bottom", 22)
	rm_panel.add_child(rm_pad)

	var rm_vbox := VBoxContainer.new()
	rm_vbox.add_theme_constant_override("separation", 14)
	rm_pad.add_child(rm_vbox)

	_rematch_title_lbl = Label.new()
	_rematch_title_lbl.text = "Ajakan Main Lagi (Mabar)"
	_rematch_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rematch_title_lbl.add_theme_font_size_override("font_size", 22)
	rm_vbox.add_child(_rematch_title_lbl)

	_rematch_desc_lbl = Label.new()
	_rematch_desc_lbl.text = ""
	_rematch_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rematch_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rematch_desc_lbl.add_theme_font_size_override("font_size", 15)
	rm_vbox.add_child(_rematch_desc_lbl)

	_rematch_btn_row = HBoxContainer.new()
	_rematch_btn_row.add_theme_constant_override("separation", 12)
	var acc_btn := Button.new()
	acc_btn.text = "Setuju"
	acc_btn.custom_minimum_size = Vector2(0, 50)
	acc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var acc_sb := StyleBoxFlat.new()
	acc_sb.bg_color = Color(0.05, 0.58, 0.40, 1.0)
	acc_sb.set_corner_radius_all(10)
	acc_btn.add_theme_stylebox_override("normal", acc_sb)
	acc_btn.pressed.connect(func() -> void: rematch_responded.emit(true))

	var dec_btn := Button.new()
	dec_btn.text = "Tidak Setuju"
	dec_btn.custom_minimum_size = Vector2(0, 50)
	dec_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dec_sb := StyleBoxFlat.new()
	dec_sb.bg_color = Color(0.75, 0.14, 0.14, 1.0)
	dec_sb.set_corner_radius_all(10)
	dec_btn.add_theme_stylebox_override("normal", dec_sb)
	dec_btn.pressed.connect(func() -> void: rematch_responded.emit(false))

	_rematch_btn_row.add_child(acc_btn)
	_rematch_btn_row.add_child(dec_btn)
	rm_vbox.add_child(_rematch_btn_row)

	_rematch_wait_cancel_btn = Button.new()
	_rematch_wait_cancel_btn.text = "Batalkan & Kembali ke Lobby Bersama"
	_rematch_wait_cancel_btn.custom_minimum_size = Vector2(0, 46)
	_rematch_wait_cancel_btn.visible = false
	_rematch_wait_cancel_btn.pressed.connect(func() -> void: return_lobby_together_requested.emit())
	rm_vbox.add_child(_rematch_wait_cancel_btn)

	# Large 3-Second Countdown Overlay
	_countdown_overlay = ColorRect.new()
	_countdown_overlay.theme = _ui_theme
	_countdown_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_countdown_overlay.color = Color(0.01, 0.02, 0.06, 0.85)
	_countdown_overlay.visible = false
	add_child(_countdown_overlay)

	var cd_center := CenterContainer.new()
	cd_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_countdown_overlay.add_child(cd_center)

	var cd_vbox := VBoxContainer.new()
	cd_vbox.add_theme_constant_override("separation", 10)
	cd_center.add_child(cd_vbox)

	var cd_sub := Label.new()
	cd_sub.text = "BERSIAPLAH! MEMULAI MABAR..."
	cd_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_sub.add_theme_font_size_override("font_size", 18)
	cd_sub.add_theme_color_override("font_color", Color(0.45, 0.95, 0.72, 1.0))
	cd_vbox.add_child(cd_sub)

	_countdown_num_lbl = Label.new()
	_countdown_num_lbl.text = "3"
	_countdown_num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_num_lbl.add_theme_font_size_override("font_size", 108)
	_countdown_num_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	cd_vbox.add_child(_countdown_num_lbl)


func bind_player(player: PlayerController) -> void:
	_player = player


func apply_saved_settings(
	sensitivity: float,
	show_fps: bool,
	invert_y: bool,
	muted: bool,
	volume: float,
	player_name: String,
	skin_id: String,
	npc_count: int,
	initial_monsters: int
) -> void:
	sensitivity_slider.set_value_no_signal(sensitivity)
	sensitivity_value_label.text = "%.2fx" % sensitivity
	fps_checkbox.set_pressed_no_signal(show_fps)
	invert_y_checkbox.set_pressed_no_signal(invert_y)
	_show_fps = show_fps
	fps_label.visible = show_fps and _is_playing
	_audio_muted = muted
	_audio_volume = volume
	_player_name = player_name
	_skin_id = skin_id
	_npc_count = npc_count
	_initial_monsters = initial_monsters
	if _name_input != null:
		_name_input.text = player_name
	if _npc_val_label != null:
		_npc_val_label.text = str(npc_count)
	if _monster_val_label != null:
		_monster_val_label.text = str(initial_monsters)
	_refresh_skin_buttons()
	_sync_preview_stage()
	_sync_audio_ui()


func _sync_audio_ui() -> void:
	if _mute_toggle != null:
		_mute_toggle.set_pressed_no_signal(_audio_muted)
	if _volume_slider != null:
		_volume_slider.set_value_no_signal(_audio_volume)
	if _lobby_mute_btn != null:
		_lobby_mute_btn.text = "Audio Mati" if _audio_muted else "Audio Aktif"


func show_loading_screen() -> void:
	_loading_overlay.visible = true
	_lobby_overlay.visible = false
	_loading_elapsed = 0.0
	_loading_done = false
	set_gameplay_controls_visible(false)


func show_lobby() -> void:
	_is_playing = false
	_is_spectating = false
	_loading_overlay.visible = false
	_lobby_overlay.visible = true
	game_over_overlay.visible = false
	settings_panel.visible = false
	_leaderboard_overlay.visible = false
	_rematch_overlay.visible = false
	_countdown_overlay.visible = false
	_spectate_banner.visible = false
	set_gameplay_controls_visible(false)
	refresh_leaderboard_entries(LeaderboardStore.load_entries())
	_sync_preview_stage()


func start_gameplay_hud(is_mabar: bool = false) -> void:
	_is_playing = true
	_is_mabar_match = is_mabar
	_is_spectating = false
	_loading_overlay.visible = false
	_lobby_overlay.visible = false
	game_over_overlay.visible = false
	settings_panel.visible = false
	_leaderboard_overlay.visible = false
	_rematch_overlay.visible = false
	_countdown_overlay.visible = false
	_spectate_banner.visible = false
	set_gameplay_controls_visible(true)
	fps_label.visible = _show_fps


func set_gameplay_controls_visible(vis: bool) -> void:
	touch_look_area.visible = vis
	joystick.visible = vis
	sprint_button.visible = vis
	jump_button.visible = vis
	if _shoot_button != null:
		_shoot_button.visible = vis
	crosshair.visible = vis
	settings_button.visible = vis
	_wave_status_label.visible = vis or _is_spectating
	_home_top_btn.visible = vis and not _is_mabar_match
	if _radar_panel != null:
		_radar_panel.visible = vis or _is_spectating
	fps_label.visible = vis and _show_fps
	if not vis:
		if not _is_spectating:
			countdown_banner.visible = false
			danger_banner.visible = false
		touch_look_area.reset_state()
		joystick.reset_state()
		sprint_button.reset_state()
		jump_button.reset_state()
		if _shoot_button != null:
			_shoot_button.reset_state()
		shoot_changed.emit(false)


func enter_spectate_mode(peer_name: String) -> void:
	_is_spectating = true
	game_over_overlay.visible = false
	_spectate_label.text = "Menonton Teman: %s · Bertahan Hidup" % peer_name
	_spectate_banner.visible = true
	set_gameplay_controls_visible(false)


func update_radar(local_pos: Vector2, local_yaw: float, has_friend: bool, friend_pos: Vector2, friend_alive: bool, monsters: Array[Vector2]) -> void:
	if _radar_canvas == null:
		return
	_radar_canvas.local_pos = local_pos
	_radar_canvas.local_yaw = local_yaw
	_radar_canvas.has_friend = has_friend
	_radar_canvas.friend_pos = friend_pos
	_radar_canvas.friend_alive = friend_alive
	_radar_canvas.monsters = monsters
	_radar_canvas.queue_redraw()
	if has_friend:
		if friend_alive:
			var dist := roundi(local_pos.distance_to(friend_pos))
			_radar_friend_lbl.text = "Teman: %dm" % dist
			_radar_friend_lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 0.72, 1.0))
		else:
			_radar_friend_lbl.text = "Teman: Gugur"
			_radar_friend_lbl.add_theme_color_override("font_color", Color(0.98, 0.50, 0.50, 1.0))
	else:
		_radar_friend_lbl.text = "Solo Radar"
		_radar_friend_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94, 1.0))
	_radar_monster_lbl.text = "%dM" % monsters.size()


func update_wave_hud(state: Dictionary) -> void:
	if not _is_playing or (game_over_overlay.visible and not _is_spectating):
		return
	var wave := int(state.get("wave", 1))
	var m_count := int(state.get("monster_count", 10))
	var alive_mon := int(state.get("alive_monsters", m_count))
	var alive_npc := int(state.get("alive_npcs", _npc_count))
	var total_npc := int(state.get("total_npcs", _npc_count))
	var elapsed := float(state.get("elapsed_survival_seconds", 0.0))
	var phase := int(state.get("phase", 0))
	var prep_rem := float(state.get("seconds_until_arrival", 0.0))
	var hunt_rem := float(state.get("hunt_seconds_remaining", 120.0))
	var danger := str(state.get("danger_text", ""))

	_wave_status_label.text = "W%d · Warga %d/%d · Monster %d/%d · %.0fs" % [wave, alive_npc, total_npc, alive_mon, m_count, elapsed]

	if phase == 2:
		countdown_banner.visible = false
		danger_banner.visible = true
		var secs := maxi(0, ceili(hunt_rem))
		var mins := secs / 60
		var rem_s := secs % 60
		danger_label.text = "DANGER! WAVE %d · %d/%d MONSTER · %d:%02d" % [wave, alive_mon, m_count, mins, rem_s]
	elif not danger.is_empty():
		countdown_banner.visible = false
		danger_banner.visible = true
		danger_label.text = danger
	else:
		danger_banner.visible = false
		countdown_banner.visible = true
		countdown_label.text = "Istirahat Wave %d: %ds · %d Monster · Warga %d" % [wave, ceili(prep_rem), m_count, alive_npc]


func show_game_over(rank: int, wave_reached: int, survival_seconds: float, entries: Array[Dictionary], is_mabar: bool = false, peer_name: String = "Teman", peer_dead: bool = true) -> void:
	_is_mabar_match = is_mabar
	_is_spectating = false
	_spectate_banner.visible = false
	game_over_overlay.visible = true
	_game_over_rank_label.text = "Peringkat #%d" % rank
	set_gameplay_controls_visible(false)
	refresh_leaderboard_entries(entries)

	if is_mabar and not peer_dead:
		_game_over_title_label.text = "Kamu Tertangkap Monster!"
		game_over_desc.text = "%s masih bertahan hidup di kota! Tonton temanmu berjuang sampai wave berakhir." % peer_name
		_spectate_btn.visible = true
		respawn_button.visible = false
		_rematch_btn.visible = false
		_return_lobby_btn.visible = false
		_game_over_btn_row.visible = false
	elif is_mabar and peer_dead:
		_game_over_title_label.text = "Kedua Pemain Gugur!"
		game_over_desc.text = "Wave %d · %.1fs. Ajak %s Main Lagi bersama atau kembali ke Lobby." % [wave_reached, survival_seconds, peer_name]
		_spectate_btn.visible = false
		respawn_button.visible = false
		_rematch_btn.visible = true
		_return_lobby_btn.visible = true
		_game_over_btn_row.visible = false
	else:
		_game_over_title_label.text = "Tercampak Keluar Kota!"
		game_over_desc.text = "Wave %d · Bertahan %.1f detik sebelum tercampak keluar kota." % [wave_reached, survival_seconds]
		_spectate_btn.visible = false
		respawn_button.visible = true
		_rematch_btn.visible = false
		_return_lobby_btn.visible = false
		_game_over_btn_row.visible = true


func show_rematch_waiting(peer_name: String) -> void:
	_rematch_overlay.visible = true
	_countdown_overlay.visible = false
	_rematch_title_lbl.text = "Menunggu Persetujuan"
	_rematch_desc_lbl.text = "Mengirim ajakan Main Lagi ke %s... Menunggu jawaban." % peer_name
	_rematch_btn_row.visible = false
	_rematch_wait_cancel_btn.visible = true


func show_rematch_prompt(from_name: String) -> void:
	_rematch_overlay.visible = true
	_countdown_overlay.visible = false
	_rematch_title_lbl.text = "Ajakan Main Lagi (Mabar)"
	_rematch_desc_lbl.text = "%s mengajak Main Lagi!\nSetuju untuk langsung memulai countdown?" % from_name
	_rematch_btn_row.visible = true
	_rematch_wait_cancel_btn.visible = false


func show_rematch_countdown(sec: int) -> void:
	_rematch_overlay.visible = false
	game_over_overlay.visible = false
	_countdown_overlay.visible = true
	_countdown_num_lbl.text = str(maxi(1, sec))


func hide_rematch_ui() -> void:
	_rematch_overlay.visible = false
	_countdown_overlay.visible = false


func show_leaderboard(vis: bool) -> void:
	if vis:
		refresh_leaderboard_entries(LeaderboardStore.load_entries())
	_leaderboard_overlay.visible = vis


func refresh_leaderboard_entries(entries: Array[Dictionary]) -> void:
	for c in _leaderboard_rows_box.get_children():
		c.queue_free()

	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Belum ada catatan skor."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_leaderboard_rows_box.add_child(empty_lbl)
		_lobby_record_label.text = "Belum ada catatan skor — jadilah yang pertama!"
		return

	var top := entries[0]
	_lobby_record_label.text = "Rekor #1: %s · Wave %d · %.1fs" % [
		str(top.get("player_name", "Player")),
		int(top.get("wave_reached", 1)),
		float(top.get("survival_seconds", 0.0)),
	]

	var limit := mini(entries.size(), 12)
	for i in limit:
		var e := entries[i]
		var row := Label.new()
		row.text = "#%d  %s  —  Wave %d  ·  %.1fs  (%dN/%dM)" % [
			i + 1,
			str(e.get("player_name", "Player")),
			int(e.get("wave_reached", 1)),
			float(e.get("survival_seconds", 0.0)),
			int(e.get("npc_count", 10)),
			int(e.get("initial_monsters", 1)),
		]
		row.add_theme_font_size_override("font_size", 14)
		_leaderboard_rows_box.add_child(row)


func set_settings_visible(is_open: bool) -> void:
	if game_over_overlay.visible:
		return
	settings_panel.visible = is_open
	if _is_playing:
		set_gameplay_controls_visible(not is_open)
	if is_open and _player != null:
		_player.set_move_input(Vector2.ZERO)
		_player.set_sprinting(false)
	settings_opened.emit(is_open)


func is_settings_visible() -> bool:
	return settings_panel.visible


func _process(delta: float) -> void:
	if not _loading_done and _loading_overlay.visible:
		_loading_elapsed += delta
		var pct := minf(100.0, (_loading_elapsed / 2.2) * 100.0)
		_loading_bar.value = pct
		_loading_pct_label.text = "Memuat Kota & Aset 3D... %d%%" % int(pct)
		if pct >= 100.0:
			_loading_done = true
			loading_finished.emit()

	if _lobby_overlay.visible and _preview_turntable != null and not _preview_dragging and (_active_tab == 0 or _active_tab == 2):
		_preview_turntable.rotation.y += delta * 0.45

	if not _show_fps or not _is_playing:
		return
	_fps_timer += delta
	if _fps_timer >= 0.25:
		_fps_timer = 0.0
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()


func _on_joystick_changed(dir: Vector2) -> void:
	if _player != null:
		_player.set_move_input(dir)


func _on_look_delta(delta_px: Vector2) -> void:
	if _player != null:
		_player.add_look_delta(delta_px)


func _on_sprint_down() -> void:
	if _player != null:
		_player.set_sprinting(true)


func _on_sprint_up() -> void:
	if _player != null:
		_player.set_sprinting(false)


func _on_jump_pressed() -> void:
	if _player != null:
		_player.request_jump()


func _on_sensitivity_changed(value: float) -> void:
	sensitivity_value_label.text = "%.2fx" % value
	sensitivity_changed.emit(value)


func _on_fps_toggled(enabled: bool) -> void:
	_show_fps = enabled
	fps_label.visible = enabled and _is_playing
	fps_toggled.emit(enabled)


func _on_invert_y_toggled(enabled: bool) -> void:
	invert_y_toggled.emit(enabled)

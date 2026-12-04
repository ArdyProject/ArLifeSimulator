extends CanvasLayer
class_name MobileHUD

signal sensitivity_changed(value: float)
signal fps_toggled(enabled: bool)
signal invert_y_toggled(enabled: bool)
signal audio_prefs_changed(muted: bool, volume: float)
signal settings_opened(is_open: bool)
signal start_game_requested(player_name: String, npc_count: int, initial_monsters: int)
signal room_config_changed(npc_count: int, initial_monsters: int)
signal respawn_requested
signal back_to_lobby_requested
signal loading_finished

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

var _leaderboard_overlay: ColorRect
var _leaderboard_rows_box: VBoxContainer

var _game_over_rank_label: Label
var _game_over_home_btn: Button
var _game_over_lb_btn: Button

var _npc_count: int = 10
var _initial_monsters: int = 1
var _audio_muted: bool = false
var _audio_volume: float = 0.75
var _player_name: String = "Player"


func _ready() -> void:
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
	_build_loading_overlay()

	# Keep HUD order clean: Controls/TopBar/Crosshair < Lobby < GameOver < Settings < Leaderboard < Loading
	move_child(_lobby_overlay, crosshair.get_index() + 1)
	move_child(game_over_overlay, _lobby_overlay.get_index() + 1)
	move_child(settings_panel, game_over_overlay.get_index() + 1)
	move_child(_leaderboard_overlay, settings_panel.get_index() + 1)
	move_child(_loading_overlay, _leaderboard_overlay.get_index() + 1)

	set_gameplay_controls_visible(false)
	show_loading_screen()


func _augment_gameplay_hud() -> void:
	# Wave + Survival Timer label next to FPS counter
	_wave_status_label = Label.new()
	_wave_status_label.position = Vector2(20.0, 44.0)
	_wave_status_label.add_theme_font_size_override("font_size", 15)
	_wave_status_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.95))
	_wave_status_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_wave_status_label.add_theme_constant_override("shadow_offset_x", 1)
	_wave_status_label.add_theme_constant_override("shadow_offset_y", 1)
	_wave_status_label.text = "Wave 1 · 0.0s"
	$TopBar.add_child(_wave_status_label)

	# Quick Home button next to Settings
	_home_top_btn = Button.new()
	_home_top_btn.text = "Home"
	_home_top_btn.custom_minimum_size = Vector2(78, 38)
	_home_top_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_home_top_btn.offset_left = -212.0
	_home_top_btn.offset_top = 16.0
	_home_top_btn.offset_right = -132.0
	_home_top_btn.offset_bottom = 54.0
	_home_top_btn.pressed.connect(func() -> void: back_to_lobby_requested.emit())
	$TopBar.add_child(_home_top_btn)

	# Audio controls inside SettingsOverlay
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

	# Rank display & Lobby/Leaderboard buttons inside GameOverOverlay
	var go_vbox := $GameOverOverlay/Margin/VBox as VBoxContainer
	_game_over_rank_label = Label.new()
	_game_over_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_rank_label.add_theme_font_size_override("font_size", 18)
	_game_over_rank_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.25, 1.0))
	_game_over_rank_label.text = "Peringkat #1"
	go_vbox.add_child(_game_over_rank_label)
	go_vbox.move_child(_game_over_rank_label, 1)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	_game_over_lb_btn = Button.new()
	_game_over_lb_btn.text = "Leaderboard"
	_game_over_lb_btn.custom_minimum_size = Vector2(0, 42)
	_game_over_lb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_over_lb_btn.pressed.connect(func() -> void: show_leaderboard(true))

	_game_over_home_btn = Button.new()
	_game_over_home_btn.text = "Home Room"
	_game_over_home_btn.custom_minimum_size = Vector2(0, 42)
	_game_over_home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_over_home_btn.pressed.connect(func() -> void: back_to_lobby_requested.emit())

	btn_row.add_child(_game_over_lb_btn)
	btn_row.add_child(_game_over_home_btn)
	go_vbox.add_child(btn_row)


func _build_loading_overlay() -> void:
	_loading_overlay = ColorRect.new()
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.color = Color(0.035, 0.055, 0.10, 1.0)
	add_child(_loading_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(340, 0)
	vbox.add_theme_constant_override("separation", 12)
	center.add_child(vbox)

	var logo_rect := TextureRect.new()
	logo_rect.custom_minimum_size = Vector2(116, 116)
	logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_rect.texture = load("res://assets/textures/arlife_logo.jpg") as Texture2D
	vbox.add_child(logo_rect)

	var title := Label.new()
	title.text = "ArLife Simulator"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Ardenton City · 3D Survival Sandbox"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82, 1))
	vbox.add_child(sub)

	_loading_bar = ProgressBar.new()
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 100.0
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size = Vector2(300, 12)
	vbox.add_child(_loading_bar)

	_loading_pct_label = Label.new()
	_loading_pct_label.text = "Memuat Kota & Aset 3D... 0%"
	_loading_pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_pct_label.add_theme_font_size_override("font_size", 12)
	_loading_pct_label.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88, 1))
	vbox.add_child(_loading_pct_label)

	var dev_title := Label.new()
	dev_title.text = "Developer\nARDY LASRO GANDA SIHOMBING"
	dev_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dev_title.add_theme_font_size_override("font_size", 14)
	dev_title.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1))
	vbox.add_child(dev_title)


func _build_lobby_overlay() -> void:
	_lobby_overlay = ColorRect.new()
	_lobby_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_overlay.color = Color(0.03, 0.05, 0.10, 0.72)
	_lobby_overlay.visible = false
	add_child(_lobby_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1080, 580)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.16, 0.96)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(1, 1, 1, 0.18)
	style.set_corner_radius_all(18)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 34)
	margin.add_child(hbox)

	# Left column: Logo, Dev Credit, Name, Start / Leaderboard / Settings
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(420, 0)
	left_col.add_theme_constant_override("separation", 16)
	hbox.add_child(left_col)

	var brand_row := HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 16)
	var logo := TextureRect.new()
	logo.custom_minimum_size = Vector2(84, 84)
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.texture = load("res://assets/textures/arlife_logo.jpg") as Texture2D
	brand_row.add_child(logo)

	var brand_txt := VBoxContainer.new()
	brand_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_txt.add_theme_constant_override("separation", 4)
	var game_t := Label.new()
	game_t.text = "ArLife Simulator"
	game_t.add_theme_font_size_override("font_size", 32)
	var dev_lbl := Label.new()
	dev_lbl.text = "Developer: ARDY LASRO GANDA SIHOMBING"
	dev_lbl.add_theme_font_size_override("font_size", 14)
	dev_lbl.add_theme_color_override("font_color", Color(0.80, 0.85, 0.92, 1))
	brand_txt.add_child(game_t)
	brand_txt.add_child(dev_lbl)
	brand_row.add_child(brand_txt)
	left_col.add_child(brand_row)

	var name_lbl := Label.new()
	name_lbl.text = "Nama Pemain"
	name_lbl.add_theme_font_size_override("font_size", 17)
	left_col.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = _player_name
	_name_input.max_length = 18
	_name_input.custom_minimum_size = Vector2(0, 54)
	_name_input.add_theme_font_size_override("font_size", 20)
	_name_input.text_changed.connect(func(txt: String) -> void: _player_name = txt)
	left_col.add_child(_name_input)

	var spacer_left := Control.new()
	spacer_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(spacer_left)

	var start_btn := Button.new()
	start_btn.text = "MULAI BERMAIN"
	start_btn.custom_minimum_size = Vector2(0, 68)
	start_btn.add_theme_font_size_override("font_size", 22)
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
	left_col.add_child(start_btn)

	var sec_row := HBoxContainer.new()
	sec_row.add_theme_constant_override("separation", 12)
	var lb_btn := Button.new()
	lb_btn.text = "Leaderboard"
	lb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_btn.custom_minimum_size = Vector2(0, 56)
	lb_btn.add_theme_font_size_override("font_size", 18)
	lb_btn.pressed.connect(func() -> void: show_leaderboard(true))

	var set_btn := Button.new()
	set_btn.text = "Settings"
	set_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_btn.custom_minimum_size = Vector2(0, 56)
	set_btn.add_theme_font_size_override("font_size", 18)
	set_btn.pressed.connect(func() -> void: set_settings_visible(true))
	sec_row.add_child(lb_btn)
	sec_row.add_child(set_btn)
	left_col.add_child(sec_row)

	# Right column: Room Configuration (NPC count, Monster count, Wave Rules, Record)
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 18)
	hbox.add_child(right_col)

	var header_row := HBoxContainer.new()
	var room_title := Label.new()
	room_title.text = "Pengaturan Room"
	room_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_title.add_theme_font_size_override("font_size", 24)
	_lobby_mute_btn = Button.new()
	_lobby_mute_btn.text = "Audio Aktif"
	_lobby_mute_btn.custom_minimum_size = Vector2(150, 48)
	_lobby_mute_btn.add_theme_font_size_override("font_size", 17)
	_lobby_mute_btn.pressed.connect(func() -> void:
		_audio_muted = not _audio_muted
		_sync_audio_ui()
		audio_prefs_changed.emit(_audio_muted, _audio_volume)
	)
	header_row.add_child(room_title)
	header_row.add_child(_lobby_mute_btn)
	right_col.add_child(header_row)

	# NPC Stepper
	var npc_panel := PanelContainer.new()
	var row_style := StyleBoxFlat.new()
	row_style.bg_color = Color(0.04, 0.06, 0.12, 0.95)
	row_style.border_width_left = 1
	row_style.border_width_top = 1
	row_style.border_width_right = 1
	row_style.border_width_bottom = 1
	row_style.border_color = Color(1, 1, 1, 0.12)
	row_style.set_corner_radius_all(12)
	npc_panel.add_theme_stylebox_override("panel", row_style)
	var npc_pad := MarginContainer.new()
	npc_pad.add_theme_constant_override("margin_left", 18)
	npc_pad.add_theme_constant_override("margin_top", 14)
	npc_pad.add_theme_constant_override("margin_right", 18)
	npc_pad.add_theme_constant_override("margin_bottom", 14)
	npc_panel.add_child(npc_pad)

	var npc_row := HBoxContainer.new()
	npc_row.add_theme_constant_override("separation", 12)
	var npc_lbl := Label.new()
	npc_lbl.text = "Jumlah NPC Warga (5-20)"
	npc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	npc_lbl.add_theme_font_size_override("font_size", 19)
	var npc_minus := Button.new()
	npc_minus.text = "-"
	npc_minus.custom_minimum_size = Vector2(58, 54)
	npc_minus.add_theme_font_size_override("font_size", 24)
	_npc_val_label = Label.new()
	_npc_val_label.text = str(_npc_count)
	_npc_val_label.custom_minimum_size = Vector2(52, 0)
	_npc_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_npc_val_label.add_theme_font_size_override("font_size", 24)
	var npc_plus := Button.new()
	npc_plus.text = "+"
	npc_plus.custom_minimum_size = Vector2(58, 54)
	npc_plus.add_theme_font_size_override("font_size", 24)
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
	right_col.add_child(npc_panel)

	# Monster Stepper
	var mon_panel := PanelContainer.new()
	mon_panel.add_theme_stylebox_override("panel", row_style)
	var mon_pad := MarginContainer.new()
	mon_pad.add_theme_constant_override("margin_left", 18)
	mon_pad.add_theme_constant_override("margin_top", 14)
	mon_pad.add_theme_constant_override("margin_right", 18)
	mon_pad.add_theme_constant_override("margin_bottom", 14)
	mon_panel.add_child(mon_pad)

	var mon_row := HBoxContainer.new()
	mon_row.add_theme_constant_override("separation", 12)
	var mon_lbl := Label.new()
	mon_lbl.text = "Monster Awal Wave 1 (1-3)"
	mon_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mon_lbl.add_theme_font_size_override("font_size", 19)
	var mon_minus := Button.new()
	mon_minus.text = "-"
	mon_minus.custom_minimum_size = Vector2(58, 54)
	mon_minus.add_theme_font_size_override("font_size", 24)
	_monster_val_label = Label.new()
	_monster_val_label.text = str(_initial_monsters)
	_monster_val_label.custom_minimum_size = Vector2(52, 0)
	_monster_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_monster_val_label.add_theme_font_size_override("font_size", 24)
	_monster_val_label.add_theme_color_override("font_color", Color(0.98, 0.45, 0.45, 1))
	var mon_plus := Button.new()
	mon_plus.text = "+"
	mon_plus.custom_minimum_size = Vector2(58, 54)
	mon_plus.add_theme_font_size_override("font_size", 24)
	mon_minus.pressed.connect(func() -> void:
		_initial_monsters = maxi(1, _initial_monsters - 1)
		_monster_val_label.text = str(_initial_monsters)
		room_config_changed.emit(_npc_count, _initial_monsters)
	)
	mon_plus.pressed.connect(func() -> void:
		_initial_monsters = mini(3, _initial_monsters + 1)
		_monster_val_label.text = str(_initial_monsters)
		room_config_changed.emit(_npc_count, _initial_monsters)
	)
	mon_row.add_child(mon_lbl)
	mon_row.add_child(mon_minus)
	mon_row.add_child(_monster_val_label)
	mon_row.add_child(mon_plus)
	mon_pad.add_child(mon_row)
	right_col.add_child(mon_panel)

	var rules_lbl := Label.new()
	rules_lbl.text = "Aturan Wave: 10s persiapan -> 25s monster berburu -> 10s persiapan -> Wave berikutnya (+1 Monster)."
	rules_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules_lbl.add_theme_font_size_override("font_size", 16)
	rules_lbl.add_theme_color_override("font_color", Color(0.78, 0.83, 0.90, 1))
	right_col.add_child(rules_lbl)

	_lobby_record_label = Label.new()
	_lobby_record_label.text = "Belum ada catatan skor."
	_lobby_record_label.add_theme_font_size_override("font_size", 17)
	_lobby_record_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.25, 1))
	right_col.add_child(_lobby_record_label)


func _build_leaderboard_overlay() -> void:
	_leaderboard_overlay = ColorRect.new()
	_leaderboard_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_leaderboard_overlay.color = Color(0.01, 0.02, 0.08, 0.78)
	_leaderboard_overlay.visible = false
	add_child(_leaderboard_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_leaderboard_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(700, 480)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.16, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(1, 1, 1, 0.16)
	style.set_corner_radius_all(16)
	panel.add_theme_stylebox_override("panel", style)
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
	scroll.custom_minimum_size = Vector2(640, 280)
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


func bind_player(player: PlayerController) -> void:
	_player = player


func apply_saved_settings(
	sensitivity: float,
	show_fps: bool,
	invert_y: bool,
	muted: bool,
	volume: float,
	player_name: String,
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
	_npc_count = npc_count
	_initial_monsters = initial_monsters
	if _name_input != null:
		_name_input.text = player_name
	if _npc_val_label != null:
		_npc_val_label.text = str(npc_count)
	if _monster_val_label != null:
		_monster_val_label.text = str(initial_monsters)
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
	_loading_overlay.visible = false
	_lobby_overlay.visible = true
	game_over_overlay.visible = false
	settings_panel.visible = false
	_leaderboard_overlay.visible = false
	set_gameplay_controls_visible(false)
	refresh_leaderboard_entries(LeaderboardStore.load_entries())


func start_gameplay_hud() -> void:
	_is_playing = true
	_loading_overlay.visible = false
	_lobby_overlay.visible = false
	game_over_overlay.visible = false
	settings_panel.visible = false
	_leaderboard_overlay.visible = false
	set_gameplay_controls_visible(true)
	fps_label.visible = _show_fps


func set_gameplay_controls_visible(vis: bool) -> void:
	touch_look_area.visible = vis
	joystick.visible = vis
	sprint_button.visible = vis
	jump_button.visible = vis
	crosshair.visible = vis
	settings_button.visible = vis
	_wave_status_label.visible = vis
	_home_top_btn.visible = vis
	fps_label.visible = vis and _show_fps
	if not vis:
		countdown_banner.visible = false
		danger_banner.visible = false
		touch_look_area.reset_state()
		joystick.reset_state()
		sprint_button.reset_state()
		jump_button.reset_state()


func update_wave_hud(state: Dictionary) -> void:
	if not _is_playing or game_over_overlay.visible:
		return
	var wave := int(state.get("wave", 1))
	var m_count := int(state.get("monster_count", 1))
	var elapsed := float(state.get("elapsed_survival_seconds", 0.0))
	var phase := int(state.get("phase", 0))
	var prep_rem := float(state.get("seconds_until_arrival", 0.0))
	var hunt_rem := float(state.get("hunt_seconds_remaining", 25.0))
	var danger := str(state.get("danger_text", ""))

	_wave_status_label.text = "Wave %d · %.1fs" % [wave, elapsed]

	if phase == 2:
		countdown_banner.visible = false
		danger_banner.visible = true
		danger_label.text = "DANGER! WAVE %d · %d MONSTER · %dd" % [wave, m_count, ceili(hunt_rem)]
	elif not danger.is_empty():
		countdown_banner.visible = false
		danger_banner.visible = true
		danger_label.text = danger
	else:
		danger_banner.visible = false
		countdown_banner.visible = true
		countdown_label.text = "Persiapan Wave %d: %d detik · %d Monster" % [wave, ceili(prep_rem), m_count]


func show_game_over(rank: int, wave_reached: int, survival_seconds: float, entries: Array[Dictionary]) -> void:
	game_over_overlay.visible = true
	_game_over_rank_label.text = "Peringkat #%d" % rank
	game_over_desc.text = "Wave %d · Bertahan %.1f detik sebelum tercampak keluar kota." % [wave_reached, survival_seconds]
	set_gameplay_controls_visible(false)
	refresh_leaderboard_entries(entries)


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
		row.add_theme_font_size_override("font_size", 13)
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

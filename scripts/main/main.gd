extends Node3D
class_name MainGame

const SETTINGS_PATH := "user://settings.cfg"

@onready var player: PlayerController = $Player
@onready var city: ArdentonCityWorld = $ArdentonCity
@onready var hud: MobileHUD = $MobileHUD
@onready var sound_manager: SoundManager = $SoundManager
@onready var lobby_camera: Camera3D = $LobbyCamera

var _is_mobile: bool = false
var _in_gameplay: bool = false
var _lobby_orbit_angle: float = 0.4

var _player_name: String = "Player"
var _skin_id: String = "cobalt"
var _npc_count: int = 10
var _initial_monsters: int = 1
var _audio_muted: bool = false
var _audio_volume: float = 0.75

var _mabar: BluetoothMabar = null
var _remote_avatar: RemotePlayerAvatar = null
var _net_pose_accum: float = 0.0


func _ready() -> void:
	_is_mobile = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	if _is_mobile:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	hud.bind_player(player)

	_mabar = BluetoothMabar.new()
	add_child(_mabar)
	_remote_avatar = RemotePlayerAvatar.new()
	add_child(_remote_avatar)

	var cfg := _load_settings()
	var sens := float(cfg.get("sensitivity", 1.0))
	var show_fps := bool(cfg.get("show_fps", false))
	var invert_y := bool(cfg.get("invert_y", false))
	_audio_muted = bool(cfg.get("audio_muted", false))
	_audio_volume = float(cfg.get("audio_volume", 0.75))
	_player_name = str(cfg.get("player_name", "Player"))
	_skin_id = str(cfg.get("skin_id", "cobalt"))
	_npc_count = int(cfg.get("npc_count", 10))
	_initial_monsters = int(cfg.get("initial_monsters", 1))

	player.set_sensitivity_multiplier(sens)
	player.set_invert_y(invert_y)
	player.set_gameplay_active(false)
	var skin_pal := ArLifeTheme.get_skin_palette(_skin_id)
	player.set_skin_color(skin_pal["jacket"])
	sound_manager.set_audio_prefs(_audio_muted, _audio_volume)
	sound_manager.set_horror_music_active(false)

	hud.apply_saved_settings(
		sens,
		show_fps,
		invert_y,
		_audio_muted,
		_audio_volume,
		_player_name,
		_skin_id,
		_npc_count,
		_initial_monsters
	)
	city.set_room_config(_npc_count, _initial_monsters)
	_mabar.set_local_profile(_player_name, _skin_id, _npc_count, _initial_monsters)

	hud.sensitivity_changed.connect(_on_sensitivity_changed)
	hud.fps_toggled.connect(_on_fps_toggled)
	hud.invert_y_toggled.connect(_on_invert_y_toggled)
	hud.audio_prefs_changed.connect(_on_audio_prefs_changed)
	hud.settings_opened.connect(_on_settings_opened)
	hud.loading_finished.connect(_on_loading_finished)
	hud.room_config_changed.connect(_on_room_config_changed)
	hud.skin_changed.connect(_on_skin_changed)
	hud.player_name_edited.connect(_on_player_name_edited)
	hud.start_game_requested.connect(_on_start_game_requested)
	hud.respawn_requested.connect(_on_respawn_requested)
	hud.back_to_lobby_requested.connect(_on_back_to_lobby_requested)

	hud.bluetooth_scan_requested.connect(func() -> void: _mabar.scan_nearby())
	hud.room_create_requested.connect(func() -> void: _mabar.create_host_room(_npc_count, _initial_monsters))
	hud.room_join_ip_requested.connect(func(ip: String, code: String) -> void: _mabar.join_room_by_ip(ip, code))
	hud.room_ready_toggled.connect(func() -> void: _mabar.toggle_ready())
	hud.room_start_mabar_requested.connect(func() -> void: _mabar.request_start_match())
	hud.room_leave_requested.connect(func() -> void: _mabar.leave_room())

	_mabar.session_updated.connect(func(state: Dictionary) -> void: hud.update_mabar_state(state))
	_mabar.start_match_received.connect(func(p_npc: int, p_mon: int) -> void:
		_npc_count = p_npc
		_initial_monsters = p_mon
		_begin_run()
	)
	_mabar.remote_pose_received.connect(func(pose: Dictionary) -> void:
		if _in_gameplay and _remote_avatar != null:
			_remote_avatar.sync_pose(pose)
	)

	player.player_flung.connect(_on_player_flung)
	player.footstep_stepped.connect(_on_player_footstep)

	city.wave_hud_updated.connect(_on_wave_hud_updated)
	city.monster_landed_fx.connect(_on_monster_landed)
	city.npc_scream_fx.connect(_on_npc_scream)
	city.npc_flung_fx.connect(_on_npc_flung)
	city.wave_cleared_fx.connect(_on_wave_cleared)

	lobby_camera.current = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.update_mabar_state(_mabar.get_state_dict())


func _process(delta: float) -> void:
	if not _in_gameplay:
		_lobby_orbit_angle += delta * 0.14
		lobby_camera.position = Vector3(cos(_lobby_orbit_angle) * 32.0, 14.5, sin(_lobby_orbit_angle) * 32.0)
		lobby_camera.look_at(Vector3(0.0, 2.2, 0.0), Vector3.UP)
	else:
		_net_pose_accum += delta
		if _net_pose_accum >= 0.05 and _mabar != null:
			_net_pose_accum = 0.0
			_mabar.broadcast_pose(
				player.global_position,
				player.get_yaw(),
				player.get_horiz_speed(),
				player.is_flung_state()
			)


func _on_loading_finished() -> void:
	_in_gameplay = false
	hud.show_lobby()


func _on_skin_changed(skin_id: String) -> void:
	_skin_id = skin_id
	_save_setting("skin_id", skin_id)
	var pal := ArLifeTheme.get_skin_palette(skin_id)
	player.set_skin_color(pal["jacket"])
	if _mabar != null:
		_mabar.set_local_profile(_player_name, _skin_id, _npc_count, _initial_monsters)


func _on_player_name_edited(p_name: String) -> void:
	_player_name = p_name.strip_edges() if not p_name.strip_edges().is_empty() else "Player"
	_save_setting("player_name", _player_name)
	if _mabar != null:
		_mabar.set_local_profile(_player_name, _skin_id, _npc_count, _initial_monsters)


func _on_room_config_changed(npc_count: int, initial_monsters: int) -> void:
	_npc_count = npc_count
	_initial_monsters = initial_monsters
	_save_setting("npc_count", npc_count)
	_save_setting("initial_monsters", initial_monsters)
	city.set_room_config(npc_count, initial_monsters)
	if _mabar != null:
		_mabar.set_local_profile(_player_name, _skin_id, _npc_count, _initial_monsters)


func _on_start_game_requested(player_name: String, npc_count: int, initial_monsters: int) -> void:
	_player_name = player_name.strip_edges() if not player_name.strip_edges().is_empty() else "Player"
	_npc_count = npc_count
	_initial_monsters = initial_monsters
	_save_setting("player_name", _player_name)
	_save_setting("npc_count", npc_count)
	_save_setting("initial_monsters", initial_monsters)
	_begin_run()


func _begin_run() -> void:
	_in_gameplay = true
	if _remote_avatar != null:
		_remote_avatar.visible = false
	player.reset_for_new_run()
	player.set_gameplay_active(true)
	player.camera.current = true
	city.reset_for_run(_npc_count, _initial_monsters)
	city.set_paused(false)
	city.set_gameplay_running(true)
	hud.start_gameplay_hud()
	sound_manager.set_horror_music_active(true)
	if not _is_mobile:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_back_to_lobby_requested() -> void:
	_in_gameplay = false
	if _remote_avatar != null:
		_remote_avatar.visible = false
	player.set_gameplay_active(false)
	player.reset_for_new_run()
	city.set_gameplay_running(false)
	city.set_room_config(_npc_count, _initial_monsters)
	lobby_camera.current = true
	sound_manager.set_horror_music_active(false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.show_lobby()


func _on_wave_hud_updated(state: Dictionary) -> void:
	hud.update_wave_hud(state)


func _on_player_footstep(is_sprinting: bool) -> void:
	sound_manager.play_footstep(is_sprinting)


func _on_npc_scream() -> void:
	sound_manager.play_npc_scream(false)


func _on_npc_flung() -> void:
	sound_manager.play_npc_scream(true)
	sound_manager.play_monster_laugh(false)


func _on_monster_landed() -> void:
	player.trigger_landing_shake()
	sound_manager.play_crash_impact()
	sound_manager.play_monster_laugh(true)


func _on_wave_cleared(_cleared_wave: int) -> void:
	sound_manager.play_wave_clear()


func _on_player_flung() -> void:
	city.set_player_alive(false)
	sound_manager.play_monster_laugh(true)
	sound_manager.set_horror_music_active(false)
	if not _is_mobile:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var result := LeaderboardStore.record_run(
		_player_name,
		city.current_wave,
		city.waves_cleared,
		city.elapsed_survival_seconds,
		_npc_count,
		_initial_monsters
	)
	hud.show_game_over(
		int(result.get("rank", 1)),
		city.current_wave,
		city.elapsed_survival_seconds,
		result.get("entries", [])
	)


func _on_respawn_requested() -> void:
	_begin_run()


func _unhandled_input(event: InputEvent) -> void:
	if not _in_gameplay:
		return
	if event.is_action_pressed("pause_menu"):
		var next_open := not hud.is_settings_visible()
		hud.set_settings_visible(next_open)
		get_viewport().set_input_as_handled()
	elif not _is_mobile and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not hud.is_settings_visible():
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_settings_opened(is_open: bool) -> void:
	city.set_paused(is_open)
	if _in_gameplay:
		sound_manager.set_horror_music_active(not is_open)
	if not _is_mobile and _in_gameplay:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if is_open else Input.MOUSE_MODE_CAPTURED)


func _on_sensitivity_changed(value: float) -> void:
	player.set_sensitivity_multiplier(value)
	_save_setting("sensitivity", value)


func _on_fps_toggled(enabled: bool) -> void:
	_save_setting("show_fps", enabled)


func _on_invert_y_toggled(enabled: bool) -> void:
	player.set_invert_y(enabled)
	_save_setting("invert_y", enabled)


func _on_audio_prefs_changed(muted: bool, volume: float) -> void:
	_audio_muted = muted
	_audio_volume = volume
	sound_manager.set_audio_prefs(muted, volume)
	_save_setting("audio_muted", muted)
	_save_setting("audio_volume", volume)


func _load_settings() -> Dictionary:
	var config := ConfigFile.new()
	var err := config.load(SETTINGS_PATH)
	if err != OK:
		return {
			"sensitivity": 1.0,
			"show_fps": false,
			"invert_y": false,
			"audio_muted": false,
			"audio_volume": 0.75,
			"player_name": "Player",
			"skin_id": "cobalt",
			"npc_count": 10,
			"initial_monsters": 1,
		}
	return {
		"sensitivity": config.get_value("controls", "sensitivity", 1.0),
		"show_fps": config.get_value("developer", "show_fps", false),
		"invert_y": config.get_value("controls", "invert_y", false),
		"audio_muted": config.get_value("audio", "muted", false),
		"audio_volume": config.get_value("audio", "volume", 0.75),
		"player_name": config.get_value("room", "player_name", "Player"),
		"skin_id": config.get_value("room", "skin_id", "cobalt"),
		"npc_count": config.get_value("room", "npc_count", 10),
		"initial_monsters": config.get_value("room", "initial_monsters", 1),
	}


func _save_setting(key: String, value: Variant) -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	var section := "controls"
	if key == "show_fps":
		section = "developer"
	elif key == "audio_muted" or key == "audio_volume":
		section = "audio"
	elif key == "player_name" or key == "skin_id" or key == "npc_count" or key == "initial_monsters":
		section = "room"
	config.set_value(section, key, value)
	config.save(SETTINGS_PATH)

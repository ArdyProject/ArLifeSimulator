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
var _initial_monsters: int = 10
var _audio_muted: bool = false
var _audio_volume: float = 0.75

var _mabar: BluetoothMabar = null
var _remote_avatar: RemotePlayerAvatar = null
var _spectator_camera: Camera3D = null
var _net_pose_accum: float = 0.0
var _radar_accum: float = 0.0

var _is_mabar: bool = false
var _local_dead: bool = false
var _peer_dead: bool = false
var _peer_name: String = "Teman"
var _peer_pos: Vector3 = Vector3(0.0, 0.15, 22.0)
var _peer_yaw: float = 0.0
var _spectating_friend: bool = false
var _last_rank: int = 1
var _last_entries: Array[Dictionary] = []
var _rematch_cd_active: bool = false
var _rematch_cd_timer: float = 0.0


func _ready() -> void:
	_is_mobile = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	if _is_mobile:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	hud.bind_player(player)

	_mabar = BluetoothMabar.new()
	add_child(_mabar)
	_remote_avatar = RemotePlayerAvatar.new()
	add_child(_remote_avatar)
	_spectator_camera = Camera3D.new()
	_spectator_camera.fov = 75.0
	_spectator_camera.far = 260.0
	add_child(_spectator_camera)

	var cfg := _load_settings()
	var sens := float(cfg.get("sensitivity", 1.0))
	var show_fps := bool(cfg.get("show_fps", false))
	var invert_y := bool(cfg.get("invert_y", false))
	_audio_muted = bool(cfg.get("audio_muted", false))
	_audio_volume = float(cfg.get("audio_volume", 0.75))
	_player_name = str(cfg.get("player_name", "Player"))
	_skin_id = str(cfg.get("skin_id", "cobalt"))
	_npc_count = int(cfg.get("npc_count", 10))
	_initial_monsters = int(cfg.get("initial_monsters_v2", 10))

	player.set_sensitivity_multiplier(sens)
	player.set_invert_y(invert_y)
	player.set_gameplay_active(false)
	var skin_pal := ArLifeTheme.get_skin_palette(_skin_id)
	player.set_skin_color(skin_pal["jacket"], skin_pal["accent"])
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
	hud.shoot_changed.connect(func(active: bool) -> void: player.set_firing(active))
	hud.spectate_requested.connect(_on_spectate_requested)
	hud.rematch_requested.connect(_on_rematch_requested)
	hud.rematch_responded.connect(_on_rematch_responded)
	hud.return_lobby_together_requested.connect(_on_return_lobby_together_requested)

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
	_mabar.remote_pose_received.connect(_on_remote_pose_received)
	_mabar.remote_monster_hit_received.connect(_on_remote_monster_hit_received)
	_mabar.rematch_signal_received.connect(_on_rematch_signal_received)

	player.player_flung.connect(_on_player_flung)
	player.footstep_stepped.connect(_on_player_footstep)
	player.weapon_fired.connect(_on_weapon_fired)

	city.wave_hud_updated.connect(_on_wave_hud_updated)
	city.monster_landed_fx.connect(_on_monster_landed)
	city.npc_scream_fx.connect(_on_npc_scream)
	city.npc_flung_fx.connect(_on_npc_flung)
	city.wave_cleared_fx.connect(_on_wave_cleared)

	lobby_camera.current = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.update_mabar_state(_mabar.get_state_dict())


func _process(delta: float) -> void:
	if _rematch_cd_active:
		_rematch_cd_timer -= delta
		if _rematch_cd_timer <= 0.0:
			_rematch_cd_active = false
			hud.hide_rematch_ui()
			_begin_run()
		else:
			hud.show_rematch_countdown(ceili(_rematch_cd_timer))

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

		if _spectating_friend and _spectator_camera != null:
			var back_dir := Vector3(sin(_peer_yaw), 0.0, cos(_peer_yaw))
			var desired_cam := _peer_pos + back_dir * 4.4 + Vector3(0.0, 2.55, 0.0)
			_spectator_camera.global_position = _spectator_camera.global_position.lerp(desired_cam, clampf(delta * 10.0, 0.0, 1.0))
			_spectator_camera.look_at(_peer_pos + Vector3(0.0, 1.4, 0.0), Vector3.UP)

		_radar_accum += delta
		if _radar_accum >= 0.08:
			_radar_accum = 0.0
			var ref_pos := _peer_pos if _spectating_friend else player.global_position
			var ref_yaw := _peer_yaw if _spectating_friend else player.get_yaw()
			hud.update_radar(
				Vector2(ref_pos.x, ref_pos.z),
				ref_yaw,
				_is_mabar,
				Vector2(_peer_pos.x, _peer_pos.z),
				not _peer_dead,
				city.get_active_monster_positions()
			)


func _on_loading_finished() -> void:
	_in_gameplay = false
	hud.show_lobby()


func _on_skin_changed(skin_id: String) -> void:
	_skin_id = skin_id
	_save_setting("skin_id", skin_id)
	var pal := ArLifeTheme.get_skin_palette(skin_id)
	player.set_skin_color(pal["jacket"], pal["accent"])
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
	_save_setting("initial_monsters_v2", initial_monsters)
	city.set_room_config(npc_count, initial_monsters)
	if _mabar != null:
		_mabar.set_local_profile(_player_name, _skin_id, _npc_count, _initial_monsters)


func _on_start_game_requested(player_name: String, npc_count: int, initial_monsters: int) -> void:
	_player_name = player_name.strip_edges() if not player_name.strip_edges().is_empty() else "Player"
	_npc_count = npc_count
	_initial_monsters = initial_monsters
	_save_setting("player_name", _player_name)
	_save_setting("npc_count", npc_count)
	_save_setting("initial_monsters_v2", initial_monsters)
	_begin_run()


func _begin_run() -> void:
	_in_gameplay = true
	_is_mabar = (_mabar != null and _mabar.in_room and not _mabar.peer_info.is_empty())
	_peer_name = str(_mabar.peer_info.get("name", "Teman")) if _is_mabar else "Teman"
	_local_dead = false
	_peer_dead = false
	_spectating_friend = false
	_rematch_cd_active = false
	_peer_pos = Vector3(0.0, 0.15, 22.0)
	_peer_yaw = 0.0

	if _remote_avatar != null:
		_remote_avatar.visible = false
	player.reset_for_new_run()
	player.set_spectating_view(false)
	player.set_gameplay_active(true)
	player.camera.current = true
	city.reset_for_run(_npc_count, _initial_monsters)
	city.set_any_hero_alive(true)
	city.set_paused(false)
	city.set_gameplay_running(true)
	hud.start_gameplay_hud(_is_mabar)
	sound_manager.set_horror_music_active(true)
	if not _is_mobile:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_back_to_lobby_requested() -> void:
	_in_gameplay = false
	_local_dead = false
	_peer_dead = false
	_spectating_friend = false
	_rematch_cd_active = false
	if _remote_avatar != null:
		_remote_avatar.visible = false
	player.set_spectating_view(false)
	player.set_gameplay_active(false)
	player.reset_for_new_run()
	city.set_gameplay_running(false)
	city.set_room_config(_npc_count, _initial_monsters)
	lobby_camera.current = true
	sound_manager.set_horror_music_active(false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hud.show_lobby()


func _on_remote_pose_received(pose: Dictionary) -> void:
	if not _in_gameplay:
		return
	if _remote_avatar != null:
		_remote_avatar.sync_pose(pose)
	_peer_pos = Vector3(float(pose.get("x", 0.0)), float(pose.get("y", 0.15)), float(pose.get("z", 22.0)))
	_peer_yaw = float(pose.get("yaw", 0.0))
	_peer_name = str(pose.get("name", _peer_name))
	var was_peer_dead := _peer_dead
	_peer_dead = bool(pose.get("fl", false))
	city.set_any_hero_alive((not _local_dead) or (_is_mabar and not _peer_dead))

	if _local_dead and _is_mabar and not was_peer_dead and _peer_dead:
		_spectating_friend = false
		sound_manager.set_horror_music_active(false)
		if not _is_mobile:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		hud.show_game_over(
			_last_rank,
			city.current_wave,
			city.elapsed_survival_seconds,
			_last_entries,
			true,
			_peer_name,
			true
		)


func _on_weapon_fired(origin: Vector3, dir: Vector3) -> void:
	sound_manager.play_gunshot()
	var res := city.shoot_ray(origin, dir, player.get_muzzle_world_pos())
	if bool(res.get("hit", false)):
		sound_manager.play_monster_hit()
		if bool(res.get("killed", false)):
			sound_manager.play_monster_death()
		if _is_mabar and _mabar != null:
			_mabar.broadcast_monster_hit(int(res.get("monster_id", -1)), float(res.get("hp_after", 0.0)))


func _on_remote_monster_hit_received(monster_id: int, hp_after: float) -> void:
	if not _in_gameplay:
		return
	if city.apply_remote_monster_hit(monster_id, hp_after):
		sound_manager.play_monster_death()


func _on_spectate_requested() -> void:
	if not _is_mabar or _peer_dead:
		return
	_spectating_friend = true
	player.set_spectating_view(true)
	if _spectator_camera != null:
		var back_dir := Vector3(sin(_peer_yaw), 0.0, cos(_peer_yaw))
		_spectator_camera.global_position = _peer_pos + back_dir * 4.4 + Vector3(0.0, 2.55, 0.0)
		_spectator_camera.look_at(_peer_pos + Vector3(0.0, 1.4, 0.0), Vector3.UP)
		_spectator_camera.current = true
	hud.enter_spectate_mode(_peer_name)


func _on_rematch_requested() -> void:
	if not _is_mabar or _mabar == null:
		return
	hud.show_rematch_waiting(_peer_name)
	_mabar.send_rematch_request()


func _on_rematch_responded(accepted: bool) -> void:
	if _mabar != null:
		_mabar.send_rematch_response(accepted)
	if accepted:
		_start_rematch_countdown()
	else:
		_on_back_to_lobby_requested()


func _on_return_lobby_together_requested() -> void:
	if _mabar != null:
		_mabar.send_return_lobby_together()
	_on_back_to_lobby_requested()


func _on_rematch_signal_received(sig: Dictionary) -> void:
	var stype := str(sig.get("type", ""))
	if stype == "request":
		hud.show_rematch_prompt(str(sig.get("from_name", _peer_name)))
	elif stype == "response":
		if bool(sig.get("accepted", false)):
			_start_rematch_countdown()
		else:
			_on_back_to_lobby_requested()
	elif stype == "return_lobby":
		_on_back_to_lobby_requested()


func _start_rematch_countdown() -> void:
	_rematch_cd_active = true
	_rematch_cd_timer = 3.0
	hud.show_rematch_countdown(3)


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
	_local_dead = true
	city.set_player_alive(false)
	city.set_any_hero_alive(_is_mabar and not _peer_dead)
	sound_manager.play_monster_laugh(true)
	if not _is_mabar or _peer_dead:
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
	_last_rank = int(result.get("rank", 1))
	_last_entries = result.get("entries", [])
	hud.show_game_over(
		_last_rank,
		city.current_wave,
		city.elapsed_survival_seconds,
		_last_entries,
		_is_mabar,
		_peer_name,
		_peer_dead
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
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not hud.is_settings_visible() and not _local_dead:
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_settings_opened(is_open: bool) -> void:
	city.set_paused(is_open)
	if _in_gameplay and not _local_dead:
		sound_manager.set_horror_music_active(not is_open)
	if not _is_mobile and _in_gameplay and not _local_dead:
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
			"initial_monsters_v2": 10,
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
		"initial_monsters_v2": config.get_value("room", "initial_monsters_v2", 10),
	}


func _save_setting(key: String, value: Variant) -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	var section := "controls"
	if key == "show_fps":
		section = "developer"
	elif key == "audio_muted" or key == "audio_volume":
		section = "audio"
	elif key == "player_name" or key == "skin_id" or key == "npc_count" or key == "initial_monsters" or key == "initial_monsters_v2":
		section = "room"
	config.set_value(section, key, value)
	config.save(SETTINGS_PATH)

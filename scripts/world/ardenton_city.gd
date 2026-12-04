extends Node3D
class_name ArdentonCityWorld

signal wave_hud_updated(state: Dictionary)
signal monster_landed_fx
signal npc_scream_fx
signal npc_flung_fx
signal wave_cleared_fx(cleared_wave: int)

const MAX_MONSTER_POOL := 6
const MAX_NPC_POOL := 20
const WAVE_PREP_SECONDS := 10.0
const WAVE_HUNT_SECONDS := 25.0

const DROP_OFFSETS: Array[Vector3] = [
	Vector3(0.0, 0.04, 0.0),
	Vector3(-4.2, 0.04, 3.6),
	Vector3(4.2, 0.04, -3.6),
	Vector3(-5.2, 0.04, -4.5),
	Vector3(5.2, 0.04, 4.5),
	Vector3(0.0, 0.04, -7.0),
]

@onready var npcs_root: Node3D = $NPCs
@onready var base_monster: CityMonster = $CityMonster

var _npc_scene: PackedScene = preload("res://scenes/world/npc_pedestrian.tscn")
var _monster_scene: PackedScene = preload("res://scenes/world/city_monster.tscn")

var _npcs: Array[NpcPedestrian] = []
var _monsters: Array[CityMonster] = []

var _gameplay_running: bool = false
var _paused: bool = false
var _player_alive: bool = true

var _npc_count: int = 10
var _initial_monsters: int = 1

var current_wave: int = 1
var waves_cleared: int = 0
var elapsed_survival_seconds: float = 0.0

enum WavePhase {
	WAITING,
	DESCENDING,
	HUNTING,
}

var _phase: WavePhase = WavePhase.WAITING
var _prep_timer: float = 0.0
var _hunt_timer: float = WAVE_HUNT_SECONDS
var _wave_banner_timer: float = 0.0
var _hud_sync_accum: float = 0.0


func _ready() -> void:
	for child in npcs_root.get_children():
		if child is NpcPedestrian:
			var npc := child as NpcPedestrian
			npc.panic_scream_triggered.connect(_on_npc_panic)
			_npcs.append(npc)

	# Expand NPC pool up to MAX_NPC_POOL for configurable lobby count (5..20)
	var template_count := _npcs.size()
	while _npcs.size() < MAX_NPC_POOL and template_count > 0:
		var idx := _npcs.size()
		var src := _npcs[idx % template_count]
		var extra := _npc_scene.instantiate() as NpcPedestrian
		extra.name = "Citizen%d" % (idx + 1)
		extra.walk_speed = src.walk_speed
		extra.coat_color = src.coat_color
		var shift := float((idx % 3) - 1) * 2.1
		var wps: Array[Vector3] = []
		for wp in src.waypoints:
			wps.append(Vector3(wp.x + shift, wp.y, wp.z - shift * 0.6))
		extra.waypoints = wps
		if not wps.is_empty():
			extra.position = wps[2 % wps.size()]
		npcs_root.add_child(extra)
		extra.panic_scream_triggered.connect(_on_npc_panic)
		_npcs.append(extra)

	if base_monster != null:
		base_monster.monster_landed.connect(_on_any_monster_landed)
		base_monster.npc_flung.connect(_on_any_npc_flung)
		_monsters.append(base_monster)

	while _monsters.size() < MAX_MONSTER_POOL:
		var m := _monster_scene.instantiate() as CityMonster
		m.name = "CityMonster%d" % (_monsters.size() + 1)
		add_child(m)
		m.monster_landed.connect(_on_any_monster_landed)
		m.npc_flung.connect(_on_any_npc_flung)
		_monsters.append(m)

	set_room_config(_npc_count, _initial_monsters)
	set_gameplay_running(false)


func set_room_config(npc_count: int, initial_monsters: int) -> void:
	_npc_count = clampi(npc_count, 5, MAX_NPC_POOL)
	_initial_monsters = clampi(initial_monsters, 1, 3)
	for i in _npcs.size():
		var active := i < _npc_count
		_npcs[i].reset_npc()
		_npcs[i].visible = active
		if not active:
			_npcs[i].collision_layer = 0
			_npcs[i].collision_mask = 0


func set_gameplay_running(running: bool) -> void:
	_gameplay_running = running
	if not running:
		for m in _monsters:
			m.reset_idle()


func set_paused(paused: bool) -> void:
	_paused = paused


func set_player_alive(alive: bool) -> void:
	_player_alive = alive


func reset_for_run(npc_count: int, initial_monsters: int) -> void:
	set_room_config(npc_count, initial_monsters)
	current_wave = 1
	waves_cleared = 0
	elapsed_survival_seconds = 0.0
	_phase = WavePhase.WAITING
	_prep_timer = 0.0
	_hunt_timer = WAVE_HUNT_SECONDS
	_wave_banner_timer = 0.0
	_player_alive = true
	for m in _monsters:
		m.reset_idle()
	wave_hud_updated.emit(get_hud_state())


func get_monsters_for_wave(wave_num: int) -> int:
	return mini(MAX_MONSTER_POOL, _initial_monsters + (wave_num - 1))


func get_hud_state() -> Dictionary:
	var count := get_monsters_for_wave(current_wave)
	var danger_text := ""
	var rem_prep := maxf(0.0, WAVE_PREP_SECONDS - _prep_timer)

	if _phase == WavePhase.WAITING:
		if rem_prep <= 3.0:
			danger_text = "DANGER! %d MONSTER WAVE %d DATANG DARI LANGIT!" % [count, current_wave]
		elif _wave_banner_timer > 0.0 and current_wave > 1:
			danger_text = "WAVE %d SELESAI! BERSIAP UNTUK %d MONSTER!" % [current_wave - 1, count]
	elif _phase == WavePhase.DESCENDING:
		danger_text = "DANGER! %d MONSTER MENDARAT KE KOTA!" % count
	else:
		danger_text = "DANGER! WAVE %d · %d MONSTER BERBURU!" % [current_wave, count]

	return {
		"phase": _phase,
		"wave": current_wave,
		"monster_count": count,
		"waves_cleared": waves_cleared,
		"seconds_until_arrival": rem_prep,
		"hunt_seconds_remaining": maxf(0.0, _hunt_timer),
		"elapsed_survival_seconds": elapsed_survival_seconds,
		"danger_text": danger_text,
	}


func _process(delta: float) -> void:
	if not _gameplay_running or _paused:
		return

	if _player_alive:
		elapsed_survival_seconds += delta

	if _wave_banner_timer > 0.0:
		_wave_banner_timer = maxf(0.0, _wave_banner_timer - delta)

	var target_count := get_monsters_for_wave(current_wave)

	match _phase:
		WavePhase.WAITING:
			_prep_timer += delta
			if _prep_timer >= WAVE_PREP_SECONDS:
				_phase = WavePhase.DESCENDING
				for i in target_count:
					var spot := DROP_OFFSETS[i % DROP_OFFSETS.size()]
					_monsters[i].begin_drop(spot, 44.0 + float(i) * 3.5)
		WavePhase.DESCENDING:
			var all_landed := true
			for i in target_count:
				if not _monsters[i].is_active_on_ground():
					all_landed = false
					break
			if all_landed:
				_phase = WavePhase.HUNTING
				_hunt_timer = WAVE_HUNT_SECONDS
		WavePhase.HUNTING:
			_hunt_timer -= delta
			if _hunt_timer <= 0.0 and _player_alive:
				waves_cleared += 1
				var finished_wave := current_wave
				current_wave += 1
				_phase = WavePhase.WAITING
				_prep_timer = 0.0
				_hunt_timer = WAVE_HUNT_SECONDS
				_wave_banner_timer = 3.6
				for m in _monsters:
					m.retreat_to_sky()
				_respawn_fallen_npcs()
				wave_cleared_fx.emit(finished_wave)
				wave_hud_updated.emit(get_hud_state())

	_hud_sync_accum += delta
	if _hud_sync_accum >= 0.18:
		_hud_sync_accum = 0.0
		wave_hud_updated.emit(get_hud_state())


func _respawn_fallen_npcs() -> void:
	for i in _npc_count:
		if not _npcs[i].visible:
			_npcs[i].reset_npc()


func _on_any_monster_landed() -> void:
	monster_landed_fx.emit()
	wave_hud_updated.emit(get_hud_state())


func _on_any_npc_flung() -> void:
	npc_flung_fx.emit()


func _on_npc_panic() -> void:
	npc_scream_fx.emit()

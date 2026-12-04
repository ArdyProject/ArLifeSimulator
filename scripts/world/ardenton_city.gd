extends Node3D
class_name ArdentonCityWorld

signal wave_hud_updated(state: Dictionary)
signal monster_landed_fx
signal npc_scream_fx
signal npc_flung_fx
signal wave_cleared_fx(cleared_wave: int)

const MAX_MONSTER_POOL := 16
const MAX_NPC_POOL := 20
const WAVE_PREP_SECONDS := 15.0
const WAVE_HUNT_SECONDS := 120.0
const SHOT_DAMAGE := 6.25

const DROP_OFFSETS: Array[Vector3] = [
	Vector3(0.0, 0.04, 0.0),
	Vector3(-12.0, 0.04, 2.0),
	Vector3(12.0, 0.04, -2.0),
	Vector3(0.0, 0.04, -14.0),
	Vector3(0.0, 0.04, 14.0),
	Vector3(-18.0, 0.04, -16.0),
	Vector3(18.0, 0.04, -16.0),
	Vector3(-18.0, 0.04, 16.0),
	Vector3(18.0, 0.04, 16.0),
	Vector3(-26.0, 0.04, 0.0),
	Vector3(26.0, 0.04, 0.0),
	Vector3(0.0, 0.04, -28.0),
	Vector3(0.0, 0.04, 28.0),
	Vector3(-26.0, 0.04, 18.0),
	Vector3(26.0, 0.04, -18.0),
	Vector3(-10.0, 0.04, -26.0),
]

@onready var npcs_root: Node3D = $NPCs
@onready var base_monster: CityMonster = $CityMonster

var _npc_scene: PackedScene = preload("res://scenes/world/npc_pedestrian.tscn")
var _monster_scene: PackedScene = preload("res://scenes/world/city_monster.tscn")

var _npcs: Array[NpcPedestrian] = []
var _monsters: Array[CityMonster] = []
var _bullets: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []

var _gameplay_running: bool = false
var _paused: bool = false
var _player_alive: bool = true
var _any_hero_alive: bool = true

var _npc_count: int = 10
var _initial_monsters: int = 10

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
		base_monster.monster_id = 0
		base_monster.monster_landed.connect(_on_any_monster_landed)
		base_monster.npc_flung.connect(_on_any_npc_flung)
		_monsters.append(base_monster)

	while _monsters.size() < MAX_MONSTER_POOL:
		var m := _monster_scene.instantiate() as CityMonster
		m.monster_id = _monsters.size()
		m.name = "CityMonster%d" % (_monsters.size() + 1)
		add_child(m)
		m.monster_landed.connect(_on_any_monster_landed)
		m.npc_flung.connect(_on_any_npc_flung)
		_monsters.append(m)

	set_room_config(_npc_count, _initial_monsters)
	set_gameplay_running(false)


func set_room_config(npc_count: int, initial_monsters: int) -> void:
	_npc_count = clampi(npc_count, 5, MAX_NPC_POOL)
	_initial_monsters = clampi(initial_monsters, 1, 12)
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
		_clear_tracers()


func set_paused(paused: bool) -> void:
	_paused = paused


func set_player_alive(alive: bool) -> void:
	_player_alive = alive


func set_any_hero_alive(alive: bool) -> void:
	_any_hero_alive = alive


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
	_any_hero_alive = true
	_clear_tracers()
	for m in _monsters:
		m.reset_idle()
	wave_hud_updated.emit(get_hud_state())


func get_monsters_for_wave(wave_num: int) -> int:
	return mini(MAX_MONSTER_POOL, _initial_monsters + (wave_num - 1))


func get_alive_npc_count() -> int:
	var alive := 0
	for i in _npc_count:
		if _npcs[i].is_active_target():
			alive += 1
	return alive


func get_alive_monster_count() -> int:
	var count := get_monsters_for_wave(current_wave)
	var alive := 0
	for i in count:
		if _monsters[i].is_active_on_ground():
			alive += 1
	return alive


func get_active_monster_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _phase != WavePhase.HUNTING:
		return out
	var count := get_monsters_for_wave(current_wave)
	for i in count:
		var m := _monsters[i]
		if m.is_active_on_ground():
			out.append(Vector2(m.global_position.x, m.global_position.z))
	return out


func shoot_ray(origin: Vector3, dir: Vector3, muzzle_pos: Vector3) -> Dictionary:
	var space_state := get_world_3d().direct_space_state
	var end_pos := origin + dir.normalized() * 85.0
	var query := PhysicsRayQueryParameters3D.create(origin, end_pos, 1 | 8)
	var hit := space_state.intersect_ray(query)

	var hit_point := end_pos
	var hit_monster := false
	var killed := false
	var monster_id := -1
	var hp_after := 0.0

	if not hit.is_empty():
		hit_point = hit.get("position", end_pos)
		var collider: Variant = hit.get("collider", null)
		if collider is CityMonster:
			var m := collider as CityMonster
			var res := m.take_damage(SHOT_DAMAGE)
			hit_monster = true
			monster_id = m.monster_id
			killed = bool(res.get("killed", false))
			hp_after = float(res.get("hp_after", 0.0))

	_spawn_tracer(muzzle_pos, hit_point, hit_monster)
	return {
		"hit": hit_monster,
		"monster_id": monster_id,
		"killed": killed,
		"hp_after": hp_after,
	}


func apply_remote_monster_hit(monster_id: int, hp_after: float) -> bool:
	if monster_id < 0 or monster_id >= _monsters.size():
		return false
	return _monsters[monster_id].apply_remote_hit(hp_after)


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3, hit_monster: bool) -> void:
	var delta_v := to_pos - from_pos
	var raw_len := delta_v.length()
	var total_dist := maxf(0.6, raw_len)
	var dir := delta_v / raw_len if raw_len > 0.01 else Vector3.FORWARD
	var safe_to := from_pos + dir * total_dist

	var bullet_root := Node3D.new()
	add_child(bullet_root)
	bullet_root.look_at_from_position(from_pos, safe_to, Vector3.UP)

	var core_mesh := CapsuleMesh.new()
	core_mesh.radius = 0.026
	core_mesh.height = 0.70
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.96, 0.65, 1.0)
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var core_inst := MeshInstance3D.new()
	core_inst.mesh = core_mesh
	core_inst.material_override = core_mat
	core_inst.rotation.x = PI * 0.5
	core_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bullet_root.add_child(core_inst)

	var aura_mesh := CapsuleMesh.new()
	aura_mesh.radius = 0.058
	aura_mesh.height = 1.02
	var aura_mat := StandardMaterial3D.new()
	aura_mat.albedo_color = Color(0.98, 0.45, 0.10, 0.78) if hit_monster else Color(0.98, 0.80, 0.14, 0.72)
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var aura_inst := MeshInstance3D.new()
	aura_inst.mesh = aura_mesh
	aura_inst.material_override = aura_mat
	aura_inst.rotation.x = PI * 0.5
	aura_inst.position = Vector3(0.0, 0.0, 0.14)
	aura_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bullet_root.add_child(aura_inst)

	_bullets.append({
		"node": bullet_root,
		"start": from_pos,
		"dir": dir,
		"total_dist": total_dist,
		"traveled": 0.45,
		"speed": 74.0,
		"hit": hit_monster,
	})


func _spawn_impact_spark(pos: Vector3, hit_monster: bool) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.32
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.55, 0.18, 0.95) if hit_monster else Color(1.0, 0.94, 0.50, 0.95)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	inst.scale = Vector3.ONE * (1.35 if hit_monster else 0.75)
	add_child(inst)
	_sparks.append({"node": inst, "mat": mat, "age": 0.0})


func _clear_tracers() -> void:
	for b in _bullets:
		var node := b["node"] as Node3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_bullets.clear()
	for s in _sparks:
		var node := s["node"] as Node3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_sparks.clear()


func get_hud_state() -> Dictionary:
	var count := get_monsters_for_wave(current_wave)
	var alive_monsters := get_alive_monster_count() if _phase != WavePhase.WAITING else count
	var alive_npcs := get_alive_npc_count()
	var danger_text := ""
	var rem_prep := maxf(0.0, WAVE_PREP_SECONDS - _prep_timer)

	if _phase == WavePhase.WAITING:
		if rem_prep <= 3.0:
			danger_text = "DANGER! %d MONSTER WAVE %d DATANG DARI LANGIT!" % [count, current_wave]
		elif _wave_banner_timer > 0.0 and current_wave > 1:
			danger_text = "WAVE %d SELESAI! ISTIRAHAT 15 DETIK · WARGA %d" % [current_wave - 1, alive_npcs]
	elif _phase == WavePhase.DESCENDING:
		danger_text = "DANGER! %d MONSTER MENDARAT KE KOTA!" % count
	else:
		danger_text = "DANGER! WAVE %d · %d/%d MONSTER BERBURU!" % [current_wave, alive_monsters, count]

	return {
		"phase": _phase,
		"wave": current_wave,
		"monster_count": count,
		"alive_monsters": alive_monsters,
		"waves_cleared": waves_cleared,
		"seconds_until_arrival": rem_prep,
		"hunt_seconds_remaining": maxf(0.0, _hunt_timer),
		"elapsed_survival_seconds": elapsed_survival_seconds,
		"alive_npcs": alive_npcs,
		"total_npcs": _npc_count,
		"danger_text": danger_text,
	}


func _process(delta: float) -> void:
	for i in range(_bullets.size() - 1, -1, -1):
		var b := _bullets[i]
		var traveled := float(b["traveled"]) + float(b["speed"]) * delta
		b["traveled"] = traveled
		var total_dist := float(b["total_dist"])
		var b_node := b["node"] as Node3D
		if traveled >= total_dist:
			var end_pos: Vector3 = (b["start"] as Vector3) + (b["dir"] as Vector3) * total_dist
			_spawn_impact_spark(end_pos, bool(b["hit"]))
			if b_node != null and is_instance_valid(b_node):
				b_node.queue_free()
			_bullets.remove_at(i)
		elif b_node != null and is_instance_valid(b_node):
			b_node.global_position = (b["start"] as Vector3) + (b["dir"] as Vector3) * traveled

	for i in range(_sparks.size() - 1, -1, -1):
		var s := _sparks[i]
		var age := float(s["age"]) + delta
		s["age"] = age
		var t := age / 0.16
		var s_node := s["node"] as Node3D
		var mat := s["mat"] as StandardMaterial3D
		if t >= 1.0:
			if s_node != null and is_instance_valid(s_node):
				s_node.queue_free()
			_sparks.remove_at(i)
		else:
			if s_node != null and is_instance_valid(s_node):
				s_node.scale = Vector3.ONE * (1.0 + t * 1.9)
			if mat != null:
				mat.albedo_color.a = maxf(0.0, 0.95 * (1.0 - t))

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
					_monsters[i].begin_drop(spot, 44.0 + float(i % 6) * 3.5)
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
			var alive_now := get_alive_monster_count()
			if (_hunt_timer <= 0.0 or alive_now == 0) and _any_hero_alive:
				waves_cleared += 1
				var finished_wave := current_wave
				current_wave += 1
				_phase = WavePhase.WAITING
				_prep_timer = 0.0
				_hunt_timer = WAVE_HUNT_SECONDS
				_wave_banner_timer = 4.5
				for m in _monsters:
					m.retreat_to_sky()
				# Do NOT respawn fallen NPCs: only surviving NPCs continue to the next wave!
				wave_cleared_fx.emit(finished_wave)
				wave_hud_updated.emit(get_hud_state())

	_hud_sync_accum += delta
	if _hud_sync_accum >= 0.18:
		_hud_sync_accum = 0.0
		wave_hud_updated.emit(get_hud_state())


func _on_any_monster_landed() -> void:
	monster_landed_fx.emit()
	wave_hud_updated.emit(get_hud_state())


func _on_any_npc_flung() -> void:
	npc_flung_fx.emit()


func _on_npc_panic() -> void:
	npc_scream_fx.emit()

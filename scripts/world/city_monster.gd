extends CharacterBody3D
class_name CityMonster

signal monster_landed
signal npc_flung
signal target_flung(target_name: String)
signal monster_died(monster_id: int)

enum State {
	IDLE,
	DESCENDING,
	HUNTING,
}

const MAX_HP := 100.0

@export var chase_speed: float = 7.2
@export var turn_speed: float = 8.0
@export var attack_range: float = 2.35
@export var landing_spot: Vector3 = Vector3(0.0, 0.04, 0.0)

@onready var model_root: Node3D = $Model

var monster_id: int = 0
var hp: float = MAX_HP
var _state: State = State.IDLE
var _stride_time: float = 0.0
var _attack_cooldown: float = 0.0
var _landing_impact_timer: float = 0.0
var _current_speed: float = 0.0

var _hp_bar_pivot: Node3D = null
var _hp_bar_fill: MeshInstance3D = null
var _hp_bar_mat: StandardMaterial3D = null
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _patrol_points: Array[Vector3] = [
	Vector3(0.0, 0.05, 0.0),
	Vector3(-18.0, 0.05, 0.0),
	Vector3(0.0, 0.05, -20.0),
	Vector3(18.0, 0.05, 0.0),
	Vector3(0.0, 0.05, 20.0),
]
var _patrol_idx: int = 0
var _base_model_y: float = 0.0

var _fx_root: Node3D = null
var _shockwave_ring: MeshInstance3D = null
var _shockwave_mat: StandardMaterial3D = null
var _shockwave_age: float = 0.0
var _shockwave_active: bool = false
var _debris_items: Array[Dictionary] = []


func _ready() -> void:
	_base_model_y = model_root.position.y
	_build_hp_bar()
	reset_idle()


func _build_hp_bar() -> void:
	_hp_bar_pivot = Node3D.new()
	_hp_bar_pivot.position = Vector3(0.0, 3.85, 0.0)
	_hp_bar_pivot.visible = false
	add_child(_hp_bar_pivot)

	var bg_mesh := BoxMesh.new()
	bg_mesh.size = Vector3(1.45, 0.16, 0.03)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.06, 0.08, 0.12, 0.92)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bg := MeshInstance3D.new()
	bg.mesh = bg_mesh
	bg.material_override = bg_mat
	_hp_bar_pivot.add_child(bg)

	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(1.38, 0.10, 0.04)
	_hp_bar_mat = StandardMaterial3D.new()
	_hp_bar_mat.albedo_color = Color(0.96, 0.62, 0.04, 1.0)
	_hp_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_fill = MeshInstance3D.new()
	_hp_bar_fill.mesh = fill_mesh
	_hp_bar_fill.material_override = _hp_bar_mat
	_hp_bar_fill.position = Vector3(0.0, 0.0, 0.025)
	_hp_bar_pivot.add_child(_hp_bar_fill)


func reset_idle() -> void:
	_state = State.IDLE
	visible = false
	hp = MAX_HP
	_sync_hp_bar()
	collision_layer = 0
	collision_mask = 0
	_current_speed = 0.0
	_landing_impact_timer = 0.0
	_attack_cooldown = 0.0
	_shockwave_active = false
	if is_in_group("active_monsters"):
		remove_from_group("active_monsters")
	global_position = Vector3(landing_spot.x, 44.0, landing_spot.z)
	model_root.position.y = _base_model_y
	model_root.rotation = Vector3.ZERO
	if _fx_root != null and is_instance_valid(_fx_root):
		_fx_root.queue_free()
		_fx_root = null
	_debris_items.clear()


func begin_drop(spot: Vector3, start_height: float = 44.0) -> void:
	landing_spot = spot
	visible = true
	hp = MAX_HP
	_sync_hp_bar()
	collision_layer = 0
	collision_mask = 0
	_state = State.DESCENDING
	_current_speed = 0.0
	_landing_impact_timer = 0.0
	if is_in_group("active_monsters"):
		remove_from_group("active_monsters")
	global_position = Vector3(spot.x, start_height, spot.z)


func retreat_to_sky() -> void:
	_state = State.IDLE
	visible = false
	if _hp_bar_pivot != null:
		_hp_bar_pivot.visible = false
	collision_layer = 0
	collision_mask = 0
	if is_in_group("active_monsters"):
		remove_from_group("active_monsters")


func is_active_on_ground() -> bool:
	return _state == State.HUNTING and visible


func take_damage(amount: float) -> Dictionary:
	if _state != State.HUNTING or not visible or hp <= 0.0:
		return {"killed": false, "hp_after": hp}
	hp = maxf(0.0, hp - amount)
	_sync_hp_bar()
	var killed := hp <= 0.0
	if killed:
		_die_in_place()
	return {"killed": killed, "hp_after": hp}


func apply_remote_hit(hp_after: float) -> bool:
	if _state != State.HUNTING or not visible or hp <= 0.0:
		return false
	hp = minf(hp, maxf(0.0, hp_after))
	_sync_hp_bar()
	if hp <= 0.0:
		_die_in_place()
		return true
	return false


func _sync_hp_bar() -> void:
	if _hp_bar_pivot == null or _hp_bar_fill == null or _hp_bar_mat == null:
		return
	var ratio := clampf(hp / MAX_HP, 0.0, 1.0)
	_hp_bar_pivot.visible = (_state == State.HUNTING and visible and hp < MAX_HP and hp > 0.0)
	_hp_bar_fill.scale.x = maxf(0.01, ratio)
	_hp_bar_fill.position.x = -(1.0 - ratio) * 0.69
	_hp_bar_mat.albedo_color = Color(0.96, 0.62, 0.04, 1.0) if ratio > 0.5 else Color(0.94, 0.25, 0.25, 1.0)


func _die_in_place() -> void:
	_state = State.IDLE
	visible = false
	if _hp_bar_pivot != null:
		_hp_bar_pivot.visible = false
	collision_layer = 0
	collision_mask = 0
	if is_in_group("active_monsters"):
		remove_from_group("active_monsters")
	landing_spot = global_position
	_trigger_landing_effects()
	monster_died.emit(monster_id)


func _physics_process(delta: float) -> void:
	_update_impact_effects(delta)

	match _state:
		State.IDLE:
			return
		State.DESCENDING:
			velocity = Vector3(0.0, -58.0, 0.0)
			global_position += velocity * delta
			if global_position.y <= landing_spot.y:
				global_position = landing_spot
				velocity = Vector3.ZERO
				collision_layer = 8
				collision_mask = 1
				_state = State.HUNTING
				_landing_impact_timer = 0.4
				_current_speed = 0.0
				add_to_group("active_monsters")
				_trigger_landing_effects()
				monster_landed.emit()
		State.HUNTING:
			if _hp_bar_pivot != null and _hp_bar_pivot.visible:
				var cam := get_viewport().get_camera_3d()
				if cam != null:
					_hp_bar_pivot.look_at(cam.global_position, Vector3.UP)
			_process_hunting(delta)


func _trigger_landing_effects() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return

	if _fx_root != null and is_instance_valid(_fx_root):
		_fx_root.queue_free()
	_debris_items.clear()

	_fx_root = Node3D.new()
	_fx_root.name = "MonsterImpactFX_%s" % name
	_fx_root.global_position = Vector3(landing_spot.x, 0.045, landing_spot.z)
	parent_node.add_child(_fx_root)

	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in range(256):
		for x in range(256):
			var dx := (float(x) - 128.0) / 128.0
			var dy := (float(y) - 128.0) / 128.0
			var r := sqrt(dx * dx + dy * dy)
			if r < 0.34:
				var a := clampf((0.34 - r) * 2.1, 0.0, 0.72)
				img.set_pixel(x, y, Color(0.08, 0.09, 0.11, a))
	for i in range(14):
		var angle := (TAU / 14.0) * float(i) + randf_range(-0.15, 0.15)
		var max_r := randf_range(75.0, 122.0)
		var px := 128.0
		var py := 128.0
		var step := 0.0
		while step < max_r:
			step += 1.0
			angle += randf_range(-0.08, 0.08)
			px += cos(angle)
			py += sin(angle)
			var ix := int(px)
			var iy := int(py)
			if ix >= 2 and ix < 254 and iy >= 2 and iy < 254:
				var w := 2 if step < 48.0 else 1
				for oy in range(-w, w + 1):
					for ox in range(-w, w + 1):
						img.set_pixel(ix + ox, iy + oy, Color(0.04, 0.04, 0.05, 0.9))

	var crack_tex := ImageTexture.create_from_image(img)
	var crack_mesh := PlaneMesh.new()
	crack_mesh.size = Vector2(9.2, 9.2)
	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_texture = crack_tex
	crack_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crack_mat.roughness = 0.95
	var crack_inst := MeshInstance3D.new()
	crack_inst.mesh = crack_mesh
	crack_inst.material_override = crack_mat
	_fx_root.add_child(crack_inst)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.75
	ring_mesh.outer_radius = 1.05
	_shockwave_mat = StandardMaterial3D.new()
	_shockwave_mat.albedo_color = Color(0.86, 0.80, 0.68, 0.78)
	_shockwave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shockwave_mat.roughness = 0.9
	_shockwave_ring = MeshInstance3D.new()
	_shockwave_ring.mesh = ring_mesh
	_shockwave_ring.material_override = _shockwave_mat
	_shockwave_ring.position = Vector3(0.0, 0.04, 0.0)
	_shockwave_ring.scale = Vector3(1.0, 0.25, 1.0)
	_fx_root.add_child(_shockwave_ring)
	_shockwave_age = 0.0
	_shockwave_active = true

	var debris_mesh := BoxMesh.new()
	debris_mesh.size = Vector3(0.28, 0.16, 0.24)
	var debris_mat := StandardMaterial3D.new()
	debris_mat.albedo_color = Color(0.16, 0.17, 0.20, 1.0)
	debris_mat.roughness = 0.95
	for i in range(12):
		var a := (TAU / 12.0) * float(i) + randf_range(-0.2, 0.2)
		var chunk := MeshInstance3D.new()
		chunk.mesh = debris_mesh
		chunk.material_override = debris_mat
		chunk.position = Vector3(cos(a) * 0.75, 0.2, sin(a) * 0.75)
		var s := randf_range(0.6, 1.45)
		chunk.scale = Vector3(s, s, s)
		_fx_root.add_child(chunk)
		var speed := randf_range(4.2, 8.5)
		_debris_items.append({
			"node": chunk,
			"vel": Vector3(cos(a) * speed, randf_range(4.2, 7.6), sin(a) * speed),
			"spin": Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)),
			"settled": false,
		})


func _update_impact_effects(delta: float) -> void:
	if _shockwave_active and _shockwave_ring != null and is_instance_valid(_shockwave_ring):
		_shockwave_age += delta
		var t := minf(_shockwave_age / 0.75, 1.0)
		var sc := 1.0 + t * 11.5
		_shockwave_ring.scale = Vector3(sc, 0.25, sc)
		_shockwave_mat.albedo_color.a = 0.78 * (1.0 - t)
		if t >= 1.0:
			_shockwave_ring.visible = false
			_shockwave_active = false

	for item in _debris_items:
		if item["settled"]:
			continue
		var node := item["node"] as MeshInstance3D
		if node == null or not is_instance_valid(node):
			item["settled"] = true
			continue
		var vel := item["vel"] as Vector3
		vel.y -= 18.0 * delta
		node.position += vel * delta
		node.rotation += (item["spin"] as Vector3) * delta
		if node.position.y <= 0.08:
			node.position.y = 0.08
			item["settled"] = true
		item["vel"] = vel


func _process_hunting(delta: float) -> void:
	if _attack_cooldown > 0.0:
		_attack_cooldown -= delta

	if not is_on_floor():
		velocity.y -= _gravity * delta

	if _landing_impact_timer > 0.0:
		_landing_impact_timer = maxf(0.0, _landing_impact_timer - delta)
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		model_root.position.y = lerpf(model_root.position.y, _base_model_y - 0.35, 1.0 - exp(-18.0 * delta))
		model_root.rotation.x = lerpf(model_root.rotation.x, 0.22, 1.0 - exp(-18.0 * delta))
		return

	var target := _find_nearest_visible_target()
	var move_goal := Vector3.ZERO

	if target != null:
		move_goal = target.global_position
	else:
		move_goal = _patrol_points[_patrol_idx]
		if Vector2(move_goal.x - global_position.x, move_goal.z - global_position.z).length() < 1.5:
			_patrol_idx = (_patrol_idx + 1) % _patrol_points.size()
			move_goal = _patrol_points[_patrol_idx]

	var to_goal := Vector3(move_goal.x - global_position.x, 0.0, move_goal.z - global_position.z)
	var dist := to_goal.length()
	if dist > 0.05:
		var dir := to_goal / dist
		var target_yaw := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))
		_current_speed = lerpf(_current_speed, chase_speed, 1.0 - exp(-4.5 * delta))
		velocity.x = dir.x * _current_speed
		velocity.z = dir.z * _current_speed
	else:
		_current_speed = lerpf(_current_speed, 0.0, 1.0 - exp(-8.0 * delta))
		velocity.x = 0.0
		velocity.z = 0.0

	move_and_slide()

	var speed := Vector2(velocity.x, velocity.z).length()
	if speed > 0.3:
		_stride_time += delta * 11.0
		model_root.position.y = _base_model_y + absf(sin(_stride_time)) * 0.14
		model_root.rotation.z = sin(_stride_time) * 0.06
		model_root.rotation.x = lerpf(model_root.rotation.x, 0.08, 1.0 - exp(-10.0 * delta))
	else:
		model_root.position.y = lerpf(model_root.position.y, _base_model_y, 1.0 - exp(-10.0 * delta))
		model_root.rotation.x = lerpf(model_root.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))

	if target != null and _attack_cooldown <= 0.0:
		var target_dist := Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
		var height_diff := absf(target.global_position.y - global_position.y)
		if target_dist <= attack_range and height_diff < 3.2:
			_attack_cooldown = 0.45
			if target.has_method("fling_from"):
				target.fling_from(global_position)
				if not (target is PlayerController):
					npc_flung.emit()
				target_flung.emit(target.name)


func _find_nearest_visible_target() -> Node3D:
	var candidates: Array[Node3D] = []
	for p in get_tree().get_nodes_in_group("player"):
		if p is Node3D and p.has_method("is_active_target") and p.is_active_target():
			candidates.append(p as Node3D)
	for n in get_tree().get_nodes_in_group("npcs"):
		if n is Node3D and n.has_method("is_active_target") and n.is_active_target():
			candidates.append(n as Node3D)

	var best: Node3D = null
	var best_dist := INF
	var space_state := get_world_3d().direct_space_state
	var eye_origin := global_position + Vector3(0.0, 2.4, 0.0)

	for c in candidates:
		var d := eye_origin.distance_to(c.global_position)
		if d > 65.0 or d >= best_dist:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye_origin, c.global_position + Vector3(0.0, 1.1, 0.0), 1)
		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			best = c
			best_dist = d

	return best

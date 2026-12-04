extends CharacterBody3D
class_name NpcPedestrian

signal panic_scream_triggered

@export var walk_speed: float = 1.65
@export var flee_speed: float = 6.2
@export var turn_speed: float = 7.5
@export var waypoints: Array[Vector3] = []
@export var coat_color: Color = Color(0.22, 0.42, 0.64, 1.0)

@onready var model_root: Node3D = $Model

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _current_wp: int = 0
var _stride_time: float = 0.0
var _pause_timer: float = 0.0
var _base_model_y: float = 0.0

var _is_flung: bool = false
var _was_fleeing: bool = false
var _fling_timer: float = 0.0
var _fling_spin: Vector3 = Vector3.ZERO
var _home_pos: Vector3 = Vector3.ZERO
var _default_layer: int = 4
var _default_mask: int = 1


func _ready() -> void:
	add_to_group("npcs")
	_base_model_y = model_root.position.y
	_home_pos = global_position
	_default_layer = collision_layer
	_default_mask = collision_mask
	if waypoints.is_empty():
		waypoints = [
			global_position,
			global_position + Vector3(0.0, 0.0, 8.0),
		]
	_apply_coat_tint()


func reset_npc() -> void:
	_is_flung = false
	_was_fleeing = false
	_fling_timer = 0.0
	_pause_timer = 0.0
	_current_wp = 0
	visible = true
	collision_layer = _default_layer
	collision_mask = _default_mask
	global_position = waypoints[0] if not waypoints.is_empty() else _home_pos
	velocity = Vector3.ZERO
	rotation = Vector3.ZERO
	model_root.position.y = _base_model_y
	model_root.rotation = Vector3.ZERO


func is_active_target() -> bool:
	return visible and not _is_flung and is_inside_tree()


func fling_from(origin: Vector3) -> void:
	if _is_flung:
		return
	_is_flung = true
	collision_layer = 0
	collision_mask = 0

	var away := Vector3(global_position.x - origin.x, 0.0, global_position.z - origin.z)
	if away.length_squared() < 0.01:
		away = Vector3(1.0, 0.0, 0.5)
	away = away.normalized()

	velocity = away * 25.0 + Vector3.UP * 22.0
	_fling_spin = Vector3(randf_range(4.0, 8.0), randf_range(-5.0, 5.0), randf_range(3.0, 7.0))
	_fling_timer = 0.0
	panic_scream_triggered.emit()


func _apply_coat_tint() -> void:
	for child in model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := child as MeshInstance3D
		if mesh_inst == null or mesh_inst.mesh == null:
			continue
		for surf_idx in mesh_inst.mesh.get_surface_count():
			var mat := mesh_inst.mesh.surface_get_material(surf_idx)
			if mat is StandardMaterial3D and mat.resource_name == "Jacket":
				var tinted := mat.duplicate() as StandardMaterial3D
				tinted.albedo_color = coat_color
				mesh_inst.set_surface_override_material(surf_idx, tinted)


func _physics_process(delta: float) -> void:
	if not visible:
		return

	if _is_flung:
		_fling_timer += delta
		velocity.y -= _gravity * 0.72 * delta
		global_position += velocity * delta
		model_root.rotation += _fling_spin * delta
		if _fling_timer >= 4.5:
			visible = false
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta

	# Flee from nearest active monster in city
	var nearest_monster: Node3D = null
	var nearest_dist := INF
	for m in get_tree().get_nodes_in_group("active_monsters"):
		if m is Node3D and is_instance_valid(m) and m.visible:
			var d := Vector2(global_position.x - m.global_position.x, global_position.z - m.global_position.z).length()
			if d < nearest_dist:
				nearest_dist = d
				nearest_monster = m as Node3D

	if nearest_monster != null and nearest_dist < 40.0:
		if not _was_fleeing:
			_was_fleeing = true
			panic_scream_triggered.emit()
		var to_self := Vector3(global_position.x - nearest_monster.global_position.x, 0.0, global_position.z - nearest_monster.global_position.z)
		var flee_dir := to_self.normalized() if nearest_dist > 0.01 else Vector3.FORWARD
		var target_yaw := atan2(flee_dir.x, flee_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))
		velocity.x = flee_dir.x * flee_speed
		velocity.z = flee_dir.z * flee_speed
		move_and_slide()
		if get_slide_collision_count() > 0:
			var tangent := Vector3(-flee_dir.z, 0.0, flee_dir.x)
			velocity.x = tangent.x * flee_speed
			velocity.z = tangent.z * flee_speed
			move_and_slide()
		_animate_walk(delta, Vector2(velocity.x, velocity.z).length(), true)
		return
	else:
		_was_fleeing = false

	if _pause_timer > 0.0:
		_pause_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		move_and_slide()
		_animate_walk(delta, 0.0, false)
		return

	var target := waypoints[_current_wp]
	var to_target := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var dist := to_target.length()

	if dist < 0.45:
		_current_wp = (_current_wp + 1) % waypoints.size()
		_pause_timer = 0.65
		return

	var dir := to_target / dist
	var target_yaw := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))

	velocity.x = dir.x * walk_speed
	velocity.z = dir.z * walk_speed
	move_and_slide()

	if get_slide_collision_count() > 0:
		for i in get_slide_collision_count():
			var col := get_slide_collision(i)
			if col.get_collider() is PlayerController:
				_pause_timer = 0.9
				break

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	_animate_walk(delta, horiz_speed, false)


func _animate_walk(delta: float, speed: float, panicked: bool) -> void:
	if speed > 0.2:
		var freq := 13.5 if panicked else 7.5
		_stride_time += delta * freq
		model_root.position.y = _base_model_y + absf(sin(_stride_time)) * (0.08 if panicked else 0.045)
		model_root.rotation.z = sin(_stride_time) * (0.07 if panicked else 0.035)
	else:
		model_root.position.y = lerpf(model_root.position.y, _base_model_y, 1.0 - exp(-10.0 * delta))
		model_root.rotation.z = lerpf(model_root.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))

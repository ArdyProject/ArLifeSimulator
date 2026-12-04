extends CharacterBody3D
class_name PlayerController

signal player_flung
signal footstep_stepped(is_sprinting: bool)
signal weapon_fired(origin: Vector3, dir: Vector3)

@export_group("Movement")
@export var walk_speed: float = 4.8
@export var sprint_speed: float = 7.2
@export var jump_velocity: float = 5.4
@export var ground_acceleration: float = 14.0
@export var ground_deceleration: float = 16.0
@export var air_control: float = 4.0

@export_group("Camera & ViewModel")
@export var mouse_sensitivity: float = 0.0022
@export var touch_sensitivity: float = 0.0038
@export var sensitivity_multiplier: float = 1.0
@export var camera_smoothing: float = 26.0
@export var min_pitch_deg: float = -82.0
@export var max_pitch_deg: float = 82.0
@export var invert_y: bool = false

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var viewmodel: Node3D = $Head/Camera3D/ViewModel
@onready var left_arm_pivot: Node3D = $Head/Camera3D/ViewModel/LeftArmPivot
@onready var right_arm_pivot: Node3D = $Head/Camera3D/ViewModel/RightArmPivot
@onready var muzzle_flash: MeshInstance3D = $Head/Camera3D/ViewModel/RightArmPivot/MuzzleFlash

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _touch_move_input: Vector2 = Vector2.ZERO
var _touch_sprinting: bool = false
var _jump_requested: bool = false
var _is_firing_input: bool = false
var _shoot_cooldown: float = 0.0
var _recoil_kick: float = 0.0
var _muzzle_flash_timer: float = 0.0

var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _current_yaw: float = 0.0
var _current_pitch: float = 0.0

var _bob_time: float = 0.0
var _idle_time: float = 0.0
var _left_arm_base_pos: Vector3
var _right_arm_base_pos: Vector3
var _left_arm_base_rot: Vector3
var _right_arm_base_rot: Vector3
var _base_cam_y: float = 0.0

var _is_flung: bool = false
var _fling_elapsed: float = 0.0
var _flung_notified: bool = false
var _earthquake_timer: float = 0.0
var _gameplay_active: bool = false
var _footstep_timer: float = 0.0
var _spawn_origin: Vector3 = Vector3(0.0, 0.15, 22.0)


func _ready() -> void:
	add_to_group("player")
	_spawn_origin = global_position
	_current_yaw = rotation.y
	_target_yaw = rotation.y
	_current_pitch = head.rotation.x
	_target_pitch = head.rotation.x
	_base_cam_y = camera.position.y
	_left_arm_base_pos = left_arm_pivot.position
	_right_arm_base_pos = right_arm_pivot.position
	_left_arm_base_rot = left_arm_pivot.rotation
	_right_arm_base_rot = right_arm_pivot.rotation


func set_gameplay_active(active: bool) -> void:
	_gameplay_active = active
	if not active:
		_touch_move_input = Vector2.ZERO
		_touch_sprinting = false
		_jump_requested = false


func reset_for_new_run() -> void:
	_is_flung = false
	_fling_elapsed = 0.0
	_flung_notified = false
	_earthquake_timer = 0.0
	_footstep_timer = 0.0
	collision_mask = 1
	global_position = _spawn_origin
	velocity = Vector3.ZERO
	_target_yaw = 0.0
	_current_yaw = 0.0
	_target_pitch = 0.0
	_current_pitch = 0.0
	rotation = Vector3.ZERO
	head.rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	left_arm_pivot.position = _left_arm_base_pos
	right_arm_pivot.position = _right_arm_base_pos
	left_arm_pivot.rotation = _left_arm_base_rot
	right_arm_pivot.rotation = _right_arm_base_rot
	_touch_move_input = Vector2.ZERO
	_touch_sprinting = false
	_jump_requested = false
	_is_firing_input = false
	_shoot_cooldown = 0.0
	_recoil_kick = 0.0
	_muzzle_flash_timer = 0.0
	if muzzle_flash != null:
		muzzle_flash.visible = false
	if viewmodel != null:
		viewmodel.visible = true


func is_active_target() -> bool:
	return _gameplay_active and not _is_flung


func set_spectating_view(spectating: bool) -> void:
	if viewmodel != null:
		viewmodel.visible = not spectating


func set_firing(active: bool) -> void:
	_is_firing_input = active


func get_muzzle_world_pos() -> Vector3:
	if muzzle_flash != null:
		return muzzle_flash.global_position
	return camera.global_position


func set_skin_color(jacket_col: Color, accent_col: Color = Color(0.22, 0.74, 0.97, 1)) -> void:
	var left_sleeve := left_arm_pivot.get_node_or_null("Sleeve") as MeshInstance3D
	if left_sleeve != null and left_sleeve.material_override is StandardMaterial3D:
		(left_sleeve.material_override as StandardMaterial3D).albedo_color = jacket_col
	var right_sleeve := right_arm_pivot.get_node_or_null("Sleeve") as MeshInstance3D
	if right_sleeve != null and right_sleeve.material_override is StandardMaterial3D:
		(right_sleeve.material_override as StandardMaterial3D).albedo_color = jacket_col
	var strip := right_arm_pivot.get_node_or_null("BlasterStrip") as MeshInstance3D
	if strip != null and strip.material_override is StandardMaterial3D:
		var mat := strip.material_override as StandardMaterial3D
		mat.albedo_color = accent_col
		mat.emission = accent_col


func get_yaw() -> float:
	return _current_yaw


func get_horiz_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func is_flung_state() -> bool:
	return _is_flung


func trigger_landing_shake() -> void:
	_earthquake_timer = 0.95


func fling_from(origin: Vector3) -> void:
	if _is_flung:
		return
	_is_flung = true
	_fling_elapsed = 0.0
	_flung_notified = false
	collision_mask = 0

	var away := Vector3(global_position.x - origin.x, 0.0, global_position.z - origin.z)
	if away.length_squared() < 0.01:
		away = Vector3(0.0, 0.0, 1.0)
	away = away.normalized()

	velocity = away * 28.0 + Vector3.UP * 24.0


func _unhandled_input(event: InputEvent) -> void:
	if not _gameplay_active or _is_flung:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var y_sign := -1.0 if invert_y else 1.0
		_target_yaw -= motion.relative.x * mouse_sensitivity * sensitivity_multiplier
		_target_pitch = clampf(
			_target_pitch - motion.relative.y * mouse_sensitivity * sensitivity_multiplier * y_sign,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)


func set_move_input(dir: Vector2) -> void:
	_touch_move_input = dir.limit_length(1.0)


func add_look_delta(delta_px: Vector2) -> void:
	if _is_flung:
		return
	var y_sign := -1.0 if invert_y else 1.0
	_target_yaw -= delta_px.x * touch_sensitivity * sensitivity_multiplier
	_target_pitch = clampf(
		_target_pitch - delta_px.y * touch_sensitivity * sensitivity_multiplier * y_sign,
		deg_to_rad(min_pitch_deg),
		deg_to_rad(max_pitch_deg)
	)


func set_sprinting(active: bool) -> void:
	_touch_sprinting = active


func request_jump() -> void:
	_jump_requested = true


func set_sensitivity_multiplier(value: float) -> void:
	sensitivity_multiplier = clampf(value, 0.25, 2.5)


func set_invert_y(enabled: bool) -> void:
	invert_y = enabled


func _process(delta: float) -> void:
	if _is_flung:
		_fling_elapsed += delta
		# Dramatic POV tumble looking back toward the shrinking city below
		head.rotation.x = lerpf(head.rotation.x, deg_to_rad(-32.0), 1.0 - exp(-3.5 * delta))
		camera.rotation.z = sin(_fling_elapsed * 4.5) * 0.22
		rotation.y += delta * 0.85
		left_arm_pivot.position = _left_arm_base_pos + Vector3(-0.04, 0.14, -0.05)
		right_arm_pivot.position = _right_arm_base_pos + Vector3(0.04, 0.14, -0.05)
		if not _flung_notified and _fling_elapsed >= 2.4:
			_flung_notified = true
			player_flung.emit()
		return

	var blend := 1.0 - exp(-camera_smoothing * delta)
	_current_yaw = lerp_angle(_current_yaw, _target_yaw, blend)
	_current_pitch = lerpf(_current_pitch, _target_pitch, blend)

	var shake_x := 0.0
	var shake_z := 0.0
	var shake_pos_y := 0.0
	if _earthquake_timer > 0.0:
		_earthquake_timer = maxf(0.0, _earthquake_timer - delta)
		var decay := _earthquake_timer / 0.95
		var amp := decay * decay * 0.14
		shake_x = sin(_earthquake_timer * 65.0) * amp
		shake_z = cos(_earthquake_timer * 53.0) * amp
		shake_pos_y = sin(_earthquake_timer * 78.0) * amp * 0.7

	rotation.y = _current_yaw
	head.rotation.x = _current_pitch + shake_x
	camera.rotation.z = lerpf(camera.rotation.z, shake_z, 1.0 - exp(-18.0 * delta))

	_shoot_cooldown = maxf(0.0, _shoot_cooldown - delta)
	var wants_fire := _gameplay_active and not _is_flung and (
		_is_firing_input
		or Input.is_key_pressed(KEY_F)
		or (Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	)
	if wants_fire and _shoot_cooldown <= 0.0:
		_shoot_cooldown = 0.125
		_recoil_kick = 1.0
		_muzzle_flash_timer = 0.05
		if muzzle_flash != null:
			muzzle_flash.visible = true
		var aim_dir := -camera.global_transform.basis.z.normalized()
		weapon_fired.emit(camera.global_position, aim_dir)

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer = maxf(0.0, _muzzle_flash_timer - delta)
		if _muzzle_flash_timer <= 0.0 and muzzle_flash != null:
			muzzle_flash.visible = false
	_recoil_kick = maxf(0.0, _recoil_kick - delta * 8.5)

	_update_viewmodel(delta, shake_pos_y)


func _update_viewmodel(delta: float, shake_pos_y: float = 0.0) -> void:
	_idle_time += delta
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var move_factor := clampf(horiz_speed / walk_speed, 0.0, 1.5)

	if is_on_floor() and horiz_speed > 0.25:
		var freq := 8.5 + (move_factor - 1.0) * 3.5
		_bob_time += delta * freq
	else:
		_bob_time += delta * 1.5

	var swing := sin(_bob_time) * 0.14 * minf(move_factor, 1.35)
	var bob_y := absf(cos(_bob_time)) * 0.022 * minf(move_factor, 1.35)
	var bob_x := cos(_bob_time * 0.5) * 0.012 * minf(move_factor, 1.35)
	var breathe := sin(_idle_time * 2.0) * 0.006
	var air_offset := -0.025 if not is_on_floor() else 0.0

	var vm_blend := 1.0 - exp(-14.0 * delta)

	var target_cam_y := _base_cam_y + bob_y * 0.65 + shake_pos_y
	camera.position.y = lerpf(camera.position.y, target_cam_y, vm_blend)

	var target_left_pos := _left_arm_base_pos + Vector3(bob_x, breathe + bob_y + air_offset, swing * 0.28)
	var target_right_pos := _right_arm_base_pos + Vector3(bob_x * 0.5, breathe * 0.6 + bob_y * 0.5 + air_offset, -swing * 0.14 + _recoil_kick * 0.065)
	var target_left_rot := _left_arm_base_rot + Vector3(swing * 1.35, 0.0, 0.0)
	var target_right_rot := _right_arm_base_rot + Vector3(-swing * 0.45 + _recoil_kick * 0.12, 0.0, 0.0)

	left_arm_pivot.position = left_arm_pivot.position.lerp(target_left_pos, vm_blend)
	right_arm_pivot.position = right_arm_pivot.position.lerp(target_right_pos, 1.0 - exp(-22.0 * delta))
	left_arm_pivot.rotation = left_arm_pivot.rotation.lerp(target_left_rot, vm_blend)
	right_arm_pivot.rotation = right_arm_pivot.rotation.lerp(target_right_rot, 1.0 - exp(-22.0 * delta))


func _physics_process(delta: float) -> void:
	if not _gameplay_active:
		return

	if _is_flung:
		velocity.y -= _gravity * 0.65 * delta
		global_position += velocity * delta
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta

	var wants_jump := _jump_requested or Input.is_action_just_pressed("jump")
	_jump_requested = false
	if wants_jump and is_on_floor():
		velocity.y = jump_velocity

	var kb_input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move_input := _touch_move_input if _touch_move_input.length_squared() > 0.001 else kb_input
	move_input = move_input.limit_length(1.0)

	var is_sprinting := (_touch_sprinting or Input.is_action_pressed("sprint")) and move_input.length() > 0.1
	var target_speed := sprint_speed if is_sprinting else walk_speed

	var move_dir := (transform.basis * Vector3(move_input.x, 0.0, move_input.y)).normalized()
	var target_vx := move_dir.x * target_speed if move_dir.length_squared() > 0.0 else 0.0
	var target_vz := move_dir.z * target_speed if move_dir.length_squared() > 0.0 else 0.0

	var accel := ground_acceleration if move_dir.length_squared() > 0.0 else ground_deceleration
	if not is_on_floor():
		accel = air_control

	var horiz_blend := 1.0 - exp(-accel * delta)
	velocity.x = lerpf(velocity.x, target_vx, horiz_blend)
	velocity.z = lerpf(velocity.z, target_vz, horiz_blend)

	move_and_slide()

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.55:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			footstep_stepped.emit(is_sprinting)
			_footstep_timer = 0.29 if is_sprinting else 0.44
	else:
		_footstep_timer = 0.08

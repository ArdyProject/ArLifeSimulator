extends Node3D
class_name RemotePlayerAvatar

var _avatar_scene: PackedScene = preload("res://assets/models/player_avatar.glb")
var _model: Node3D = null
var _name_label: Label3D = null

var _target_pos: Vector3 = Vector3(0.0, 0.15, 22.0)
var _target_yaw: float = 0.0
var _target_speed: float = 0.0
var _is_flung: bool = false
var _current_skin: String = ""
var _walk_t: float = 0.0


func _ready() -> void:
	visible = false
	_model = _avatar_scene.instantiate() as Node3D
	add_child(_model)

	_name_label = Label3D.new()
	_name_label.position = Vector3(0.0, 2.25, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 42
	_name_label.modulate = Color(0.75, 1.0, 0.85, 1.0)
	add_child(_name_label)


func apply_skin(skin_id: String) -> void:
	if _current_skin == skin_id or _model == null:
		return
	_current_skin = skin_id
	var pal := ArLifeTheme.get_skin_palette(skin_id)
	_recolor_recursive(_model, pal["jacket"], pal["accent"])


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


func sync_pose(pose: Dictionary) -> void:
	if not visible:
		visible = true
		global_position = Vector3(float(pose.get("x", 0.0)), float(pose.get("y", 0.15)), float(pose.get("z", 22.0)))
	_target_pos = Vector3(float(pose.get("x", 0.0)), float(pose.get("y", 0.15)), float(pose.get("z", 22.0)))
	_target_yaw = float(pose.get("yaw", 0.0))
	_target_speed = float(pose.get("spd", 0.0))
	_is_flung = bool(pose.get("fl", false))
	if _name_label != null:
		_name_label.text = str(pose.get("name", "Teman"))
	apply_skin(str(pose.get("skin", "crimson")))


func _process(delta: float) -> void:
	if not visible:
		return
	global_position = global_position.lerp(_target_pos, clampf(delta * 14.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, _target_yaw + PI, clampf(delta * 14.0, 0.0, 1.0))
	if _model != null:
		if _is_flung:
			_model.rotation.x += delta * 5.0
			_model.rotation.z += delta * 3.5
		else:
			_model.rotation.x = 0.0
			_model.rotation.z = 0.0
			if _target_speed > 0.4:
				_walk_t += delta * (7.5 + _target_speed * 0.6)
				_model.position.y = absf(sin(_walk_t)) * 0.08
			else:
				_model.position.y *= 0.85

extends Node3D
## Полноценный персонаж на турнике: висит на высокой перекладине двумя руками
## и плавно подтягивается (тело идёт вверх, локти сгибаются), затем опускается.
## Поза скелета применяется напрямую, чтобы её не перезаписывала Idle-анимация.

const MODEL_PATH := "res://assets/models/geroy.glb"

@export var hang_height: float = 0.459
@export var pull_height: float = 0.419
@export var pull_duration: float = 1.0

var _model: Node3D
var _skeleton: Skeleton3D
var _pose: PullUpPose = PullUpPose.new()
var _home := Vector3.ZERO
var _current_pull := 0.0
var _anim_active := false
var _anim_time := 0.0
var _placed := false


func _ready() -> void:
	_model = load(MODEL_PATH).instantiate() as Node3D
	add_child(_model)
	_skeleton = _find_skeleton(_model)
	var animations := _find_animations(_model)
	if animations != null:
		animations.active = false
	if _pose == null:
		_pose = PullUpPose.new()


func _find_skeleton(n: Node) -> Skeleton3D:
	var list := n.find_children("*", "Skeleton3D", true, false)
	return list[0] as Skeleton3D if list.size() > 0 else null


func _find_animations(n: Node) -> AnimationPlayer:
	var list := n.find_children("*", "AnimationPlayer", true, false)
	return list[0] as AnimationPlayer if list.size() > 0 else null


## Поставить персонажа в локальную точку под перекладиной (в системе турника).
func place(local_pos: Vector3) -> void:
	_home = local_pos
	_placed = true
	_update_transform()
	if _skeleton != null:
		_pose.pull_amount = _current_pull
		_pose.apply(_skeleton)


func start_pull(duration: float = -1.0) -> void:
	_anim_time = 0.0
	if duration > 0.0:
		pull_duration = duration
	_anim_active = true


func reset_hang() -> void:
	_anim_active = false
	_current_pull = 0.0
	if _pose != null:
		_pose.pull_amount = 0.0
		if _skeleton != null:
			_pose.apply(_skeleton)
	_update_transform()


func _update_transform() -> void:
	if not _placed:
		return
	# Небольшая дуга корпусом назад в середине подтягивания удерживает кисти
	# на перекладине, пока локти сгибаются.
	var z_offset := _pose.body_z_offset
	z_offset -= 0.155 * sin(PI * _current_pull)
	z_offset -= 0.02 * _current_pull
	position = _home + Vector3(0.0, hang_height + _current_pull * pull_height, z_offset)


func _process(delta: float) -> void:
	if not _placed:
		return
	if _anim_active:
		_anim_time += delta
		var u := clampf(_anim_time / maxf(pull_duration, 0.1), 0.0, 1.0)
		if u < 0.45:
			_current_pull = smoothstep(0.0, 1.0, u / 0.45)
		elif u < 0.55:
			_current_pull = 1.0
		else:
			_current_pull = 1.0 - smoothstep(0.0, 1.0, (u - 0.55) / 0.45)
		if u >= 1.0:
			_anim_active = false
			_current_pull = 0.0
	_update_transform()
	if _pose != null and _skeleton != null:
		_pose.pull_amount = _current_pull
		_pose.apply(_skeleton)


## Для отладки/рендера: зафиксировать степень подтягивания 0..1.
func debug_set_pull(value: float) -> void:
	_anim_active = false
	_current_pull = clampf(value, 0.0, 1.0)
	if _pose != null:
		_pose.pull_amount = _current_pull
		if _skeleton != null:
			_pose.apply(_skeleton)
	_update_transform()


class PullUpPose extends RefCounted:
	var pull_amount := 0.0
	var arm_raise_deg := 160.0
	var arm_converge_deg := 6.0
	var elbow_bend_deg := 140.0
	var body_z_offset := -0.14

	func apply(skeleton: Skeleton3D) -> void:
		if skeleton == null:
			return
		var pull := clampf(pull_amount, 0.0, 1.0)
		var raise_deg := arm_raise_deg
		var converge_deg := arm_converge_deg
		var elbow_deg := elbow_bend_deg * pull
		for side in ["L", "R"]:
			var turn_sign := -1.0 if side == "L" else 1.0
			for bone_name in ["upper_arm." + side, "forearm." + side]:
				var bone := skeleton.find_bone(bone_name)
				if bone < 0:
					continue
				var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
				var offset := Quaternion.IDENTITY
				if bone_name.begins_with("upper_arm."):
					offset = Quaternion(Vector3.UP, deg_to_rad(converge_deg * turn_sign))
					offset *= Quaternion(Vector3.RIGHT, deg_to_rad(-raise_deg))
				elif elbow_deg > 0.01:
					var bend_axis := (rest.inverse() * Vector3.RIGHT).normalized()
					offset = Quaternion(bend_axis, deg_to_rad(elbow_deg))
				skeleton.set_bone_pose_rotation(bone, (offset * rest).normalized())
		# Ноги слегка сгибаются в коленях при подтягивании.
		for side in ["L", "R"]:
			var thigh := skeleton.find_bone("thigh." + side)
			var shin := skeleton.find_bone("shin." + side)
			if thigh < 0 or shin < 0:
				continue
			var thigh_rest := skeleton.get_bone_rest(thigh).basis.get_rotation_quaternion()
			var shin_rest := skeleton.get_bone_rest(shin).basis.get_rotation_quaternion()
			var thigh_rot := Quaternion(Vector3.RIGHT, deg_to_rad(-18.0 * pull)) * thigh_rest
			skeleton.set_bone_pose_rotation(thigh, thigh_rot.normalized())
			var bend_axis := (thigh_rest.inverse() * Vector3.RIGHT).normalized()
			var shin_rot := Quaternion(bend_axis, deg_to_rad(32.0 * pull)) * shin_rest
			skeleton.set_bone_pose_rotation(shin, shin_rot.normalized())

class_name BodyView
extends Node3D
## Тело героя (торс и ноги) на игроке: видно, когда смотришь вниз.
## Корень — инстанс geroy.glb: видимый меш — торс и ноги, для тени добавлена
## полная модель с головой и руками (SHADOWS_ONLY). Скелет и Idle/Walk общие,
## в воздухе ноги процедурно поджимаются (прыжок/падение).

const BODY_MESH: ArrayMesh = preload("res://assets/models/geroy_body_mesh.res")
const IDLE := &"Idle"
const WALK := &"Walk"
const BLEND_TIME := 0.15
const AIR_BLEND_SPEED := 8.0
const JUMP_REFERENCE_SPEED := 4.8

@onready var _skeleton: Skeleton3D = $GeroyRig/Skeleton3D
@onready var _mesh: MeshInstance3D = $GeroyRig/Skeleton3D/Geroy
@onready var _animations: AnimationPlayer = $AnimationPlayer

var _current_animation := &""
var _air_weight := 0.0
var _air_target := 0.0
var _tuck := 0.0
var _pose: BodyPose


func _ready() -> void:
	# тень от полной модели: голова и руки остаются на силуэте
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	shadow.mesh = _mesh.mesh
	shadow.skin = _mesh.skin
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_skeleton.add_child(shadow)
	shadow.skeleton = _mesh.skeleton

	_mesh.mesh = BODY_MESH
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for animation_name in [IDLE, WALK]:
		var animation := _animations.get_animation(animation_name)
		if animation != null:
			animation.loop_mode = Animation.LOOP_LINEAR

	_pose = BodyPose.new()
	_skeleton.add_child(_pose)
	play_idle()


func _process(delta: float) -> void:
	_air_weight = move_toward(_air_weight, _air_target, delta * AIR_BLEND_SPEED)
	_pose.air_weight = _air_weight
	_pose.tuck = _tuck


func play_idle() -> void:
	_play(IDLE, 1.0)


func play_walk(speed_scale: float) -> void:
	_play(WALK, speed_scale)


## Подтягивание на турнике: ноги слегка поджимаются вместе с корпусом.
func set_pullup(amount: float) -> void:
	if _pose != null:
		_pose.pullup_amount = clampf(amount, 0.0, 1.0)


## Состояние в воздухе: в прыжке ноги поджимаются, при падении — чуть согнуты.
func set_air_state(on_floor: bool, vertical_speed: float) -> void:
	_air_target = 0.0 if on_floor else 1.0
	_tuck = clampf(vertical_speed / JUMP_REFERENCE_SPEED, 0.0, 1.0)


func _play(animation_name: StringName, speed_scale: float) -> void:
	if not _animations.has_animation(animation_name):
		return
	if _current_animation != animation_name:
		_current_animation = animation_name
		_animations.play(animation_name, BLEND_TIME)
	_animations.speed_scale = speed_scale


## Поджимает ноги в воздухе поверх Idle/Walk (действует и на тень).
class BodyPose extends SkeletonModifier3D:
	var air_weight := 0.0
	var tuck := 0.0
	var pullup_amount := 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		if air_weight <= 0.001 and pullup_amount <= 0.001:
			return
		var skeleton := get_skeleton()
		if skeleton == null:
			return
		var thigh_forward_deg := lerpf(14.0, 38.0, tuck) * air_weight + pullup_amount * 32.0
		var shin_bend_deg := lerpf(24.0, 62.0, tuck) * air_weight + pullup_amount * 48.0
		for side in ["L", "R"]:
			var thigh := skeleton.find_bone("thigh." + side)
			var shin := skeleton.find_bone("shin." + side)
			if thigh < 0 or shin < 0:
				continue
			var thigh_rot := skeleton.get_bone_pose_rotation(thigh)
			thigh_rot = Quaternion(Vector3.RIGHT, deg_to_rad(-thigh_forward_deg)) * thigh_rot
			skeleton.set_bone_pose_rotation(thigh, thigh_rot.normalized())
			var thigh_rest := skeleton.get_bone_rest(thigh).basis.get_rotation_quaternion()
			var bend_axis := (thigh_rest.inverse() * Vector3.RIGHT).normalized()
			var shin_rot := skeleton.get_bone_pose_rotation(shin)
			shin_rot = Quaternion(bend_axis, deg_to_rad(shin_bend_deg)) * shin_rot
			skeleton.set_bone_pose_rotation(shin, shin_rot.normalized())

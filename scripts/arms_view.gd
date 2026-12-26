class_name ArmsView
extends Node3D
## Руки героя перед камерой (вид от первого лица).
## Корень — инстанс geroy.glb: от меша остаются только руки, скелет и анимации
## Idle/Walk — те же, что у модели героя.
## Позы «турник» и «потягивание» двигают весь блок рук вперёд-вверх и слегка
## уменьшают его, чтобы руки не проваливались в камеру гигантскими рукавами.

const ARMS_MESH: ArrayMesh = preload("res://assets/models/geroy_arms_mesh.res")
const IDLE := &"Idle"
const WALK := &"Walk"
const BLEND_TIME := 0.15

## Подъём плеч вперёд (градусы от «висячей» позы).
@export var arm_raise_deg: float = 72.0
## Сведение рук к центру кадра, градусы.
@export var arm_converge_deg: float = 14.0
## Доля маха рук из анимации: 0 — руки неподвижны, 1 — полный мах.
@export_range(0.0, 1.0, 0.05) var swing_scale: float = 0.25
## На сколько метров руки опускаются вниз при скрытии (в системе камеры).
@export var hide_drop: float = 0.9
## На сколько метров руки отводятся назад при скрытии (к зрителю — уходят из кадра).
@export var hide_back: float = 0.12
## Скорость плавного опускания/подъёма рук (доля в секунду).
@export var hide_speed: float = 6.0

@onready var _skeleton: Skeleton3D = $GeroyRig/Skeleton3D
@onready var _mesh: MeshInstance3D = $GeroyRig/Skeleton3D/Geroy
@onready var _animations: AnimationPlayer = $AnimationPlayer

var _current_animation := &""
var _base_position := Vector3.ZERO
var _hide_amount := 0.0
var _hide_target := 0.0
var _pose: ArmsPose
var _pose_time := 0.0


func _ready() -> void:
	_base_position = position
	_mesh.mesh = ARMS_MESH
	_mesh.layers = 2  # слой рук: рендерится только ViewmodelCamera поверх всего мира
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for animation_name in [IDLE, WALK]:
		var animation := _animations.get_animation(animation_name)
		if animation != null:
			animation.loop_mode = Animation.LOOP_LINEAR

	_pose = ArmsPose.new()
	_pose.arm_raise_deg = arm_raise_deg
	_pose.arm_converge_deg = arm_converge_deg
	_pose.swing_scale = swing_scale
	_skeleton.add_child(_pose)
	play_idle()


## Поза на турнике: weight — плавно поднять руки к перекладине,
## amount — подтягивание (0 — висишь, 1 — подтянулся), stretch — потягивание после сна.
func set_pullup(weight: float, amount: float, stretch: float = 0.0) -> void:
	if _pose == null:
		return
	_pose.pullup_weight = clampf(weight, 0.0, 1.0)
	_pose.pullup_amount = clampf(amount, 0.0, 1.0)
	_pose.stretch_amount = clampf(stretch, 0.0, 1.0)


func _process(delta: float) -> void:
	_pose_time += delta
	if not is_equal_approx(_hide_amount, _hide_target):
		_hide_amount = move_toward(_hide_amount, _hide_target, delta * hide_speed)
	var hide_eased := smoothstep(0.0, 1.0, _hide_amount)
	var pos := _base_position + Vector3(0.0, -hide_eased * hide_drop, hide_eased * hide_back)
	var scale_factor := 1.0
	if _pose != null:
		var pull_weight := _pose.pullup_weight
		if pull_weight > 0.001:
			# Руки на перекладине: при подтягивании камера идёт вверх, а кисти
			# относительно кадра опускаются — как будто тело подтянулось к рукам.
			var pull_amount := _pose.pullup_amount
			var pull_y := (0.34 - 0.24 * pull_amount) * pull_weight
			pos += Vector3(0.0, pull_y, -0.30 * pull_weight)
			scale_factor *= lerpf(1.0, 0.62, pull_weight)
		var stretch := _pose.stretch_amount
		if stretch > 0.001:
			var sway := sin(_pose_time * 3.2) * 0.015 * stretch
			pos += Vector3(0.0, (0.36 + sway) * stretch, -0.28 * stretch)
			scale_factor *= lerpf(1.0, 0.65, stretch)
	position = pos
	scale = Vector3.ONE * scale_factor


## Куда двигать руки: 0 — обычная поза перед камерой, 1 — плавно опущены вниз.
func set_hidden_target(target: float) -> void:
	_hide_target = clampf(target, 0.0, 1.0)


func play_idle() -> void:
	_play(IDLE, 1.0)


func play_walk(speed_scale: float) -> void:
	_play(WALK, speed_scale)


func _play(animation_name: StringName, speed_scale: float) -> void:
	if not _animations.has_animation(animation_name):
		return
	if _current_animation != animation_name:
		_current_animation = animation_name
		_animations.play(animation_name, BLEND_TIME)
	_animations.speed_scale = speed_scale


## Поднимает руки перед камерой поверх анимации: постоянный наклон плеч
## плюс приглушённый мах из Idle/Walk, чтобы кисти не улетали через весь экран.
class ArmsPose extends SkeletonModifier3D:
	var arm_raise_deg := 72.0
	var arm_converge_deg := 14.0
	var swing_scale := 0.25
	var pullup_weight := 0.0
	var pullup_amount := 0.0
	var stretch_amount := 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		if skeleton == null:
			return
		var raise_deg := arm_raise_deg
		var converge_deg := arm_converge_deg
		if pullup_weight > 0.001:
			raise_deg = lerpf(raise_deg, 84.0, pullup_weight)
			converge_deg = lerpf(converge_deg, 6.0, pullup_weight)
		if stretch_amount > 0.001:
			raise_deg = lerpf(raise_deg, 86.0, stretch_amount)
			converge_deg = lerpf(converge_deg, 0.0, stretch_amount)
		for side in ["L", "R"]:
			var turn_sign := -1.0 if side == "L" else 1.0
			for bone_name in ["upper_arm." + side, "forearm." + side]:
				var bone := skeleton.find_bone(bone_name)
				if bone < 0:
					continue
				var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
				var delta := (skeleton.get_bone_pose_rotation(bone) * rest.inverse()).normalized()
				delta = Quaternion.IDENTITY.slerp(delta, swing_scale)
				var offset := Quaternion.IDENTITY
				if bone_name.begins_with("upper_arm."):
					offset = Quaternion(Vector3.UP, deg_to_rad(converge_deg * turn_sign))
					offset *= Quaternion(Vector3.RIGHT, deg_to_rad(-raise_deg))
				skeleton.set_bone_pose_rotation(bone, (offset * delta * rest).normalized())

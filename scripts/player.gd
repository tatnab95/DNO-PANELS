extends CharacterBody3D
## Игрок от первого лица: ходьба/бег, прыжок, обзор мышью, покачивание камеры.
## Видны руки перед камерой и собственное тело (торс, ноги) при взгляде вниз.
## X — плавно убрать руки «в карманы» / вернуть; при взгляде вверх руки сами плавно опускаются.
## Ввод с клавиатуры и мыши сочетается с внешним управлением (виртуальный джойстик,
## тач-кнопки, зона обзора) через set_move_input(), set_run_pressed(),
## request_jump(), rotate_view() и set_arms_in_pockets().

@export_group("Движение")
@export var walk_speed: float = 4.0
@export var run_speed: float = 6.5
@export var jump_velocity: float = 4.8
@export var ground_acceleration: float = 30.0
@export var air_acceleration: float = 10.0
## Максимальная высота бордюра/ступеньки, на которую игрок заходит без прыжка.
@export var max_step_height: float = 0.35

@export_group("Камера")
@export var mouse_sensitivity: float = 0.0025
@export_range(1.0, 89.0, 0.5) var pitch_limit_deg: float = 85.0

@export_group("Покачивание камеры")
@export var head_bob_amplitude: float = 0.03
@export var head_bob_frequency: float = 8.0
@export var head_bob_smoothing: float = 8.0

@export_group("Руки")
## При взгляде вверх руки начинают плавно опускаться с этого угла (градусы вверх).
@export_range(0.0, 89.0, 1.0) var arms_hide_start_deg: float = 25.0
## На этом угле руки уже полностью опущены.
@export_range(1.0, 89.0, 1.0) var arms_hide_end_deg: float = 55.0

const MOVE_EPSILON := 0.5
const HEAD_BOB_SIDE_RATIO := 0.6
const STEP_PROBE_EXTRA := 0.35
const STEP_PROBE_STEP := 0.05

@onready var _body: BodyView = $Body
@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _arms: ArmsView = $Head/Camera3D/Arms

var _external_move := Vector2.ZERO
var _external_run := false
var _jump_requested := false
var _arms_in_pockets := false
var _pitch := 0.0
var _bob_phase := 0.0
var _bob_weight := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_arms_pose()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_view(event.relative.x * mouse_sensitivity, event.relative.y * mouse_sensitivity)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_X:
		toggle_arms_in_pockets()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var wish_velocity := _get_wish_velocity(_read_move_input())
	var was_on_floor := is_on_floor()
	var acceleration := ground_acceleration if was_on_floor else air_acceleration
	var horizontal := Vector2(velocity.x, velocity.z).move_toward(
		Vector2(wish_velocity.x, wish_velocity.z), acceleration * delta
	)
	velocity.x = horizontal.x
	velocity.z = horizontal.y

	var wants_jump := _jump_requested or Input.is_action_just_pressed("jump")
	_jump_requested = false
	if wants_jump and was_on_floor:
		velocity.y = jump_velocity

	move_and_slide()

	if was_on_floor and is_on_wall() and velocity.y <= 0.0:
		_try_step_up(wish_velocity * delta)

	_update_view_animation()
	_body.set_air_state(is_on_floor(), velocity.y)


func _process(delta: float) -> void:
	_update_head_bob(delta)


func _read_move_input() -> Vector2:
	var keyboard := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if keyboard != Vector2.ZERO:
		return keyboard
	return _external_move


func _get_wish_velocity(input: Vector2) -> Vector3:
	var direction := transform.basis * Vector3(input.x, 0.0, input.y)
	direction.y = 0.0
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	var speed := run_speed if _is_running() else walk_speed
	return direction * speed


func _is_running() -> bool:
	return _external_run or Input.is_action_pressed("run")


func _try_step_up(motion: Vector3) -> void:
	motion.y = 0.0
	var motion_length := motion.length()
	if motion_length < 0.000001:
		return
	var up := Vector3.UP * max_step_height
	if test_move(global_transform, up):
		return

	# Поднимаем капсулу на высоту шага и ищем впереди ровную площадку:
	# сначала на расстоянии обычного движения, затем дальше на радиус капсулы,
	# чтобы центр тяжести оказался над верхней гранью ступеньки.
	var raised := global_transform.translated(up)
	var forward := motion / motion_length
	var collision := KinematicCollision3D.new()
	var probe_distance := motion_length
	var max_probe_distance := motion_length + STEP_PROBE_EXTRA
	while probe_distance <= max_probe_distance:
		var offset := forward * probe_distance
		if test_move(raised, offset):
			return
		var probe := raised.translated(offset)
		if test_move(probe, Vector3.DOWN * (max_step_height + 0.05), collision):
			if collision.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
				global_position = probe.origin + collision.get_travel()
				velocity.y = 0.0
				return
		probe_distance += STEP_PROBE_STEP


func _update_view_animation() -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed > MOVE_EPSILON:
		var speed_scale := clampf(horizontal_speed / walk_speed, 0.8, run_speed / walk_speed)
		_arms.play_walk(speed_scale)
		_body.play_walk(speed_scale)
	else:
		_arms.play_idle()
		_body.play_idle()


func _update_head_bob(delta: float) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var speed_ratio := 0.0
	if is_on_floor() and horizontal_speed > MOVE_EPSILON:
		speed_ratio = clampf(horizontal_speed / walk_speed, 0.0, run_speed / walk_speed)
		_bob_phase += delta * head_bob_frequency * speed_ratio
		_bob_weight = move_toward(_bob_weight, 1.0, delta * head_bob_smoothing)
	else:
		_bob_weight = move_toward(_bob_weight, 0.0, delta * head_bob_smoothing)

	var amplitude := head_bob_amplitude * speed_ratio * _bob_weight
	_camera.position = Vector3(
		sin(_bob_phase) * amplitude * HEAD_BOB_SIDE_RATIO,
		sin(_bob_phase * 2.0) * amplitude,
		0.0
	)


# --- Руки перед камерой ---

## Убрать руки «в карманы» (плавно опустить) или вернуть обратно.
func set_arms_in_pockets(enabled: bool) -> void:
	_arms_in_pockets = enabled
	_update_arms_pose()


## Переключить руки «в карманы» / обратно (клавиша X).
func toggle_arms_in_pockets() -> void:
	set_arms_in_pockets(not _arms_in_pockets)


func _update_arms_pose() -> void:
	if _arms_in_pockets:
		_arms.set_hidden_target(1.0)
		return
	var hide_end := maxf(arms_hide_end_deg, arms_hide_start_deg + 1.0)
	var look_up_deg := rad_to_deg(_pitch)
	_arms.set_hidden_target(clampf(inverse_lerp(arms_hide_start_deg, hide_end, look_up_deg), 0.0, 1.0))


# --- Внешнее управление (Android: джойстик, тач-кнопки, зона обзора) ---

## Вектор движения: x — влево/вправо, y — вперёд/назад (вперёд — отрицательный y).
func set_move_input(direction: Vector2) -> void:
	_external_move = direction.limit_length(1.0)


## Кнопка бега: удерживать нажатой.
func set_run_pressed(pressed: bool) -> void:
	_external_run = pressed


## Запрос прыжка: срабатывает, если игрок стоит на земле в этом физическом кадре.
func request_jump() -> void:
	_jump_requested = true


## Поворот обзора в радианах: yaw_delta — вправо (+), pitch_delta — вниз (+).
func rotate_view(yaw_delta: float, pitch_delta: float) -> void:
	rotate_y(-yaw_delta)
	var pitch_limit := deg_to_rad(pitch_limit_deg)
	_pitch = clampf(_pitch - pitch_delta, -pitch_limit, pitch_limit)
	_head.rotation.x = _pitch
	_update_arms_pose()

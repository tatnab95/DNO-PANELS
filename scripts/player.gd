extends CharacterBody3D
## Игрок от первого лица: ходьба/бег, прыжок, приседание (Ctrl), обзор мышью,
## покачивание камеры и ресурсы (стамина, еда, вода).
## Руки рендерятся в отдельном SubViewport поверх всего мира (ViewmodelLayer).
## X — убрать руки «в карманы» / вернуть; при взгляде вверх руки плавно опускаются.
## Ввод сочетается с внешним управлением (Android): set_move_input(), set_run_pressed(),
## request_jump(), rotate_view(), set_crouch_pressed(), set_arms_in_pockets(),
## set_input_enabled().

signal stats_changed(food: float, water: float, stamina: float)

@export_group("Движение")
@export var walk_speed: float = 4.0
@export var run_speed: float = 6.5
@export var crouch_speed: float = 2.0
@export var jump_velocity: float = 4.8
@export var ground_acceleration: float = 30.0
@export var air_acceleration: float = 10.0
## Максимальная высота бордюра/ступеньки, на которую игрок заходит без прыжка.
@export var max_step_height: float = 0.35

@export_group("Приседание")
@export var standing_height: float = 1.8
@export var crouching_height: float = 1.2
@export var stand_eye_height: float = 1.65
@export var crouch_eye_height: float = 1.05
@export var crouch_transition_speed: float = 8.0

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

@export_group("Ресурсы")
@export_range(0.0, 1.0, 0.01) var food: float = 0.85
@export_range(0.0, 1.0, 0.01) var water: float = 0.8
@export_range(0.0, 1.0, 0.01) var stamina: float = 1.0
## Базовый расход еды и воды в секунду (при 1.0 — шкала за ~10 минут).
@export var food_use_per_second: float = 0.0016
@export var water_use_per_second: float = 0.002
## Расход стамины на бег и восстановление в спокойном темпе, ед/с.
@export var stamina_use_per_second: float = 0.11
@export var stamina_regen_per_second: float = 0.08
## Пауза перед восстановлением стамины после бега, с.
@export var stamina_regen_delay: float = 1.0
## Задержка восстановления стамины, если она кончилась, с.
@export var stamina_recover_delay: float = 2.5
## Ниже этого порога стамины бежать нельзя, пока она не восстановится.
@export_range(0.0, 0.5, 0.01) var stamina_min_to_run: float = 0.1
## При голоде/жажде ниже этого уровня максимум стамины снижается вдвое.
@export_range(0.0, 1.0, 0.01) var weak_threshold: float = 0.15

const MOVE_EPSILON := 0.5
const HEAD_BOB_SIDE_RATIO := 0.6
const STEP_PROBE_EXTRA := 0.35
const STEP_PROBE_STEP := 0.05
const LAYER_WORLD := 1

@onready var _collision: CollisionShape3D = $Collision
@onready var _capsule: CapsuleShape3D = _collision.shape
@onready var _body: BodyView = $Body
@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _viewmodel_camera: Camera3D = $ViewmodelLayer/ViewmodelContainer/ViewmodelViewport/ViewmodelCamera
@onready var _arms: ArmsView = $ViewmodelLayer/ViewmodelContainer/ViewmodelViewport/ViewmodelCamera/Arms

var _external_move := Vector2.ZERO
var _external_run := false
var _external_crouch := false
var _input_enabled := true
var _jump_requested := false
var _arms_in_pockets := false
var _pitch := 0.0
var _bob_phase := 0.0
var _bob_weight := 0.0
var _crouch_blend := 0.0
var _is_crouching := false
var _exhausted := false
var _stamina_regen_timer := 0.0
var _was_running := false
var _max_stamina := 1.0
var _squat_armed := false
var _squat_streak := 0
var _squat_idle_timer := 0.0
var _pullup_pose_target := 0.0
var _pullup_pose_weight := 0.0
var _pullup_pulse := 0.0
var _pullup_bend := 0.0
var _pullup_anim_active := false
var _pullup_anim_time := 0.0
var _pullup_anim_duration := 1.0
var _stretch_time_left := 0.0
var _stretch_duration := 1.6
var _stretch_amount := 0.0
var _workout_active := false
var _workout_look_target := 0.0
var _workout_look_weight := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not GameState.session_active:
		GameState.begin_continue()
	GameState.apply_to_player(self)
	_update_arms_pose()
	stats_changed.emit(food, water, stamina)


func _exit_tree() -> void:
	if GameState.session_active:
		GameState.sync_player(food, water, stamina)
		GameState.save_game()



func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_view(event.relative.x * mouse_sensitivity, event.relative.y * mouse_sensitivity)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_X:
		toggle_arms_in_pockets()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var move_input := _read_move_input() if _input_enabled else Vector2.ZERO
	var was_on_floor := is_on_floor()
	_update_crouch(delta)

	var wish_velocity := _get_wish_velocity(move_input, was_on_floor)
	var acceleration := ground_acceleration if was_on_floor else air_acceleration
	var horizontal := Vector2(velocity.x, velocity.z).move_toward(
		Vector2(wish_velocity.x, wish_velocity.z), acceleration * delta
	)
	velocity.x = horizontal.x
	velocity.z = horizontal.y

	var wants_jump := _input_enabled and (_jump_requested or Input.is_action_just_pressed("jump"))
	_jump_requested = false
	if wants_jump and was_on_floor and not _is_crouching:
		velocity.y = jump_velocity

	move_and_slide()

	if was_on_floor and is_on_wall() and velocity.y <= 0.0 and not _is_crouching:
		_try_step_up(wish_velocity * delta)

	if _squat_idle_timer > 0.0:
		_squat_idle_timer = maxf(_squat_idle_timer - delta, 0.0)
		if _squat_idle_timer <= 0.0:
			_squat_streak = 0

	_update_stats(delta)
	_update_view_animation()
	_body.set_air_state(is_on_floor(), velocity.y)

	if _was_running:
		var horizontal_speed := Vector2(velocity.x, velocity.z).length()
		if horizontal_speed > MOVE_EPSILON:
			GameState.add_running(delta, horizontal_speed * delta)
	GameState.tick(delta)
	GameState.sync_player(food, water, stamina)


func _process(delta: float) -> void:
	_update_pose_animation(delta)
	_update_head_bob(delta)
	_viewmodel_camera.global_transform = _camera.global_transform


func _read_move_input() -> Vector2:
	var keyboard := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if keyboard != Vector2.ZERO:
		return keyboard
	return _external_move


func _get_wish_velocity(input: Vector2, grounded: bool) -> Vector3:
	var direction := transform.basis * Vector3(input.x, 0.0, input.y)
	direction.y = 0.0
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	var speed := _get_current_speed()
	_was_running = grounded and _is_running() and _can_run() and not _is_crouching \
		and speed > walk_speed + 0.01 and direction.length_squared() > 0.01
	return direction * speed


func _get_current_speed() -> float:
	if _is_crouching:
		return crouch_speed
	if _is_running() and _can_run():
		return run_speed * GameState.get_run_speed_multiplier()
	return walk_speed


func _can_run() -> bool:
	return stamina > 0.0 and not _exhausted


func _is_running() -> bool:
	return _external_run or Input.is_action_pressed("run")


func _is_crouch_held() -> bool:
	return _external_crouch or Input.is_action_pressed("crouch")


# --- Приседание ---

func _update_crouch(delta: float) -> void:
	var wants_crouch := _is_crouch_held() and _input_enabled
	if wants_crouch and not _is_crouching:
		_is_crouching = true
		_squat_armed = true
	elif not wants_crouch and _is_crouching and _can_stand_up():
		_is_crouching = false
		if _squat_armed:
			_squat_armed = false
			_register_squat()

	var target := 1.0 if _is_crouching else 0.0
	if not is_equal_approx(_crouch_blend, target):
		_crouch_blend = move_toward(_crouch_blend, target, delta * crouch_transition_speed)

	var height := lerpf(standing_height, crouching_height, _crouch_blend)
	var eye_height := lerpf(stand_eye_height, crouch_eye_height, _crouch_blend)
	_capsule.height = height
	_collision.position.y = height * 0.5
	_head.position.y = eye_height


func _can_stand_up() -> bool:
	if not is_inside_tree():
		return true
	var extra_height := standing_height - _capsule.height
	if extra_height <= 0.001:
		return true
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * (_capsule.height + 0.05),
		global_position + Vector3.UP * (standing_height + 0.01),
		LAYER_WORLD,
		[get_rid()]
	)
	return space.intersect_ray(query).is_empty()


# --- Стамина, еда, вода ---

func _update_stats(delta: float) -> void:
	_max_stamina = _get_max_stamina()
	var before_food := food
	var before_water := water
	var before_stamina := stamina

	var activity := 1.0 if _was_running else 0.6
	food = clampf(food - food_use_per_second * activity * delta, 0.0, 1.0)
	water = clampf(water - water_use_per_second * activity * delta, 0.0, 1.0)
	_max_stamina = _get_max_stamina()
	stamina = minf(stamina, _max_stamina)

	if _was_running:
		var drain := stamina_use_per_second * GameState.get_stamina_drain_multiplier()
		stamina = clampf(stamina - drain * delta, 0.0, _max_stamina)
		_stamina_regen_timer = stamina_regen_delay
		if stamina <= 0.0 and not _exhausted:
			_exhausted = true
			_stamina_regen_timer = stamina_recover_delay
	elif _stamina_regen_timer > 0.0:
		_stamina_regen_timer = maxf(_stamina_regen_timer - delta, 0.0)
	else:
		var regen := stamina_regen_per_second * GameState.get_stamina_regen_multiplier()
		stamina = clampf(stamina + regen * delta, 0.0, _max_stamina)

	if _exhausted and stamina >= maxf(stamina_min_to_run, 0.15):
		_exhausted = false

	if not is_equal_approx(before_food, food) or not is_equal_approx(before_water, water) or not is_equal_approx(before_stamina, stamina):
		stats_changed.emit(food, water, stamina)


func _get_max_stamina() -> float:
	var base := 0.5 if (food < weak_threshold or water < weak_threshold) else 1.0
	return base * GameState.get_fatigue_max_stamina_multiplier()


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
		sin(_bob_phase * 2.0) * amplitude + _pullup_bend * 0.22 + _stretch_amount * 0.025,
		0.0
	)
	_camera.rotation.x = -deg_to_rad(12.0) * _workout_look_weight - deg_to_rad(6.0) * _pullup_bend - deg_to_rad(8.0) * _stretch_amount


func _update_pose_animation(delta: float) -> void:
	_pullup_pose_weight = move_toward(_pullup_pose_weight, _pullup_pose_target, delta * 8.0)
	_workout_look_weight = move_toward(_workout_look_weight, _workout_look_target, delta * 6.0)
	if _pullup_pulse > 0.0:
		_pullup_pulse = move_toward(_pullup_pulse, 0.0, delta * 1.2)
	if _pullup_anim_active:
		_pullup_anim_time += delta
		var u := clampf(_pullup_anim_time / maxf(_pullup_anim_duration, 0.1), 0.0, 1.0)
		if u < 0.45:
			_pullup_bend = smoothstep(0.0, 1.0, u / 0.45)
		elif u < 0.55:
			_pullup_bend = 1.0
		else:
			_pullup_bend = 1.0 - smoothstep(0.0, 1.0, (u - 0.55) / 0.45)
		if u >= 1.0:
			_pullup_anim_active = false
			_pullup_bend = 0.0
	else:
		_pullup_bend = move_toward(_pullup_bend, 0.0, delta * 5.0)
	if _stretch_time_left > 0.0:
		_stretch_time_left = maxf(_stretch_time_left - delta, 0.0)
		var t := 1.0 - _stretch_time_left / maxf(_stretch_duration, 0.01)
		_stretch_amount = sin(clampf(t, 0.0, 1.0) * PI)
	else:
		_stretch_amount = move_toward(_stretch_amount, 0.0, delta * 6.0)
	if _arms != null:
		_arms.set_pullup(_pullup_pose_weight, _pullup_bend, _stretch_amount)
	if _body != null:
		_body.set_pullup(_pullup_bend * _pullup_pose_weight)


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


# --- Внешнее управление (Android: джойстик, тач-кнопки, зона обзора; меню) ---

## Включить/выключить управление игроком (меню паузы, главное меню, потеря фокуса окна).
func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		_external_move = Vector2.ZERO
		_jump_requested = false


func is_input_enabled() -> bool:
	return _input_enabled


## Вектор движения: x — влево/вправо, y — вперёд/назад (вперёд — отрицательный y).
func set_move_input(direction: Vector2) -> void:
	_external_move = direction.limit_length(1.0)


## Кнопка бега: удерживать нажатой.
func set_run_pressed(pressed: bool) -> void:
	_external_run = pressed


## Кнопка приседания: удерживать нажатой.
func set_crouch_pressed(pressed: bool) -> void:
	_external_crouch = pressed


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


## Изменить ресурсы (например, после еды/питья): добавка от -1 до 1.
func add_resources(food_delta: float = 0.0, water_delta: float = 0.0, stamina_delta: float = 0.0) -> void:
	food = clampf(food + food_delta, 0.0, 1.0)
	water = clampf(water + water_delta, 0.0, 1.0)
	stamina = clampf(stamina + stamina_delta, 0.0, _get_max_stamina())
	stats_changed.emit(food, water, stamina)


## Полностью задать ресурсы из сохранения/состояния партии.
func apply_state_resources(new_food: float, new_water: float, new_stamina: float) -> void:
	food = clampf(new_food, 0.0, 1.0)
	water = clampf(new_water, 0.0, 1.0)
	_max_stamina = _get_max_stamina()
	stamina = clampf(new_stamina, 0.0, _max_stamina)
	if stamina > 0.0:
		_exhausted = false
	_stamina_regen_timer = 0.0
	stats_changed.emit(food, water, stamina)


func apply_sleep_resources(new_food: float, new_water: float, new_stamina: float) -> void:
	apply_state_resources(new_food, new_water, new_stamina)


## Потратить стамину (приседания, подтягивания). Возвращает реально потраченное.
func consume_stamina(amount: float) -> float:
	var before := stamina
	stamina = clampf(stamina - maxf(amount, 0.0), 0.0, _get_max_stamina())
	_stamina_regen_timer = maxf(_stamina_regen_timer, stamina_regen_delay)
	if stamina <= 0.0 and not _exhausted:
		_exhausted = true
		_stamina_regen_timer = stamina_recover_delay
	var spent := before - stamina
	if spent > 0.0:
		stats_changed.emit(food, water, stamina)
	return spent


func _register_squat() -> void:
	if _squat_idle_timer <= 0.0:
		_squat_streak = 0
	_squat_streak += 1
	var n := float(_squat_streak)
	var cost := clampf(0.010 + 0.0006 * pow(n, 2.3), 0.005, 0.15)
	cost *= GameState.get_stamina_drain_multiplier()
	_squat_idle_timer = 3.0
	consume_stamina(cost)
	GameState.register_squat()


## Визуальная поза на турнике: руки вверх, корпус подтягивается.
func set_workout_active(active: bool) -> void:
	_workout_active = active
	_pullup_pose_target = 1.0 if active else 0.0
	_workout_look_target = 1.0 if active else 0.0
	if active:
		_arms_in_pockets = false
		_update_arms_pose()
	else:
		_pullup_pulse = 0.0
		_pullup_anim_active = false
		_pullup_bend = 0.0


func is_workout_active() -> bool:
	return _workout_active


func trigger_pullup_animation() -> void:
	_pullup_pulse = 1.0
	_pullup_anim_time = 0.0
	_pullup_anim_active = true


## Потягивание после сна (руки вверх, плавный наклон головы назад).
func play_stretch_animation(duration: float = 2.0) -> void:
	_stretch_duration = maxf(duration, 0.2)
	_stretch_time_left = _stretch_duration

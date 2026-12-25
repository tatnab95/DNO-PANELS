class_name PhysicsGrab
extends Node
## Физическое взаимодействие с предметами от первого лица (RigidBody3D).
##
## Захват: E или ЛКМ — взять предмет под прицелом (в радиусе grab_range) или отпустить.
## Вращение: удерживая ПКМ и двигая мышью — свободный поворот вокруг осей камеры;
##           колесо мыши — крен вокруг оси взгляда; стрелки и Z/C — то же с клавиатуры.
## Вес: у каждого предмета своя масса (кг). До lift_capacity_kg предметы поднимаются свободно,
##      более тяжёлые — с трудом: чем больше перегруз, тем ниже и медленнее подъём (радиатор
##      и аккумулятор почти не отрываются от земли). Тяжёлые предметы также медленнее следуют
##      за камерой и вращаются, провисают в руках, а при отпускании скорость броска = импульс /
##      масса, поэтому лёгкие улетают далеко, а тяжёлые падают у ног. Пока предмет в руках,
##      он не сталкивается с игроком — не толкает и не мешает прыгать.
##
## Внешнее управление (Android / скрипты):
##   grab(), grab_body(body), release(), toggle_grab(),
##   rotate_held_view(pitch, yaw, roll), rotate_held_axis(axis, angle),
##   is_holding(), get_held(), has_target(), get_target().

signal grabbed(object: RigidBody3D)
signal released(object: RigidBody3D)
signal target_changed(object: RigidBody3D)
signal consumed(object: RigidBody3D)

@export var camera_path: NodePath = ^"../Head/Camera3D"
@export var player_path: NodePath = ^".."

@export_group("Захват")
## Дальность захвата, м.
@export var grab_range: float = 3.2
## Слои физики, предметы с которых можно брать.
@export_flags_3d_physics var grab_mask: int = 1
## Желаемое расстояние перед камерой, м (при захвате подстраивается под дистанцию до предмета).
@export var hold_distance: float = 1.9
@export var min_hold_distance: float = 1.1
@export var max_hold_distance: float = 2.6
## Скорость слежения за точкой удержания (1/с) и ограничение скорости, м/с.
@export var follow_smoothing: float = 18.0
@export var max_follow_speed: float = 14.0
## Дополнительное затухание движения и вращения, пока предмет в руках.
@export var held_linear_damp: float = 2.0
@export var held_angular_damp: float = 4.0
## Предельная скорость, которую предмет сохраняет из рук при отпускании, м/с, и предел вращения, рад/с.
@export var release_max_speed: float = 4.0
@export var release_max_angular_speed: float = 3.0

@export_group("Вес")
## Масса (кг), начиная с которой предметы ощущаются тяжёлыми: замедляет слежение и вращение в руках.
@export var carry_inertia_kg: float = 2.0
## Масса (кг), до которой предмет поднимается свободно. Более тяжёлые поднимаются с трудом.
@export var lift_capacity_kg: float = 3.0
## Насколько можно приподнять предмет на пределе сил (при массе = lift_capacity_kg), м.
## Для перегруза подъём уменьшается обратно квадрату перегруза: 6 кг — 0.4 м, 9 кг — 0.18 м, 12 кг — 0.1 м.
@export var lift_max_rise_m: float = 1.6
## Предельная скорость подъёма вверх для перегруженных предметов, м/с.
@export var max_lift_up_speed: float = 2.5
## Насколько предмет провисает в руках при массе sag_full_mass_kg, м.
@export var max_sag: float = 0.35
@export var sag_full_mass_kg: float = 10.0
## Импульс броска при отпускании, кг·м/с: скорость броска = импульс / масса предмета.
@export var throw_impulse: float = 3.2
## Наклон направления броска вверх (доля от направления взгляда).
@export var throw_up_bias: float = 0.12
## Предельная скорость броска, м/с.
@export var max_throw_speed: float = 10.0

@export_group("Вращение")
## Скорость доворота предмета до целевой ориентации (1/с) и макс. угловая скорость, рад/с.
@export var rotate_follow_speed: float = 14.0
@export var max_angular_speed: float = 16.0
## Чувствительность вращения предмета мышью, рад на пиксель.
@export var rotate_mouse_sensitivity: float = 0.006
## Скорость вращения клавиатурой, град/с.
@export var rotate_key_speed_deg: float = 120.0
## Шаг крена колесом мыши, град/щелчок.
@export var rotate_wheel_step_deg: float = 15.0

@export_group("Интерфейс")
## Показывать точку прицела (ярче, когда под прицелом предмет, который можно взять).
@export var show_reticle: bool = true

const ROTATE_MODIFIER := &"rotate_modifier"

var _camera: Camera3D
var _player: Node
var _held: RigidBody3D
var _target: RigidBody3D
var _hold_dist := 1.9
## Высота предмета в момент захвата: от неё отсчитывается предел подъёма тяжёлых предметов.
var _grab_origin_y := 0.0
## Целевая ориентация предмета в мировых координатах (меняется только при вращении пользователем,
## поворот камеры её не наклоняет — предмет сохраняет положение в мире, пока его не крутят).
var _held_target_quat := Quaternion.IDENTITY
var _reticle: Panel
var _reticle_layer: CanvasLayer

# Сохранённые параметры предмета на время удержания.
var _saved_gravity := 1.0
var _saved_linear_damp := 0.0
var _saved_angular_damp := 0.0
var _saved_can_sleep := true


func _ready() -> void:
	_camera = get_node_or_null(camera_path) as Camera3D
	_player = get_node_or_null(player_path)
	_ensure_actions()
	_create_reticle()


func _ensure_actions() -> void:
	if not InputMap.has_action("grab"):
		InputMap.add_action("grab")
		_add_key_event("grab", KEY_E)
		_add_mouse_event("grab", MOUSE_BUTTON_LEFT)
	if not InputMap.has_action(ROTATE_MODIFIER):
		InputMap.add_action(ROTATE_MODIFIER)
		_add_mouse_event(ROTATE_MODIFIER, MOUSE_BUTTON_RIGHT)
	var key_actions := {
		"rotate_left": KEY_LEFT,
		"rotate_right": KEY_RIGHT,
		"rotate_up": KEY_UP,
		"rotate_down": KEY_DOWN,
		"rotate_roll_left": KEY_Z,
		"rotate_roll_right": KEY_C,
	}
	for action in key_actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			_add_key_event(action, key_actions[action])
	if not InputMap.has_action("consume"):
		InputMap.add_action("consume")
		_add_key_event("consume", KEY_R)
	if InputMap.has_action("consume_coffee"):
		InputMap.erase_action("consume_coffee")


func _add_key_event(action: StringName, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)


func _add_mouse_event(action: StringName, button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _create_reticle() -> void:
	if not show_reticle or _camera == null:
		return
	_reticle_layer = CanvasLayer.new()
	_reticle_layer.name = "GrabReticleLayer"
	_reticle_layer.layer = 3
	add_child(_reticle_layer)
	_reticle = Panel.new()
	_reticle.name = "Reticle"
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.anchor_left = 0.5
	_reticle.anchor_top = 0.5
	_reticle.anchor_right = 0.5
	_reticle.anchor_bottom = 0.5
	_reticle.offset_left = -2.5
	_reticle.offset_top = -2.5
	_reticle.offset_right = 2.5
	_reticle.offset_bottom = 2.5
	_reticle.pivot_offset = Vector2(2.5, 2.5)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 1)
	style.set_corner_radius_all(3)
	_reticle.add_theme_stylebox_override("panel", style)
	_reticle_layer.add_child(_reticle)


func _input_enabled() -> bool:
	if _player == null:
		return true
	if _player.has_method("is_input_enabled"):
		return _player.is_input_enabled()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled():
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("grab"):
		toggle_grab()
		get_viewport().set_input_as_handled()
		return
	if _held == null:
		return
	if event.is_action_pressed("consume"):
		consume_held()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			rotate_held_view(0.0, 0.0, deg_to_rad(rotate_wheel_step_deg))
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rotate_held_view(0.0, 0.0, -deg_to_rad(rotate_wheel_step_deg))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.is_action_pressed(ROTATE_MODIFIER):
		var mm := event as InputEventMouseMotion
		rotate_held_view(
			mm.relative.y * rotate_mouse_sensitivity,
			mm.relative.x * rotate_mouse_sensitivity,
			0.0
		)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _held != null and (not is_instance_valid(_held) or _held.is_queued_for_deletion()):
		_held = null
	if _held == null:
		_update_target()
	else:
		_set_target(null)
		if _input_enabled():
			_apply_keyboard_rotation(delta)
		_drive_held(delta)
	_update_reticle()


# ---------------- Захват / отпускание ----------------

## Взять предмет под прицелом.
func grab() -> bool:
	if _held != null or not _input_enabled():
		return false
	var body := _raycast_rigid_body()
	if body == null:
		return false
	return _attach(body)


## Захватить конкретное тело (например, из кода или с тач-кнопки Android).
func grab_body(body: RigidBody3D) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	if _held == body:
		return true
	if _held != null:
		release()
	return _attach(body)


## Отпустить предмет (бросок: лёгкие улетают далеко, тяжёлые падают у ног).
func release() -> bool:
	if _held == null:
		return false
	var obj := _held
	_held = null
	_restore_object(obj)
	_apply_throw(obj)
	released.emit(obj)
	return true


## Взять/отпустить одной командой (E, ЛКМ или кнопка на Android).
func toggle_grab() -> bool:
	if _held != null:
		release()
		return false
	return grab()


## Съесть/выпить порцию удерживаемого предмета (клавиша R).
func consume_held() -> bool:
	if _held == null or not is_instance_valid(_held) or _held.is_queued_for_deletion():
		return false
	if not _held.has_method("consume_portion") or not _held.has_method("is_configured"):
		return false
	if not _held.is_configured() or _held.is_depleted():
		return false
	if _held.has_method("is_usable") and not _held.is_usable():
		return false
	var obj := _held
	var ok: bool = obj.consume_portion(_player)
	if ok:
		consumed.emit(obj)
		if obj.is_depleted():
			var body3d := obj as PhysicsBody3D
			if _player is PhysicsBody3D and body3d != null and is_instance_valid(body3d):
				(_player as PhysicsBody3D).remove_collision_exception_with(obj)
			_held = null
			released.emit(obj)
	return ok


func is_holding() -> bool:
	return _held != null


func get_held() -> RigidBody3D:
	return _held


func has_target() -> bool:
	return _target != null


func get_target() -> RigidBody3D:
	return _target


## Изменить расстояние удержания предмета перед камерой (м).
func set_hold_distance(distance: float) -> void:
	_hold_dist = clampf(distance, min_hold_distance, max_hold_distance)


func _attach(obj: RigidBody3D) -> bool:
	_saved_gravity = obj.gravity_scale
	_saved_linear_damp = obj.linear_damp
	_saved_angular_damp = obj.angular_damp
	_saved_can_sleep = obj.can_sleep

	obj.gravity_scale = 0.0
	obj.linear_damp = _saved_linear_damp + held_linear_damp
	obj.angular_damp = _saved_angular_damp + held_angular_damp
	obj.can_sleep = false
	obj.sleeping = false

	_held = obj
	obj.set_meta("held_by_grab", true)
	_grab_origin_y = obj.global_position.y
	if _camera != null:
		var dist := _camera.global_position.distance_to(obj.global_position)
		_hold_dist = clampf(dist, min_hold_distance, max_hold_distance)
	_held_target_quat = obj.global_transform.basis.orthonormalized().get_rotation_quaternion()
	_add_player_exception(obj)
	_set_target(null)
	grabbed.emit(obj)
	return true


func _restore_object(obj: RigidBody3D) -> void:
	_remove_player_exception(obj)
	if obj.has_meta("held_by_grab"):
		obj.remove_meta("held_by_grab")
	obj.gravity_scale = _saved_gravity
	obj.linear_damp = _saved_linear_damp
	obj.angular_damp = _saved_angular_damp
	obj.can_sleep = _saved_can_sleep


## Пока предмет в руках, он не сталкивается с игроком: не толкает его и не мешает прыгать.
func _add_player_exception(obj: RigidBody3D) -> void:
	if _player is PhysicsBody3D:
		var body := _player as PhysicsBody3D
		body.add_collision_exception_with(obj)
		obj.add_collision_exception_with(body)


func _remove_player_exception(obj: RigidBody3D) -> void:
	if _player is PhysicsBody3D:
		var body := _player as PhysicsBody3D
		body.remove_collision_exception_with(obj)
		obj.remove_collision_exception_with(body)


# ---------------- Вес предмета ----------------

## Множитель отзывчивости слежения в руках: 1 у лёгких, меньше у тяжёлых.
func _carry_factor(mass: float) -> float:
	return 1.0 / (1.0 + maxf(mass, 0.0) / maxf(carry_inertia_kg, 0.001))


## Перегрузка по массе: 1.0 — на пределе удобного подъёма, больше — тяжелее.
func _lift_load(mass: float) -> float:
	return maxf(mass, 0.0) / maxf(lift_capacity_kg, 0.001)


## На сколько метров можно приподнять предмет над местом захвата при данной массе.
## Для лёгких (в пределах lift_capacity_kg) ограничения нет (INF).
func _allowed_lift_rise(mass: float) -> float:
	var load := _lift_load(mass)
	if load <= 1.0:
		return INF
	return lift_max_rise_m / (load * load)


## Множитель скорости вращения в руках: тяжёлые предметы поворачиваются медленнее.
func _rotate_factor(mass: float) -> float:
	return 1.0 / sqrt(1.0 + maxf(mass, 0.0) / maxf(carry_inertia_kg * 2.0, 0.001))


## Насколько предмет провисает в руках (м) при данной массе.
func _sag_for(mass: float) -> float:
	return max_sag * clampf(maxf(mass, 0.0) / maxf(sag_full_mass_kg, 0.001), 0.0, 1.0)


## Скорость броска при отпускании: лёгкие предметы улетают далеко, тяжёлые падают у ног.
func _apply_throw(obj: RigidBody3D) -> void:
	var base_velocity := obj.linear_velocity.limit_length(release_max_speed)
	var throw_velocity := Vector3.ZERO
	if _camera != null and obj.mass > 0.0001:
		var direction := (-_camera.global_basis.z + Vector3.UP * throw_up_bias).normalized()
		var speed := clampf(throw_impulse / obj.mass, 0.0, max_throw_speed)
		throw_velocity = direction * speed
	obj.linear_velocity = (base_velocity + throw_velocity).limit_length(max_throw_speed)
	if obj.angular_velocity.length() > release_max_angular_speed:
		obj.angular_velocity = obj.angular_velocity.normalized() * release_max_angular_speed


# ---------------- Вращение предмета в руках ----------------

## Повернуть удерживаемый предмет вокруг осей камеры (радианы).
## pitch — наклон вверх/вниз (вокруг правой оси), yaw — влево/вправо (вокруг вертикали),
## roll — крен вокруг оси взгляда. Положительный yaw поворачивает предмет вправо,
## положительный pitch наклоняет верх предмета к себе (как при движении мыши вниз).
func rotate_held_view(pitch: float = 0.0, yaw: float = 0.0, roll: float = 0.0) -> void:
	if _held == null:
		return
	var q := _held_target_quat
	var right := Vector3.RIGHT
	var up := Vector3.UP
	var back := Vector3.BACK
	if _camera != null:
		var cam_basis := _camera.global_basis.orthonormalized()
		right = cam_basis.x
		up = cam_basis.y
		back = cam_basis.z
	if not is_zero_approx(yaw):
		q = Quaternion(up, yaw) * q
	if not is_zero_approx(pitch):
		q = Quaternion(right, pitch) * q
	if not is_zero_approx(roll):
		q = Quaternion(back, roll) * q
	_held_target_quat = q.normalized()


## Повернуть удерживаемый предмет вокруг произвольной оси в мировых координатах (радианы).
func rotate_held_axis(axis: Vector3, angle: float) -> void:
	if _held == null or axis.length_squared() < 0.000001:
		return
	_held_target_quat = (Quaternion(axis.normalized(), angle) * _held_target_quat).normalized()


func _apply_keyboard_rotation(delta: float) -> void:
	var yaw_deg := (Input.get_action_strength("rotate_right") - Input.get_action_strength("rotate_left")) * rotate_key_speed_deg * delta
	var pitch_deg := (Input.get_action_strength("rotate_down") - Input.get_action_strength("rotate_up")) * rotate_key_speed_deg * delta
	var roll_deg := (Input.get_action_strength("rotate_roll_left") - Input.get_action_strength("rotate_roll_right")) * rotate_key_speed_deg * delta
	if not is_zero_approx(yaw_deg):
		rotate_held_view(0.0, deg_to_rad(yaw_deg), 0.0)
	if not is_zero_approx(pitch_deg):
		rotate_held_view(deg_to_rad(pitch_deg), 0.0, 0.0)
	if not is_zero_approx(roll_deg):
		rotate_held_view(0.0, 0.0, deg_to_rad(roll_deg))


# ---------------- Слежение и ориентация ----------------

func _drive_held(delta: float) -> void:
	var obj := _held
	if _camera == null:
		return
	var mass := maxf(obj.mass, 0.0)
	var carry := _carry_factor(mass)
	var smoothing := follow_smoothing * carry
	var load := _lift_load(mass)
	var cam_basis := _camera.global_basis.orthonormalized()
	# Тяжёлый предмет провисает ниже точки удержания — вес чувствуется в руках.
	var target_pos := _camera.global_position - cam_basis.z * _hold_dist - Vector3.UP * _sag_for(mass)
	# Перегруженный предмет высоко не поднять: чем больше перегруз, тем меньше подъём.
	if load > 1.0:
		target_pos.y = minf(target_pos.y, _grab_origin_y + _allowed_lift_rise(mass))
	var desired_vel := (target_pos - obj.global_position) * smoothing
	# Вверх перегруженный предмет идёт медленно.
	if load > 1.0:
		desired_vel.y = minf(desired_vel.y, max_lift_up_speed / load)
	var speed := desired_vel.length()
	var max_speed := max_follow_speed * carry
	if speed > max_speed:
		desired_vel *= max_speed / speed
	var blend := clampf(smoothing * delta, 0.0, 1.0)
	obj.linear_velocity = obj.linear_velocity.lerp(desired_vel, blend)
	obj.sleeping = false

	# Целевая ориентация — мировая: поворот камеры предмет не наклоняет, крутит его только
	# пользователь (rotate_held_view / rotate_held_axis). Чем тяжелее предмет, тем медленнее поворот.
	var rot_scale := _rotate_factor(mass)
	var rot_gain := rotate_follow_speed * rot_scale
	var rot_blend := clampf(rot_gain * delta, 0.0, 1.0)
	var target_q := _held_target_quat
	var current_q := obj.global_transform.basis.orthonormalized().get_rotation_quaternion()
	var err := (target_q * current_q.inverse()).normalized()
	if err.w < 0.0:
		err = Quaternion(-err.x, -err.y, -err.z, -err.w)
	var vec := Vector3(err.x, err.y, err.z)
	var axis_len := vec.length()
	if axis_len > 0.00001:
		var axis := vec / axis_len
		var angle := 2.0 * atan2(axis_len, err.w)
		var want := axis * clampf(angle * rot_gain, 0.0, max_angular_speed * rot_scale)
		obj.angular_velocity = obj.angular_velocity.lerp(want, rot_blend)
	else:
		obj.angular_velocity = obj.angular_velocity.lerp(Vector3.ZERO, rot_blend)


# ---------------- Прицел ----------------

func _raycast_rigid_body() -> RigidBody3D:
	if _camera == null or not _camera.is_inside_tree():
		return null
	var world := _camera.get_world_3d()
	if world == null:
		return null
	var from := _camera.global_position
	var to := from - _camera.global_basis.z * grab_range
	var query := PhysicsRayQueryParameters3D.create(from, to, grab_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	if _player is CollisionObject3D:
		query.exclude = [(_player as CollisionObject3D).get_rid()]
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var collider = hit.get("collider")
	if collider is RigidBody3D:
		return collider as RigidBody3D
	return null


func _update_target() -> void:
	_set_target(_raycast_rigid_body() if _input_enabled() else null)


func _set_target(body: RigidBody3D) -> void:
	if body == _target:
		return
	_target = body
	target_changed.emit(_target)


func _update_reticle() -> void:
	if _reticle == null:
		return
	var active := _input_enabled()
	_reticle_layer.visible = active
	if not active:
		return
	var alpha := 0.32
	var scale_factor := 1.0
	if _held != null:
		alpha = 0.8
		scale_factor = 1.3
	elif _target != null:
		alpha = 0.95
		scale_factor = 1.5
	_reticle.modulate.a = alpha
	_reticle.scale = Vector2(scale_factor, scale_factor)

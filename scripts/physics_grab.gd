class_name PhysicsGrab
extends Node
## Физическое взаимодействие с предметами от первого лица (RigidBody3D).
##
## Захват: E или ЛКМ — взять предмет под прицелом (в радиусе grab_range).
## Отпускание: E / ЛКМ — мягко отпустить: предмет остаётся на месте и просто падает
##             вниз под собственным весом (без броска и без полёта к прицелу);
##             ПКМ (короткий клик без движения мыши) — бросить;
##             ПКМ + движение мыши — свободное вращение предмета вокруг осей камеры.
## Вращение: колесо мыши — крен вокруг оси взгляда; стрелки и Z/C — то же с клавиатуры.
## Вес: у каждого предмета своя масса (кг). До lift_capacity_kg предметы поднимаются свободно,
##      более тяжёлые — с трудом: чем больше перегруз, тем ниже и медленнее подъём (радиатор
##      и аккумулятор почти не отрываются от земли). Тяжёлые предметы также медленнее следуют
##      за камерой и вращаются, провисают в руках, а при броске скорость = импульс / масса,
##      поэтому лёгкие улетают далеко, а тяжёлые падают у ног. Пока предмет в руках, он не
##      сталкивается с игроком — не толкает и не мешает прыгать.
## Если удерживаемый предмет отстал дальше drop_radius от камеры (игрок быстро ушёл) —
##      он срывается и падает, чтобы его нельзя было тащить через всю карту.
##
## Внешнее управление (Android / скрипты):
##   grab(), grab_body(body), release(), release_soft(), throw_held(), toggle_grab(),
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
## Радиус удержания, м: если предмет отстал от камеры дальше этого расстояния,
##    он срывается и падает (нельзя утащить предмет через всю карту).
@export var drop_radius: float = 3.4
## Смещение мыши (px) при зажатой ПКМ, после которого это вращение, а не бросок.
## Должно быть с запасом на дрожание руки при клике, иначе бросок срабатывает не с первого раза.
@export var throw_click_max_travel: float = 24.0
## Максимальная длительность нажатия ПКМ для клика-броска, с.
## Если ПКМ держали дольше (вращали/вертели и отпустили), бросок не происходит.
@export var throw_click_max_time: float = 0.6
## Мёртвая зона вращения предмета при зажатой ПКМ, px: мелкое дрожание при клике не крутит предмет.
@export var rotate_drag_deadzone_px: float = 3.0
## При мягкой укладке (ЛКМ / E) предмет опускается на поверхность под ним,
##    если она не дальше этого расстояния, м. Иначе просто отпускается вниз.
@export var soft_place_max_drop: float = 4.0
## Дальность прицеливания при мягкой укладке, м: предмет ставится на поверхность,
##    на которую смотрит игрок (если это верхняя поверхность).
@export var soft_place_max_distance: float = 3.8
## Зазор между предметом и поверхностью после мягкой укладки, м.
@export var soft_place_gap: float = 0.01
## Скорость плавного опускания предмета при мягкой укладке, м/с.
## Небольшая — чтобы предмет именно аккуратно опускался, а не «кидался».
@export var soft_place_speed: float = 1.3
## Минимальная и максимальная длительность плавной укладки, с.
@export var soft_place_min_time: float = 0.25
@export var soft_place_max_time: float = 1.4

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
var _rmb_down := false
var _rmb_travel := 0.0
var _rmb_press_msec := 0
# Плавная укладка (ЛКМ / E): предмет за короткое время опускается на поверхность.
var _placing := false
var _place_from := Vector3.ZERO
var _place_to := Vector3.ZERO
var _place_quat_from := Quaternion.IDENTITY
var _place_quat_to := Quaternion.IDENTITY
var _place_elapsed := 0.0
var _place_duration := 0.0
var _carry_time := 0.0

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
	if _placing:
		# Пока предмет аккуратно опускается на поверхность, ввод захвата не обрабатываем.
		return
	if event.is_action_pressed("grab"):
		toggle_grab()
		get_viewport().set_input_as_handled()
		return
	if _held == null:
		_rmb_down = false
		_rmb_travel = 0.0
		return
	if event.is_action_pressed("consume"):
		consume_held()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_rmb_down = true
				_rmb_travel = 0.0
				_rmb_press_msec = Time.get_ticks_msec()
			else:
				var held_sec := float(Time.get_ticks_msec() - _rmb_press_msec) / 1000.0
				var should_throw := _rmb_down and _rmb_travel <= throw_click_max_travel and held_sec <= throw_click_max_time
				_rmb_down = false
				_rmb_travel = 0.0
				if should_throw:
					release()
			get_viewport().set_input_as_handled()
			return
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				rotate_held_view(0.0, 0.0, deg_to_rad(rotate_wheel_step_deg))
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				rotate_held_view(0.0, 0.0, -deg_to_rad(rotate_wheel_step_deg))
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.is_action_pressed(ROTATE_MODIFIER):
		var mm := event as InputEventMouseMotion
		if _rmb_down:
			_rmb_travel += mm.relative.length()
			# Пока движение в пределах мёртвой зоны, это ещё клик, а не вращение.
			if _rmb_travel > rotate_drag_deadzone_px:
				rotate_held_view(
					mm.relative.y * rotate_mouse_sensitivity,
					mm.relative.x * rotate_mouse_sensitivity,
					0.0
				)
		else:
			rotate_held_view(
				mm.relative.y * rotate_mouse_sensitivity,
				mm.relative.x * rotate_mouse_sensitivity,
				0.0
			)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _held != null and (not is_instance_valid(_held) or _held.is_queued_for_deletion()):
		_held = null
		_placing = false
		_rmb_down = false
		_rmb_travel = 0.0
	if _held == null:
		_update_target()
	elif _placing:
		_set_target(null)
		_update_placing(delta)
	else:
		_set_target(null)
		if _camera != null and _camera.global_position.distance_to(_held.global_position) > drop_radius:
			# Игрок ушёл слишком далеко: предмет срывается и падает на месте.
			release_soft(false)
		else:
			if _input_enabled():
				_apply_keyboard_rotation(delta)
			_drive_held(delta)
	_update_reticle()


# ---------------- Захват / отпускание ----------------

## Взять предмет под прицелом.
func grab() -> bool:
	if _held != null or _placing or not _input_enabled():
		return false
	var body := _raycast_rigid_body()
	if body == null:
		return false
	return _attach(body)


## Захватить конкретное тело (например, из кода или с тач-кнопки Android).
func grab_body(body: RigidBody3D) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	if _held == body and not _placing:
		return true
	if _placing and _held != null:
		_finish_release_soft(_held)
	if _held != null:
		release_soft(false)
	return _attach(body)


## Отпустить предмет с броском (ПКМ-клик или внешнее управление):
## лёгкие улетают далеко, тяжёлые падают у ног.
func release() -> bool:
	if _held == null:
		return false
	var obj := _held
	_held = null
	_rmb_down = false
	_rmb_travel = 0.0
	_restore_object(obj)
	_apply_throw(obj)
	released.emit(obj)
	return true


## Мягко отпустить предмет (ЛКМ / E): без броска.
## Предмет остаётся там, где его держали, получает нулевую скорость и просто падает вниз
## под собственным весом. Никакого переноса/полёта к точке прицела нет.
func release_soft(_place: bool = true) -> bool:
	if _held == null or _placing:
		return false
	_finish_release_soft(_held)
	return true


## Плавно опустить предмет на поверхность: без мгновенного переноса.
## Возвращает true, если запущена анимация укладки.
func _start_placing(obj: RigidBody3D) -> bool:
	var target := _compute_place_target(obj)
	if target.is_empty():
		return false
	var target_pos: Vector3 = target["position"]
	var target_quat: Quaternion = target["quat"]
	var cur_quat := obj.global_transform.basis.orthonormalized().get_rotation_quaternion()
	var dist := obj.global_position.distance_to(target_pos)
	var ang := cur_quat.angle_to(target_quat)
	if dist < 0.02 and ang < 0.05:
		return false
	_place_from = obj.global_position
	_place_to = target_pos
	_place_quat_from = cur_quat
	_place_quat_to = target_quat
	_place_elapsed = 0.0
	_place_duration = clampf(maxf(dist / maxf(soft_place_speed, 0.1), ang / 6.0), soft_place_min_time, soft_place_max_time)
	_placing = true
	_rmb_down = false
	_rmb_travel = 0.0
	obj.linear_velocity = Vector3.ZERO
	obj.angular_velocity = Vector3.ZERO
	obj.sleeping = false
	return true


func _update_placing(delta: float) -> void:
	if _held == null or not is_instance_valid(_held) or _held.is_queued_for_deletion():
		_placing = false
		_held = null
		return
	_place_elapsed += delta
	var t := clampf(_place_elapsed / maxf(_place_duration, 0.001), 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	var pos := _place_from.lerp(_place_to, e)
	var q := _place_quat_from.slerp(_place_quat_to, e)
	var obj := _held
	obj.global_transform = Transform3D(Basis(q), pos)
	obj.linear_velocity = Vector3.ZERO
	obj.angular_velocity = Vector3.ZERO
	obj.sleeping = false
	if t >= 1.0:
		_finish_release_soft(obj)


## Завершить отпускание: вернуть физику и освободить руки.
func _finish_release_soft(obj: RigidBody3D) -> void:
	_placing = false
	if _held == obj:
		_held = null
	_rmb_down = false
	_rmb_travel = 0.0
	if not is_instance_valid(obj):
		return
	_restore_object(obj)
	obj.linear_velocity = Vector3.ZERO
	obj.angular_velocity = Vector3.ZERO
	obj.sleeping = false
	released.emit(obj)


## Целевая точка мягкой укладки: сначала поверхность под прицелом (верхняя, в пределах
## soft_place_max_distance), иначе — поверхность прямо под предметом (в пределах soft_place_max_drop).
## Возвращает {"position": Vector3, "quat": Quaternion} или {}.
func _compute_place_target(obj: RigidBody3D) -> Dictionary:
	if not is_instance_valid(obj) or not obj.is_inside_tree():
		return {}
	var target_quat := _held_target_quat.normalized()
	var bottom := _body_bottom_offset(obj, Basis(target_quat))
	# 1) Туда, куда смотрит игрок: прицельный луч упирается в верхнюю поверхность.
	if _camera != null and _camera.is_inside_tree():
		var from := _camera.global_position
		var dir := -_camera.global_basis.z.normalized()
		var hit := _ray_hit(obj, from, from + dir * soft_place_max_distance)
		if not hit.is_empty():
			var normal: Vector3 = hit.get("normal", Vector3.UP)
			if normal.y > 0.5:
				var hit_pos: Vector3 = hit["position"]
				return {
					"position": Vector3(hit_pos.x, hit_pos.y + bottom + soft_place_gap, hit_pos.z),
					"quat": target_quat,
				}
	# 2) Иначе — поверхность под предметом.
	var min_y := _body_world_min_y(obj)
	var surface_y := _surface_y_below(obj, min_y)
	if is_finite(surface_y):
		var p := obj.global_position
		return {
			"position": Vector3(p.x, surface_y + bottom + soft_place_gap, p.z),
			"quat": target_quat,
		}
	return {}


func _ray_hit(obj: RigidBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var world := obj.get_world_3d()
	if world == null or world.direct_space_state == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var exclude: Array[RID] = [obj.get_rid()]
	if _player is CollisionObject3D:
		exclude.append((_player as CollisionObject3D).get_rid())
	query.exclude = exclude
	return world.direct_space_state.intersect_ray(query)


## Высота поверхности (мировая Y) под предметом; INF, если ничего нет в пределах досягаемости.
func _surface_y_below(obj: RigidBody3D, min_y: float) -> float:
	var pos := obj.global_position
	var hit := _ray_hit(obj, Vector3(pos.x, pos.y, pos.z), Vector3(pos.x, min_y - soft_place_max_drop, pos.z))
	if hit.is_empty():
		return INF
	var hit_pos: Vector3 = hit["position"]
	return hit_pos.y


## На сколько предмет выступает вниз от своего центра при заданной мировой ориентации.
func _body_bottom_offset(obj: RigidBody3D, basis_world: Basis) -> float:
	var min_y := INF
	var inv := obj.global_transform.affine_inverse()
	for node in obj.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null or not cs.is_inside_tree():
			continue
		var box := _shape_local_aabb(cs.shape)
		if box.size == Vector3.ZERO:
			continue
		var rel: Transform3D = inv * cs.global_transform
		var xf := Transform3D(basis_world, Vector3.ZERO) * rel
		for c in _aabb_corners(box):
			min_y = minf(min_y, (xf * c).y)
	if is_finite(min_y):
		return -min_y
	for node in obj.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_inside_tree():
			continue
		var mbox: AABB = mi.mesh.get_aabb()
		var mrel: Transform3D = inv * mi.global_transform
		var mxf := Transform3D(basis_world, Vector3.ZERO) * mrel
		for c in _aabb_corners(mbox):
			min_y = minf(min_y, (mxf * c).y)
	return -min_y if is_finite(min_y) else 0.0


## Самая низкая точка предмета в мировых координатах (по коллайдерам, иначе по мешам).
func _body_world_min_y(obj: RigidBody3D) -> float:
	var min_y := INF
	for node in obj.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null or not cs.is_inside_tree():
			continue
		var box := _shape_local_aabb(cs.shape)
		if box.size == Vector3.ZERO:
			continue
		var xf := cs.global_transform
		for c in _aabb_corners(box):
			min_y = minf(min_y, (xf * c).y)
	if is_finite(min_y):
		return min_y
	for node in obj.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_inside_tree():
			continue
		var mbox: AABB = mi.mesh.get_aabb()
		var mxf := mi.global_transform
		for c in _aabb_corners(mbox):
			min_y = minf(min_y, (mxf * c).y)
	return min_y


func _shape_local_aabb(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var s: Vector3 = (shape as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if shape is SphereShape3D:
		var r: float = (shape as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(2.0 * r, 2.0 * r, 2.0 * r))
	if shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		return AABB(Vector3(-cap.radius, -cap.height * 0.5, -cap.radius), Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0))
	if shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		return AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	if shape is ConcavePolygonShape3D:
		var faces: PackedVector3Array = (shape as ConcavePolygonShape3D).get_faces()
		if faces.size() > 0:
			var box2 := AABB(faces[0], Vector3.ZERO)
			for i in range(1, faces.size()):
				box2 = box2.expand(faces[i])
			return box2
	if shape is ConvexPolygonShape3D:
		var pts: PackedVector3Array = (shape as ConvexPolygonShape3D).points
		if pts.size() > 0:
			var box3 := AABB(pts[0], Vector3.ZERO)
			for i in range(1, pts.size()):
				box3 = box3.expand(pts[i])
			return box3
	return AABB()


func _aabb_corners(b: AABB) -> Array[Vector3]:
	var p := b.position
	var e := b.end
	return [
		Vector3(p.x, p.y, p.z), Vector3(e.x, p.y, p.z),
		Vector3(p.x, e.y, p.z), Vector3(e.x, e.y, p.z),
		Vector3(p.x, p.y, e.z), Vector3(e.x, p.y, e.z),
		Vector3(p.x, e.y, e.z), Vector3(e.x, e.y, e.z),
	]


## Бросить удерживаемый предмет (то же, что release()).
func throw_held() -> bool:
	return release()


## Взять/отпустить одной командой (E, ЛКМ или кнопка на Android): при отпускании — мягко положить.
func toggle_grab() -> bool:
	if _placing:
		return false
	if _held != null:
		release_soft()
		return false
	return grab()


## Съесть/выпить порцию удерживаемого предмета (клавиша R).
func consume_held() -> bool:
	if _placing:
		return false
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


## Идёт ли сейчас плавная укладка предмета (ЛКМ / E).
func is_placing() -> bool:
	return _placing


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
	_placing = false
	_rmb_down = false
	_rmb_travel = 0.0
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
## Сила/усталость меняют грузоподъёмность, поэтому один и тот же предмет
## с дебафом ощущается тяжелее: медленнее следит и труднее поднимается.
func _carry_factor(mass: float) -> float:
	var inertia := maxf(mass, 0.0) / maxf(carry_inertia_kg, 0.001)
	var load := _lift_load(mass)
	var overload := maxf(load - 0.6, 0.0)
	return clampf(1.0 / (1.0 + inertia + overload * 2.4), 0.06, 1.0)


## Текущая грузоподъёмность с учётом дебафа/бонуса и забитости мышц из GameState.
func get_effective_lift_capacity() -> float:
	return maxf(lift_capacity_kg * GameState.get_total_lift_multiplier(), 0.001)


## Перегрузка по массе: 1.0 — на пределе удобного подъёма, больше — тяжелее.
func _lift_load(mass: float) -> float:
	return maxf(mass, 0.0) / get_effective_lift_capacity()


## Жёсткого потолка высоты больше нет: поднять предмет можно любой силы,
## разница только в скорости, усилии и раскачке. Оставлено для совместимости.
func _allowed_lift_rise(_mass: float) -> float:
	return INF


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
	_carry_time += delta
	var cam_basis := _camera.global_basis.orthonormalized()
	# Тяжёлый предмет провисает ниже точки удержания — вес чувствуется в руках.
	var target_pos := _camera.global_position - cam_basis.z * _hold_dist - Vector3.UP * _sag_for(mass)
	# Перегруженный предмет можно поднять куда угодно, но он дрожит и идёт медленно:
	# чем меньше сила (дебаф/усталость) и больше перегруз, тем заметнее раскачка.
	var overload := maxf(load - 0.8, 0.0)
	if overload > 0.0:
		var effort := clampf(overload, 0.0, 3.0)
		var sway_x := sin(_carry_time * 9.0) * 0.022 * effort
		var sway_y := cos(_carry_time * 11.0) * 0.016 * effort
		target_pos += cam_basis.x * sway_x + Vector3.UP * sway_y
	var desired_vel := (target_pos - obj.global_position) * smoothing
	# Вверх перегруженный предмет идёт медленно, но без жёсткого ограничения высоты.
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

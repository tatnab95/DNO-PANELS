extends Node3D
## Турник: подойти и нажать E — начать подход с мини-игрой «потягивания».
## Маркер ходит по шкале, ПРОБЕЛ в зелёной зоне — подтягивание.
## Каждая попытка тратит стамину, забивает мышцы и идёт в прогресс тренировки;
## после сна прогресс превращается в следующую цель (1 → 3 → 5 → 8 → 10 → 12 → 15...).

signal workout_started
signal workout_finished

@export var player_path: NodePath = ^"../../Player"
## Одна точка на земле у турника, отмеченная кольцом. Турник высокий:
## персонаж подтягивается на верхней перекладине (локальная точка 0, 2.28, -0.95).
@export var interact_point_local: Vector3 = Vector3(0.0, 0.0, 0.4)
@export var interact_radius: float = 1.25
@export var hang_bar_local: Vector3 = Vector3(0.0, 2.28, -0.95)
@export var bar_height: float = 2.28

const UI_FONT_PATH := "res://assets/ui/fonts/Play-Bold.ttf"
const ACTOR_SCRIPT_PATH := "res://scripts/pullup_actor.gd"

var _player: Node3D
var _active := false
var _phase := "idle"  # idle, play, result
var _target_reps := 1
var _reps_done := 0
var _attempts_done := 0
var _marker := 0.0
var _direction := 1.0
var _speed := 1.0
var _zone_center := 0.5
var _zone_width := 0.24
var _freeze_timer := 0.0
var _saved_viewmodel_visible := true
var _saved_body_visible := true

var _ui_layer: CanvasLayer
var _title_label: Label
var _target_label: Label
var _counter_label: Label
var _stats_label: Label
var _status_label: Label
var _hint_label: Label
var _bar: RhythmBar
var _actor: Node3D
var _workout_camera: Camera3D
var _marker_ring: MeshInstance3D
var _marker_label: Label3D


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node3D
	_build_ui()
	_build_stage()


func _build_stage() -> void:
	# Видимая метка единственной точки подхода.
	_marker_ring = MeshInstance3D.new()
	_marker_ring.name = "PullupPointMarker"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.62
	torus.rings = 32
	torus.ring_segments = 8
	_marker_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.66, 0.24, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marker_ring.material_override = mat
	_marker_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker_ring.position = Vector3(interact_point_local.x, 0.04, interact_point_local.z)
	add_child(_marker_ring)

	_marker_label = Label3D.new()
	_marker_label.name = "PullupPointLabel"
	_marker_label.text = "ТУРНИК · E"
	_marker_label.font_size = 40
	_marker_label.pixel_size = 0.0032
	_marker_label.modulate = Color(1.0, 0.82, 0.5, 1.0)
	_marker_label.outline_modulate = Color(0.05, 0.05, 0.07, 1.0)
	_marker_label.outline_size = 8
	_marker_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker_label.no_depth_test = false
	_marker_label.position = Vector3(interact_point_local.x, 0.95, interact_point_local.z)
	add_child(_marker_label)

	# Полноценный персонаж на перекладине (виден только во время подхода).
	_actor = Node3D.new()
	_actor.name = "PullUpActor"
	_actor.set_script(load(ACTOR_SCRIPT_PATH))
	add_child(_actor)
	_actor.place(Vector3(hang_bar_local.x, 0.0, hang_bar_local.z))
	_actor.visible = false

	# Камера тренировки: смотрит на персонажа спереди-сбоку.
	_workout_camera = Camera3D.new()
	_workout_camera.name = "WorkoutCamera"
	_workout_camera.fov = 42.0
	_workout_camera.far = 120.0
	add_child(_workout_camera)
	_workout_camera.position = Vector3(2.4, 1.45, 2.4)
	_workout_camera.look_at(to_global(Vector3(0.0, 1.35, hang_bar_local.z)), Vector3.UP)
	_workout_camera.current = false


func _build_ui() -> void:
	var font: Font = load(UI_FONT_PATH)
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "TurnikUI"
	_ui_layer.layer = 4
	add_child(_ui_layer)

	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -548.0
	panel.offset_right = -24.0
	panel.offset_top = -256.0
	panel.offset_bottom = -28.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.047, 0.063, 0.086, 0.92)
	sb.border_color = Color(1, 1, 1, 0.1)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 16.0
	sb.content_margin_bottom = 16.0
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "Box"
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	_title_label = _make_label("ТУРНИК", 20, Color(1.0, 0.7, 0.56, 1.0), font)
	vbox.add_child(_title_label)
	_target_label = _make_label("Цель: 1 подтягивание", 13, Color(0.93, 0.91, 0.87, 1.0), font)
	vbox.add_child(_target_label)
	_counter_label = _make_label("0 / 1", 28, Color(1.0, 1.0, 1.0, 1.0), font)
	_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_counter_label)

	_bar = RhythmBar.new()
	_bar.name = "RhythmBar"
	_bar.custom_minimum_size = Vector2(0, 26)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_bar)

	_stats_label = _make_label("Стамина: 100% · Попыток: 0", 12, Color(0.64, 0.7, 0.77, 1.0), font)
	vbox.add_child(_stats_label)
	_status_label = _make_label("", 13, Color(0.5, 0.81, 0.56, 1.0), font)
	vbox.add_child(_status_label)
	_hint_label = _make_label("ПРОБЕЛ — подтянуться в зелёной зоне · ESC — выйти", 11, Color(0.55, 0.6, 0.67, 1.0), font)
	vbox.add_child(_hint_label)

	_ui_layer.visible = false


func _make_label(text_value: String, font_size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text_value
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _get_player() -> Node3D:
	if _player == null or not is_instance_valid(_player):
		_player = get_node_or_null(player_path) as Node3D
	return _player


## Единственная точка на земле, откуда можно начать подход (кольцо-метка).
func get_interact_point() -> Vector3:
	return global_transform * interact_point_local + Vector3(0.0, 0.05, 0.0)


## Совместимость со старыми тестами.
func get_hang_point() -> Vector3:
	return get_interact_point()


func can_train() -> bool:
	var player := _get_player()
	if player == null:
		return false
	if player.has_method("is_input_enabled") and not player.is_input_enabled():
		return false
	if player.has_method("is_workout_active") and player.is_workout_active():
		return false
	var grab := player.get_node_or_null("PhysicsGrab")
	if grab != null and grab.has_method("is_holding") and grab.is_holding():
		return false
	if player.has_method("is_on_floor") and not player.is_on_floor():
		return false
	var offset := player.global_position - get_interact_point()
	var flat := Vector2(offset.x, offset.z).length()
	return flat <= interact_radius and absf(offset.y) <= 1.2


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).physical_keycode
	if _active:
		if key == KEY_ESCAPE or key == KEY_E:
			end_workout()
			get_viewport().set_input_as_handled()
		elif key == KEY_SPACE:
			if _phase == "play":
				attempt_pullup()
			elif _phase == "result":
				end_workout()
			get_viewport().set_input_as_handled()
		return
	if key == KEY_E and can_train():
		start_workout()
		get_viewport().set_input_as_handled()


func start_workout() -> void:
	if _active:
		return
	var player := _get_player()
	if player == null:
		return
	_active = true
	_phase = "play"
	_target_reps = GameState.get_pullup_target()
	_reps_done = 0
	_attempts_done = 0
	_marker = 0.0
	_direction = 1.0
	_freeze_timer = 0.45
	_recompute_zone()
	# Прячем вид от первого лица: на турнике появляется живой персонаж,
	# который реально висит на высокой перекладине и подтягивается.
	_saved_viewmodel_visible = true
	_saved_body_visible = true
	var viewmodel := player.get_node_or_null("ViewmodelLayer") as CanvasLayer
	if viewmodel != null:
		_saved_viewmodel_visible = viewmodel.visible
		viewmodel.visible = false
	var body := player.get_node_or_null("Body") as Node3D
	if body != null:
		_saved_body_visible = body.visible
		body.visible = false
	if player.has_method("set_input_enabled"):
		player.set_input_enabled(false)
	if player.has_method("set_workout_active"):
		player.set_workout_active(true)
	if _actor != null:
		_actor.reset_hang()
		_actor.visible = true
	if _workout_camera != null:
		_workout_camera.make_current()
	_status_label.text = "Подтянись в зелёной зоне!"
	_hint_label.text = "ПРОБЕЛ — подтянуться в зелёной зоне · ESC — выйти"
	_ui_layer.visible = true
	_refresh_ui()
	workout_started.emit()


func _recompute_zone() -> void:
	var level := GameState.pullup_level
	var fatigue := GameState.arm_fatigue
	_speed = clampf(0.95 + 0.10 * level + 0.25 * fatigue, 0.8, 2.4)
	_zone_width = clampf(0.26 - 0.018 * level - 0.05 * fatigue, 0.10, 0.26)
	var half := _zone_width * 0.5
	_zone_center = randf_range(0.22 + half, 0.78 - half)


func _pullup_cost() -> float:
	var base := 0.07 * (1.0 + 0.12 * GameState.pullup_level)
	return base * (1.0 + 0.35 * GameState.arm_fatigue) * GameState.get_stamina_drain_multiplier()


func _process(delta: float) -> void:
	if not _active:
		return
	if _phase == "play":
		if _freeze_timer > 0.0:
			_freeze_timer = maxf(_freeze_timer - delta, 0.0)
		else:
			_marker += _direction * _speed * delta
			if _marker >= 1.0:
				_marker = 1.0
				_direction = -1.0
			elif _marker <= 0.0:
				_marker = 0.0
				_direction = 1.0
		_refresh_ui()


func attempt_pullup() -> void:
	if not _active or _phase != "play" or _freeze_timer > 0.0:
		return
	var player := _get_player()
	var hit := absf(_marker - _zone_center) <= _zone_width * 0.5 + 0.001
	var base_cost := _pullup_cost()
	var cost := base_cost if hit else base_cost * 0.4
	var spent := 0.0
	if player != null and player.has_method("consume_stamina"):
		spent = player.consume_stamina(cost)
	else:
		spent = cost
	GameState.register_pullup_attempt(hit, spent)
	_attempts_done += 1
	if hit:
		_reps_done += 1
		if _actor != null:
			_actor.start_pull(0.95)
		if _reps_done >= _target_reps:
			_set_result("Подход выполнен: %d из %d" % [_reps_done, _target_reps], "ПРОБЕЛ — закончить")
		else:
			_freeze_timer = 0.95
			_recompute_zone()
			_status_label.text = "Подтягивание! Стамина: −%d%%" % roundi(spent * 100.0)
	else:
		_freeze_timer = 0.25
		_status_label.text = "Промах! Стамина: −%d%%" % roundi(spent * 100.0)
	if _phase == "play" and player != null and player.stamina <= 0.005:
		_set_result("Сил больше нет — подход окончен", "ПРОБЕЛ — закончить")
	_refresh_ui()


func _set_result(status_text: String, hint_text: String) -> void:
	_phase = "result"
	_status_label.text = status_text
	_hint_label.text = hint_text


func _refresh_ui() -> void:
	if _counter_label == null:
		return
	var level := GameState.pullup_level
	_target_label.text = "Цель: %d раз · уровень тренировки %d" % [_target_reps, level + 1]
	_counter_label.text = "%d / %d" % [_reps_done, _target_reps]
	var player := _get_player()
	var stamina_ratio := 0.0
	if player != null:
		stamina_ratio = clampf(player.stamina, 0.0, 1.0)
	_stats_label.text = "Стамина: %d%% · Попыток: %d" % [
		roundi(stamina_ratio * 100.0),
		_attempts_done,
	]
	_bar.marker = _marker
	_bar.zone_center = _zone_center
	_bar.zone_width = _zone_width
	_bar.queue_redraw()


func end_workout() -> void:
	if not _active:
		return
	_active = false
	_phase = "idle"
	if _ui_layer != null:
		_ui_layer.visible = false
	if _actor != null:
		_actor.visible = false
		_actor.reset_hang()
	var player := _get_player()
	if player != null:
		var cam := player.get_node_or_null("Head/Camera3D") as Camera3D
		if cam != null:
			cam.make_current()
		var viewmodel := player.get_node_or_null("ViewmodelLayer") as CanvasLayer
		if viewmodel != null:
			viewmodel.visible = _saved_viewmodel_visible
		var body := player.get_node_or_null("Body") as Node3D
		if body != null:
			body.visible = _saved_body_visible
		if player.has_method("set_workout_active"):
			player.set_workout_active(false)
		if player.has_method("set_input_enabled"):
			player.set_input_enabled(true)
	GameState.save_game()
	workout_finished.emit()


func is_active() -> bool:
	return _active


func get_phase() -> String:
	return _phase


func get_reps_done() -> int:
	return _reps_done


func get_target_reps() -> int:
	return _target_reps


func get_zone_center() -> float:
	return _zone_center


## Для тестов: поставить маркер в нужное место шкалы.
func debug_set_marker(value: float) -> void:
	_marker = clampf(value, 0.0, 1.0)
	_refresh_ui()


class RhythmBar extends Control:
	var marker := 0.0
	var zone_center := 0.5
	var zone_width := 0.24

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.12, 0.15, 0.2, 0.95))
		var zone_x := (zone_center - zone_width * 0.5) * w
		draw_rect(Rect2(zone_x, 0.0, zone_width * w, h), Color(0.35, 0.72, 0.44, 0.9))
		var mx := marker * w
		draw_rect(Rect2(mx - 3.0, -4.0, 6.0, h + 8.0), Color(1.0, 0.78, 0.38, 1.0))

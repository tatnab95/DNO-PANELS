extends CanvasLayer
## Меню паузы (Esc). Игровое время НЕ останавливается: дерево не ставится на паузу,
## мир, анимации и расход ресурсов продолжаются. Блокируется только управление
## игроком и освобождается курсор.
## В панели показываются живые ресурсы игрока (еда, вода, силы) и блок «Персонаж»:
## день/часы, сон, бег, подтягивания, мышцы и грузоподъёмность.

signal resumed
signal returned_to_menu

@export var player_path: NodePath = ^"../Player"
@export_file("*.tscn") var main_menu_scene: String = "res://scenes/MainMenu.tscn"

@onready var _root: Control = $Root
@onready var _hud: CanvasLayer = get_node_or_null(^"../HUD")
@onready var _resume_button: Button = %ResumeButton
@onready var _menu_button: Button = %MenuButton
@onready var _quit_button: Button = %QuitButton
@onready var _food_bar: ProgressBar = %FoodBar
@onready var _water_bar: ProgressBar = %WaterBar
@onready var _stamina_bar: ProgressBar = %StaminaBar
@onready var _food_value: Label = %FoodValue
@onready var _water_value: Label = %WaterValue
@onready var _stamina_value: Label = %StaminaValue

var _player: Node
var _fade_tween: Tween
var _progress_time: Label
var _progress_condition: Label
var _progress_run: Label
var _progress_pull: Label
var _progress_lift: Label
var _progress_hint: Label


func _ready() -> void:
	GameState._ensure_init()
	_player = get_node_or_null(player_path)
	_root.visible = false
	_root.modulate.a = 0.0
	_resume_button.pressed.connect(close)
	_menu_button.pressed.connect(_on_menu_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	_build_progress_card()
	set_process(false)


func _build_progress_card() -> void:
	var panel_box: VBoxContainer = _root.get_node_or_null("Margin/Layout/Main/Panel/Box")
	if panel_box == null:
		return
	var stats_card: PanelContainer = panel_box.get_node_or_null("StatsCard")
	var card := PanelContainer.new()
	card.name = "ProgressCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if stats_card != null:
		var sb := stats_card.get_theme_stylebox("panel")
		if sb != null:
			card.add_theme_stylebox_override("panel", sb)
	var vbox := VBoxContainer.new()
	vbox.name = "ProgressBox"
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var title_src: Label = null
	if stats_card != null:
		title_src = stats_card.get_node_or_null("StatsBox/StatsTitle") as Label
	vbox.add_child(_make_label("ProgressTitle", "ПЕРСОНАЖ", title_src, 11, Color(1.0, 0.7, 0.56, 1.0)))
	_progress_time = _make_label("ProgressTime", "День 1 · 08:00 · Сон 100%", title_src, 12, Color(0.93, 0.91, 0.87, 1.0))
	vbox.add_child(_progress_time)
	_progress_condition = _make_label("ProgressCondition", "Состояние: Бодрый", title_src, 12, Color(0.64, 0.7, 0.77, 1.0))
	vbox.add_child(_progress_condition)
	_progress_run = _make_label("ProgressRun", "Бег: +0.0%", title_src, 12, Color(0.64, 0.7, 0.77, 1.0))
	vbox.add_child(_progress_run)
	_progress_pull = _make_label("ProgressPull", "Подтягивания: цель 1", title_src, 12, Color(0.64, 0.7, 0.77, 1.0))
	vbox.add_child(_progress_pull)
	_progress_lift = _make_label("ProgressLift", "Грузоподъёмность: 3.0 кг", title_src, 12, Color(0.64, 0.7, 0.77, 1.0))
	vbox.add_child(_progress_lift)
	_progress_hint = _make_label("ProgressHint", "E у кровати — сон 8 ч · E у турника — подтягивания", title_src, 11, Color(0.52, 0.57, 0.64, 1.0))
	vbox.add_child(_progress_hint)

	panel_box.add_child(card)
	var insert_index := 0
	if stats_card != null:
		insert_index = stats_card.get_index() + 1
	panel_box.move_child(card, mini(insert_index, panel_box.get_child_count() - 1))


func _make_label(node_name: String, text_value: String, font_source: Label, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text_value
	if font_source != null:
		label.add_theme_font_override("font", font_source.get_theme_font("font"))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func is_open() -> bool:
	return _root.visible


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	if is_open():
		return
	if _player != null:
		GameState.sync_player(_player.food, _player.water, _player.stamina)
		GameState.save_game()
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_root.visible = true
	_root.modulate.a = 0.0
	if _hud != null:
		_hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player != null:
		_player.set_input_enabled(false)
	_resume_button.grab_focus()
	_refresh_stats()
	set_process(true)
	_fade_tween = create_tween()
	_fade_tween.tween_property(_root, "modulate:a", 1.0, 0.16)


func close() -> void:
	if not is_open():
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_root.visible = false
	_root.modulate.a = 0.0
	if _hud != null:
		_hud.visible = true
	set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _player != null:
		_player.set_input_enabled(true)
	resumed.emit()


func _process(_delta: float) -> void:
	_refresh_stats()


func _refresh_stats() -> void:
	if _player == null:
		return
	var food_v: float = clampf(_player.food, 0.0, 1.0)
	var water_v: float = clampf(_player.water, 0.0, 1.0)
	var stamina_v: float = clampf(_player.stamina, 0.0, 1.0)
	_set_stat(_food_bar, _food_value, food_v)
	_set_stat(_water_bar, _water_value, water_v)
	_set_stat(_stamina_bar, _stamina_value, stamina_v)
	_refresh_progress()


func _refresh_progress() -> void:
	if _progress_time == null:
		return
	_progress_time.text = "%s · Сон %d%%" % [GameState.get_clock_text(), roundi(GameState.sleep_stat * 100.0)]
	_progress_condition.text = "Состояние: %s · Усталость мышц: %d%% (входит в стамину и темп подъёма)" % [
		GameState.get_condition_text(),
		roundi(GameState.arm_fatigue * 100.0),
	]
	var run_bonus := GameState.RUN_MAX_BONUS * 100.0 * GameState.run_progress
	_progress_run.text = "Бег: +%.1f%% к скорости (макс +%.0f%%) · %.0f м / %.0f с" % [
		run_bonus,
		GameState.RUN_MAX_BONUS * 100.0,
		GameState.run_distance_m,
		GameState.run_time_s,
	]
	_progress_pull.text = "Подтягивания: цель %d раз · тренировка %d%% (попыток %d, стамины %.2f)" % [
		GameState.get_pullup_target(),
		roundi(GameState.get_pullup_progress_ratio() * 100.0),
		GameState.arm_attempts,
		GameState.arm_stamina_spent,
	]
	var base_capacity := 3.0
	var grab := _player.get_node_or_null("PhysicsGrab")
	if grab != null and "lift_capacity_kg" in grab:
		base_capacity = float(grab.lift_capacity_kg)
	var capacity := base_capacity * GameState.get_total_lift_multiplier()
	var lift_text := "Грузоподъёмность: %.2f кг" % capacity
	if GameState.grip_debuff_stage == 1:
		lift_text += " · дебаф −75%% (продержится день, пропадёт после 2-го сна)"
	elif GameState.grip_debuff_stage == 2:
		lift_text += " · дебаф −75%% (пропадёт после следующего сна)"
	if GameState.lift_bonus_mult > 0.001:
		lift_text += " · бонус силы +%d%%" % roundi(GameState.lift_bonus_mult * 100.0)
	if GameState.arm_fatigue > 0.01:
		lift_text += " · забитость −%d%%" % roundi((1.0 - GameState.get_fatigue_lift_multiplier()) * 100.0)
	_progress_lift.text = lift_text


func _set_stat(bar: ProgressBar, label: Label, ratio: float) -> void:
	bar.value = ratio
	label.text = "%d%%" % roundi(ratio * 100.0)


func _on_menu_pressed() -> void:
	if _player != null:
		GameState.sync_player(_player.food, _player.water, _player.stamina)
	GameState.save_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	returned_to_menu.emit()
	get_tree().change_scene_to_file(main_menu_scene)


func _on_quit_pressed() -> void:
	if _player != null:
		GameState.sync_player(_player.food, _player.water, _player.stamina)
	GameState.save_game()
	get_tree().quit()

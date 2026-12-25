extends CanvasLayer
## Меню паузы (Esc). Игровое время НЕ останавливается: дерево не ставится на паузу,
## мир, анимации и расход ресурсов продолжаются. Блокируется только управление
## игроком и освобождается курсор.
## В панели показываются живые ресурсы игрока (еда, вода, силы).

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


func _ready() -> void:
	_player = get_node_or_null(player_path)
	_root.visible = false
	_root.modulate.a = 0.0
	_resume_button.pressed.connect(close)
	_menu_button.pressed.connect(_on_menu_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	set_process(false)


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


func _set_stat(bar: ProgressBar, label: Label, ratio: float) -> void:
	bar.value = ratio
	label.text = "%d%%" % roundi(ratio * 100.0)


func _on_menu_pressed() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	returned_to_menu.emit()
	get_tree().change_scene_to_file(main_menu_scene)


func _on_quit_pressed() -> void:
	get_tree().quit()

extends CanvasLayer
## Меню паузы (Esc). Игровое время НЕ останавливается: дерево не ставится на паузу,
## мир, анимации и расход ресурсов продолжаются. Блокируется только управление
## игроком и освобождается курсор.

signal resumed
signal returned_to_menu

@export var player_path: NodePath = ^"../Player"
@export_file("*.tscn") var main_menu_scene: String = "res://scenes/MainMenu.tscn"

@onready var _root: Control = $Root
@onready var _resume_button: Button = %ResumeButton
@onready var _menu_button: Button = %MenuButton
@onready var _quit_button: Button = %QuitButton

var _player: Node


func _ready() -> void:
	_player = get_node_or_null(player_path)
	_root.visible = false
	_resume_button.pressed.connect(close)
	_menu_button.pressed.connect(_on_menu_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)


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
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player != null:
		_player.set_input_enabled(false)
	_resume_button.grab_focus()


func close() -> void:
	if not is_open():
		return
	_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _player != null:
		_player.set_input_enabled(true)
	resumed.emit()


func _on_menu_pressed() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	returned_to_menu.emit()
	get_tree().change_scene_to_file(main_menu_scene)


func _on_quit_pressed() -> void:
	get_tree().quit()

extends Control
## Главное меню игры: рисованный вечерний двор с панельками, крупный заголовок,
## кнопки «Играть» (продолжить сохранение), «Новая игра» (сброс прогресса),
## «Управление» (оверлей с клавишами) и «Выход».

@export_file("*.tscn") var game_scene: String = "res://scenes/TestYard.tscn"

@onready var _play_button: Button = %PlayButton
@onready var _new_game_button: Button = %NewGameButton
@onready var _controls_button: Button = %ControlsButton
@onready var _quit_button: Button = %QuitButton
@onready var _controls_overlay: Control = %ControlsOverlay
@onready var _back_button: Button = %BackButton
@onready var _title_block: Control = %TitleBlock

var _overlay_tween: Tween


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_controls_overlay.visible = false
	_controls_overlay.modulate.a = 0.0
	_play_button.pressed.connect(_on_play_pressed)
	_new_game_button.pressed.connect(_on_new_game_pressed)
	_controls_button.pressed.connect(_open_controls)
	_quit_button.pressed.connect(_on_quit_pressed)
	_back_button.pressed.connect(_close_controls)
	_play_button.grab_focus()
	# мягкое появление меню
	modulate.a = 0.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 1.0, 0.35)
	if _title_block != null:
		_title_block.modulate.a = 0.0
		tween.tween_property(_title_block, "modulate:a", 1.0, 0.5).set_delay(0.08)


func _unhandled_input(event: InputEvent) -> void:
	if _controls_overlay.visible and event.is_action_pressed("ui_cancel"):
		_close_controls()
		get_viewport().set_input_as_handled()


func _open_controls() -> void:
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.kill()
	_controls_overlay.visible = true
	_controls_overlay.modulate.a = 0.0
	_overlay_tween = create_tween()
	_overlay_tween.tween_property(_controls_overlay, "modulate:a", 1.0, 0.18)
	_back_button.grab_focus()


func _close_controls() -> void:
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.kill()
	_controls_overlay.visible = false
	_controls_overlay.modulate.a = 0.0
	_controls_button.grab_focus()


func _on_play_pressed() -> void:
	GameState.begin_continue()
	get_tree().change_scene_to_file(game_scene)


func _on_new_game_pressed() -> void:
	GameState.begin_new_game()
	get_tree().change_scene_to_file(game_scene)


func _on_quit_pressed() -> void:
	get_tree().quit()

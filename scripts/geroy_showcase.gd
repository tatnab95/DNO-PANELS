extends Node3D

const ANIMATION_KEYS := {
	KEY_1: "Idle",
	KEY_I: "Idle",
	KEY_2: "Walk",
	KEY_W: "Walk",
}

@onready var animations: AnimationPlayer = $Geroy/AnimationPlayer
@onready var status_label: Label = $UI/Panel/VBox/Status

var current_animation := ""
var is_paused := false


func _ready() -> void:
	_setup_looping_animations()
	play_animation("Idle")


func _setup_looping_animations() -> void:
	for animation_name in ["Idle", "Walk"]:
		if not animations.has_animation(animation_name):
			continue
		var animation := animations.get_animation(animation_name)
		animation.loop_mode = Animation.LOOP_LINEAR


func play_animation(animation_name: String) -> void:
	if not animations.has_animation(animation_name):
		return
	if current_animation == animation_name and animations.is_playing():
		return
	current_animation = animation_name
	animations.play(animation_name)
	is_paused = false
	animations.speed_scale = 1.0
	_update_status()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if ANIMATION_KEYS.has(event.keycode):
			play_animation(ANIMATION_KEYS[event.keycode])
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_SPACE:
			is_paused = not is_paused
			animations.speed_scale = 0.0 if is_paused else 1.0
			_update_status()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R:
			animations.seek(0.0, true)
			_update_status()
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_update_status()


func _update_status() -> void:
	if status_label == null:
		return
	var state := "пауза" if is_paused else "играет"
	status_label.text = "Анимация: %s  ·  %s" % [current_animation, state]

extends Node3D
## Кровать: подойти и нажать E — поспать 8 часов.
## Сон списывает 25% еды и воды, восстанавливает стамину, даёт дебаф «Сонный»
## и запускает восстановление мышц/прогресса подтягиваний.

@export var player_path: NodePath = ^"../Player"
@export var interact_radius: float = 2.8
@export var sleep_enabled: bool = true


func _unhandled_input(event: InputEvent) -> void:
	if not sleep_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if can_sleep():
			sleep_now()
			get_viewport().set_input_as_handled()


func _get_player() -> Node3D:
	return get_node_or_null(player_path) as Node3D


func can_sleep() -> bool:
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
	var offset := player.global_position - global_position
	var flat := Vector2(offset.x, offset.z).length()
	return flat <= interact_radius and absf(offset.y) <= 2.5


## Поспать 8 часов: обновляет состояние партии, ресурсы игрока и запускает анимацию потягивания.
func sleep_now() -> Dictionary:
	var player := _get_player()
	if player != null:
		GameState.sync_player(player.food, player.water, player.stamina)
	var result := GameState.sleep(player)
	if player != null and player.has_method("play_stretch_animation"):
		player.play_stretch_animation(2.0)
	return result

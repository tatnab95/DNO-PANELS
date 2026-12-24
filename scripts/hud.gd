extends CanvasLayer
## HUD: еда, вода и стамина. Без подсказок клавиш — только ресурсы.
## Значения берёт у игрока (food, water, stamina в диапазоне 0..1) каждый кадр,
## полосы и проценты плавно догоняют реальные значения.

@export var player_path: NodePath = ^"../Player"

@onready var _food_bar: ProgressBar = %FoodBar
@onready var _water_bar: ProgressBar = %WaterBar
@onready var _stamina_bar: ProgressBar = %StaminaBar
@onready var _food_value: Label = %FoodValue
@onready var _water_value: Label = %WaterValue
@onready var _stamina_value: Label = %StaminaValue

var _player: Node
var _shown_food := 1.0
var _shown_water := 1.0
var _shown_stamina := 1.0


func _ready() -> void:
	_player = get_node_or_null(player_path)
	if _player == null:
		_apply()
		return
	_shown_food = _player.food
	_shown_water = _player.water
	_shown_stamina = _player.stamina
	_apply()


func _process(delta: float) -> void:
	if _player == null:
		return
	var k := 1.0 - exp(-14.0 * delta)
	_shown_food = lerpf(_shown_food, _player.food, k)
	_shown_water = lerpf(_shown_water, _player.water, k)
	_shown_stamina = lerpf(_shown_stamina, _player.stamina, k)
	_apply()


func _apply() -> void:
	_set_stat(_food_bar, _food_value, _shown_food)
	_set_stat(_water_bar, _water_value, _shown_water)
	_set_stat(_stamina_bar, _stamina_value, _shown_stamina)


func _set_stat(bar: ProgressBar, label: Label, ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	bar.value = clamped
	label.text = "%d%%" % roundi(clamped * 100.0)

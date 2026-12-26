extends CanvasLayer
## HUD в духе Sons of the Forest: компактные круглые индикаторы с иконками
## (сила, вода, еда, сон, стамина), день/часы и активные состояния.
## Усталость мышц отдельно не показывается — она входит в показатель стамины
## (снижает запас и восстановление) и влияет на скорость подъёма предметов.
## Внизу скрыта старая линейная разметка (Legacy) для совместимости тестов.

@export var player_path: NodePath = ^"../Player"

@onready var _food_bar: ProgressBar = %FoodBar
@onready var _water_bar: ProgressBar = %WaterBar
@onready var _stamina_bar: ProgressBar = %StaminaBar
@onready var _sleep_bar: ProgressBar = %SleepBar
@onready var _food_value: Label = %FoodValue
@onready var _water_value: Label = %WaterValue
@onready var _stamina_value: Label = %StaminaValue
@onready var _sleep_value: Label = %SleepValue
@onready var _root: Control = $Root

const FONT_PATH := "res://assets/ui/fonts/Play-Bold.ttf"
const ICON_FOOD := "res://assets/ui/icons/food.svg"
const ICON_WATER := "res://assets/ui/icons/water.svg"
const ICON_STAMINA := "res://assets/ui/icons/stamina.svg"
const ICON_SLEEP := "res://assets/ui/icons/sleep.svg"
const ICON_STRENGTH := "res://assets/ui/icons/strength.svg"

var _player: Node
var _shown_food := 1.0
var _shown_water := 1.0
var _shown_stamina := 1.0
var _shown_sleep := 1.0
var _shown_strength := 0.0

var _food_ring: HudRing
var _water_ring: HudRing
var _stamina_ring: HudRing
var _sleep_ring: HudRing
var _strength_ring: HudRing
var _clock_label: Label


func _ready() -> void:
	GameState._ensure_init()
	_player = get_node_or_null(player_path)
	_build_ui()
	_shown_sleep = GameState.sleep_stat
	_shown_strength = GameState.get_strength_ratio()
	if _player != null:
		_shown_food = _player.food
		_shown_water = _player.water
		_shown_stamina = _player.stamina
	_apply()


func _build_ui() -> void:
	var cluster := HBoxContainer.new()
	cluster.name = "RingCluster"
	cluster.position = Vector2(16.0, 10.0)
	cluster.add_theme_constant_override("separation", 6)
	cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cluster)

	_strength_ring = _make_ring("StrengthRing", ICON_STRENGTH, Color(0.95, 0.56, 0.32, 1.0))
	cluster.add_child(_strength_ring)
	_water_ring = _make_ring("WaterRing", ICON_WATER, Color(0.4, 0.68, 0.9, 1.0))
	cluster.add_child(_water_ring)
	_food_ring = _make_ring("FoodRing", ICON_FOOD, Color(0.91, 0.64, 0.31, 1.0))
	cluster.add_child(_food_ring)
	_sleep_ring = _make_ring("SleepRing", ICON_SLEEP, Color(0.72, 0.58, 0.95, 1.0))
	cluster.add_child(_sleep_ring)
	_stamina_ring = _make_ring("StaminaRing", ICON_STAMINA, Color(0.5, 0.81, 0.56, 1.0))
	cluster.add_child(_stamina_ring)

	# День и часы — маленькая плашка под кольцами.
	var clock_panel := PanelContainer.new()
	clock_panel.name = "ClockPanel"
	clock_panel.position = Vector2(16.0, 88.0)
	clock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.047, 0.063, 0.086, 0.82)
	sb.border_color = Color(1, 1, 1, 0.07)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(11)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	clock_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(clock_panel)
	_clock_label = Label.new()
	_clock_label.name = "ClockLabel"
	if _clock_label != null:
		_clock_label.add_theme_font_override("font", load(FONT_PATH))
		_clock_label.add_theme_font_size_override("font_size", 12)
		_clock_label.add_theme_color_override("font_color", Color(0.92, 0.9, 0.86, 1.0))
		_clock_label.text = GameState.get_clock_text()
		clock_panel.add_child(_clock_label)


func _make_ring(node_name: String, icon_path: String, accent: Color) -> HudRing:
	var ring := HudRing.new()
	ring.name = node_name
	ring.icon_texture = load(icon_path)
	ring.accent = accent
	ring.value = 0.0
	ring.caption = "0%"
	return ring


func _process(delta: float) -> void:
	var k := 1.0 - exp(-14.0 * delta)
	_shown_sleep = lerpf(_shown_sleep, GameState.sleep_stat, k)
	_shown_strength = lerpf(_shown_strength, GameState.get_strength_ratio(), k)
	if _player != null:
		_shown_food = lerpf(_shown_food, _player.food, k)
		_shown_water = lerpf(_shown_water, _player.water, k)
		_shown_stamina = lerpf(_shown_stamina, _player.stamina, k)
	_apply()


func _apply() -> void:
	# Скрытая старая разметка (для совместимости).
	_set_stat(_food_bar, _food_value, _shown_food)
	_set_stat(_water_bar, _water_value, _shown_water)
	_set_stat(_stamina_bar, _stamina_value, _shown_stamina)
	_set_stat(_sleep_bar, _sleep_value, _shown_sleep)

	if _food_ring != null:
		_food_ring.value = _shown_food
		_food_ring.accent = Color(0.91, 0.64, 0.31, 1.0)
		_food_ring.caption = "%d%%" % roundi(clampf(_shown_food, 0.0, 1.0) * 100.0)
		_food_ring.caption_color = Color(0.92, 0.9, 0.86, 1.0)
	if _water_ring != null:
		_water_ring.value = _shown_water
		_water_ring.accent = Color(0.4, 0.68, 0.9, 1.0)
		_water_ring.caption = "%d%%" % roundi(clampf(_shown_water, 0.0, 1.0) * 100.0)
		_water_ring.caption_color = Color(0.92, 0.9, 0.86, 1.0)
	if _stamina_ring != null:
		# Усталость входит в стамину: кольцо тускнеет/оранжевеет, а запас снижается.
		var fatigue := clampf(GameState.arm_fatigue, 0.0, 1.0)
		var stamina_color := Color(0.5, 0.81, 0.56, 1.0).lerp(Color(0.95, 0.56, 0.25, 1.0), clampf(fatigue * 1.4, 0.0, 1.0))
		if _shown_stamina < 0.2:
			stamina_color = Color(0.9, 0.3, 0.28, 1.0)
		_stamina_ring.value = _shown_stamina
		_stamina_ring.accent = stamina_color
		_stamina_ring.caption = "%d%%" % roundi(clampf(_shown_stamina, 0.0, 1.0) * 100.0)
		_stamina_ring.caption_color = Color(0.92, 0.9, 0.86, 1.0)
	if _sleep_ring != null:
		var sleepy := GameState.is_sleepy()
		_sleep_ring.value = _shown_sleep
		_sleep_ring.accent = Color(1.0, 0.55, 0.32, 1.0) if sleepy else Color(0.72, 0.58, 0.95, 1.0)
		_sleep_ring.caption = "СОННЫЙ" if sleepy else "%d%%" % roundi(clampf(_shown_sleep, 0.0, 1.0) * 100.0)
		_sleep_ring.caption_color = Color(1.0, 0.66, 0.45, 1.0) if sleepy else Color(0.92, 0.9, 0.86, 1.0)
	if _strength_ring != null:
		var debuffed := GameState.grip_debuff_stage > 0
		_strength_ring.value = _shown_strength
		_strength_ring.accent = Color(0.92, 0.32, 0.28, 1.0) if debuffed else Color(0.95, 0.56, 0.32, 1.0)
		_strength_ring.caption = "−75%" if debuffed else "%d%%" % roundi(clampf(_shown_strength, 0.0, 1.0) * 100.0)
		_strength_ring.caption_color = Color(1.0, 0.55, 0.45, 1.0) if debuffed else Color(0.92, 0.9, 0.86, 1.0)
		_strength_ring.dimmed = GameState.is_sleepy()
	if _clock_label != null:
		_clock_label.text = GameState.get_clock_text()


func _set_stat(bar: ProgressBar, label: Label, ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	bar.value = clamped
	label.text = "%d%%" % roundi(clamped * 100.0)

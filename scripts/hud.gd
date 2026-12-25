extends CanvasLayer
## HUD: еда, вода и стамина + всплывающие сообщения о еде и напитках.
## Значения берёт у игрока (food, water, stamina в диапазоне 0..1) каждый кадр,
## полосы и проценты плавно догоняют реальные значения.

@export var player_path: NodePath = ^"../Player"

@onready var _food_bar: ProgressBar = %FoodBar
@onready var _water_bar: ProgressBar = %WaterBar
@onready var _stamina_bar: ProgressBar = %StaminaBar
@onready var _food_value: Label = %FoodValue
@onready var _water_value: Label = %WaterValue
@onready var _stamina_value: Label = %StaminaValue
@onready var _root: Control = $Root

var _player: Node
var _shown_food := 1.0
var _shown_water := 1.0
var _shown_stamina := 1.0
var _toast_root: Control
var _toast_label: Label
var _toast_left := 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path)
	_create_toast()
	_connect_grab()
	if _player == null:
		_apply()
		return
	_shown_food = _player.food
	_shown_water = _player.water
	_shown_stamina = _player.stamina
	_apply()


func _connect_grab() -> void:
	if _player == null:
		return
	var grab := _player.get_node_or_null("PhysicsGrab")
	if grab != null and grab.has_signal("consumed"):
		if not grab.consumed.is_connected(_on_consumed):
			grab.consumed.connect(_on_consumed)


func _create_toast() -> void:
	if _root == null:
		return
	_toast_root = CenterContainer.new()
	_toast_root.name = "ConsumeToast"
	_toast_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_root.anchor_left = 0.0
	_toast_root.anchor_right = 1.0
	_toast_root.anchor_top = 1.0
	_toast_root.anchor_bottom = 1.0
	_toast_root.offset_left = 0.0
	_toast_root.offset_right = 0.0
	_toast_root.offset_top = -150.0
	_toast_root.offset_bottom = -86.0
	_toast_root.visible = false
	_root.add_child(_toast_root)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.055, 0.085, 0.84)
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(1)
	sb.border_color = Color(1.0, 0.78, 0.55, 0.35)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	panel.add_theme_stylebox_override("panel", sb)
	_toast_root.add_child(panel)
	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var font := load("res://assets/ui/fonts/Play-Bold.ttf") as Font
	if font != null:
		_toast_label.add_theme_font_override("font", font)
	_toast_label.add_theme_font_size_override("font_size", 17)
	_toast_label.add_theme_color_override("font_color", Color(0.98, 0.95, 0.88, 1))
	panel.add_child(_toast_label)


func _on_consumed(item: RigidBody3D) -> void:
	if not is_instance_valid(item):
		return
	var title := str(item.call("get_title")) if item.has_method("get_title") else str(item.name)
	var kind := str(item.call("get_kind")) if item.has_method("get_kind") else ""
	var left := int(item.call("get_portions_left")) if item.has_method("get_portions_left") else 0
	var total := int(item.call("get_portions_total")) if item.has_method("get_portions_total") else 0
	var text := ""
	if kind == "food":
		text = "Съедено: %s  ·  %d/%d" % [title, left, total]
	else:
		text = "Выпито: %s  ·  %d/%d" % [title, left, total]
	_show_toast(text)


func _show_toast(text: String) -> void:
	if _toast_root == null or _toast_label == null:
		return
	_toast_label.text = text
	_toast_root.visible = true
	_toast_root.modulate.a = 1.0
	_toast_left = 2.4


func _update_toast(delta: float) -> void:
	if _toast_root == null or _toast_left <= 0.0:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		_toast_root.visible = false
	elif _toast_left < 0.45:
		_toast_root.modulate.a = clampf(_toast_left / 0.45, 0.0, 1.0)


func _process(delta: float) -> void:
	if _player == null:
		return
	var k := 1.0 - exp(-14.0 * delta)
	_shown_food = lerpf(_shown_food, _player.food, k)
	_shown_water = lerpf(_shown_water, _player.water, k)
	_shown_stamina = lerpf(_shown_stamina, _player.stamina, k)
	_apply()
	_update_toast(delta)


func _apply() -> void:
	_set_stat(_food_bar, _food_value, _shown_food)
	_set_stat(_water_bar, _water_value, _shown_water)
	_set_stat(_stamina_bar, _stamina_value, _shown_stamina)


func _set_stat(bar: ProgressBar, label: Label, ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	bar.value = clamped
	label.text = "%d%%" % roundi(clamped * 100.0)

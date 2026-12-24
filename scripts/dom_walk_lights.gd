extends Node3D
## Динамический свет в окнах всех пятиэтажек двора (TestDomWalk).
## Только эмиссия материалов комнат (без Light3D): случайные окна горят/гаснут.
## N — день / вечер / ночь, R — пересветить, 1 / 2 / 3 — мало / средне / много.

const MODE_ORDER := ["day", "evening", "night"]

const MODES := {
	"day": {
		"sky_top": Color(0.46, 0.49, 0.55), "sky_horizon": Color(0.68, 0.70, 0.73),
		"sky_curve": 0.12, "sky_energy": 1.0,
		"ground_bottom": Color(0.30, 0.31, 0.33), "ground_horizon": Color(0.68, 0.70, 0.73),
		"ground_curve": 0.05, "ambient": Color(0.60, 0.63, 0.68), "ambient_energy": 0.7,
		"fog": Color(0.66, 0.68, 0.71), "fog_density": 0.012,
		"sun_color": Color(0.94, 0.95, 0.98), "sun_energy": 1.0,
		"title": "День",
	},
	"evening": {
		"sky_top": Color(0.030, 0.048, 0.110), "sky_horizon": Color(0.36, 0.24, 0.21),
		"sky_curve": 0.14, "sky_energy": 0.65,
		"ground_bottom": Color(0.012, 0.015, 0.022), "ground_horizon": Color(0.10, 0.08, 0.095),
		"ground_curve": 0.10, "ambient": Color(0.36, 0.44, 0.64), "ambient_energy": 0.48,
		"fog": Color(0.15, 0.15, 0.20), "fog_density": 0.010,
		"sun_color": Color(1.0, 0.68, 0.48), "sun_energy": 0.62,
		"title": "Вечер",
	},
	"night": {
		"sky_top": Color(0.006, 0.012, 0.035), "sky_horizon": Color(0.045, 0.065, 0.11),
		"sky_curve": 0.12, "sky_energy": 0.5,
		"ground_bottom": Color(0.005, 0.007, 0.012), "ground_horizon": Color(0.03, 0.04, 0.06),
		"ground_curve": 0.08, "ambient": Color(0.20, 0.26, 0.42), "ambient_energy": 0.34,
		"fog": Color(0.03, 0.04, 0.07), "fog_density": 0.012,
		"sun_color": Color(0.46, 0.56, 0.86), "sun_energy": 0.28,
		"title": "Ночь",
	},
}

@export_range(0.05, 0.95, 0.01) var lit_ratio: float = 0.42
@export var emit_color: Color = Color(1.0, 0.70, 0.40)
@export var cool_emit_color: Color = Color(0.72, 0.84, 1.0)
@export_range(0.0, 1.0, 0.01) var cool_chance: float = 0.07
@export_range(0.0, 4.0, 0.05) var emission_strength: float = 2.8
@export var auto_toggle_interval: float = 2.2
@export var start_mode: String = "evening"

var _rooms: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _colors: Array[Color] = []
var _energies: Array[float] = []
var _on: Array[bool] = []
var _lit_count := 0
var _mode := "evening"
var _timer := 0.0
var _rng := RandomNumberGenerator.new()

@onready var status_label: Label = get_node_or_null("LightsUI/Panel/VBox/Status")
@onready var time_label: Label = get_node_or_null("LightsUI/Panel/VBox/Time")
@onready var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment")
@onready var sun: DirectionalLight3D = get_node_or_null("Sun")


func _ready() -> void:
	_rng.randomize()
	_collect_rooms()
	_setup_materials()
	_mode = start_mode if MODES.has(start_mode) else "evening"
	_apply_mode(true)


func _collect_rooms() -> void:
	# все дома двора: узел Houses (дети-инстансы GLB с комнатами Room_*),
	# либо старый узел Pyatietazhka, либо всё дерево сцены.
	var root := get_node_or_null("Houses")
	if root == null:
		root = get_node_or_null("Pyatietazhka")
	if root == null:
		root = self
	_collect_recursive(root)


func _collect_recursive(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("Room_"):
			_rooms.append(child)
		_collect_recursive(child)


func _first_material(mi: MeshInstance3D) -> StandardMaterial3D:
	if mi.mesh == null:
		return null
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		if mat is StandardMaterial3D:
			return mat
	return null


func _setup_materials() -> void:
	for room in _rooms:
		var src := _first_material(room)
		var mat: StandardMaterial3D = null
		if src != null:
			mat = src.duplicate()
			mat.emission_enabled = true
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission = emit_color
			if src.albedo_texture != null:
				mat.emission_texture = src.albedo_texture
			mat.emission_energy_multiplier = 0.0
			room.set_surface_override_material(0, mat)
		_mats.append(mat)
		_colors.append(emit_color)
		_energies.append(emission_strength)
		_on.append(false)


func _apply_mode(reroll: bool) -> void:
	var p: Dictionary = MODES[_mode]
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sm: ProceduralSkyMaterial = env.sky.sky_material
			sm.sky_top_color = p["sky_top"]
			sm.sky_horizon_color = p["sky_horizon"]
			sm.sky_curve = p["sky_curve"]
			sm.sky_energy_multiplier = p["sky_energy"]
			sm.ground_bottom_color = p["ground_bottom"]
			sm.ground_horizon_color = p["ground_horizon"]
			sm.ground_curve = p["ground_curve"]
		env.ambient_light_color = p["ambient"]
		env.ambient_light_energy = p["ambient_energy"]
		env.fog_enabled = true
		env.fog_light_color = p["fog"]
		env.fog_density = p["fog_density"]
		env.fog_sky_affect = 0.5
	if sun != null:
		sun.light_color = p["sun_color"]
		sun.light_energy = p["sun_energy"]
	if _mode == "day":
		_all_off()
	else:
		if reroll:
			randomize_lights()
		else:
			_update_ui()
		_timer = 0.0


func _all_off() -> void:
	_lit_count = 0
	for i in _rooms.size():
		_on[i] = false
		if _mats[i] != null:
			_mats[i].emission_energy_multiplier = 0.0
	_update_ui()


func randomize_lights() -> void:
	var n := _rooms.size()
	if n == 0:
		return
	if _mode == "day":
		_all_off()
		return
	var order := range(n)
	for i in range(n - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	var count := int(round(lit_ratio * n))
	_lit_count = 0
	for i in n:
		_on[i] = false
		if _mats[i] != null:
			_mats[i].emission_energy_multiplier = 0.0
	for k in n:
		var idx: int = order[k]
		_prepare_room(idx)
		if k < count:
			_apply(idx, true)
	_update_ui()


func _prepare_room(i: int) -> void:
	if _rng.randf() < cool_chance:
		_colors[i] = cool_emit_color
	else:
		_colors[i] = emit_color.lerp(Color(1.0, 0.84, 0.62), _rng.randf_range(0.0, 0.45))
	var mult := 1.0
	if _mode == "night":
		mult = 1.15
	_energies[i] = emission_strength * mult * _rng.randf_range(0.82, 1.12)


func _apply(i: int, on: bool) -> void:
	if _on[i] == on:
		return
	_on[i] = on
	_lit_count += 1 if on else -1
	var mat := _mats[i]
	if mat != null:
		mat.emission = _colors[i]
		mat.emission_energy_multiplier = _energies[i] if on else 0.0


func _auto_toggle() -> void:
	if _mode == "day" or _rooms.is_empty():
		return
	var n := _rooms.size()
	var i := _rng.randi_range(0, n - 1)
	var target := int(round(lit_ratio * n))
	if _on[i]:
		if _lit_count > max(1, target - 2):
			_prepare_room(i)
			_apply(i, false)
	elif _lit_count < min(n - 1, target + 2):
		_prepare_room(i)
		_apply(i, true)
	_update_ui()


func _process(delta: float) -> void:
	if _mode == "day" or auto_toggle_interval <= 0.0 or _rooms.is_empty():
		return
	_timer += delta
	if _timer >= auto_toggle_interval:
		_timer = 0.0
		_auto_toggle()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_N:
				var idx := MODE_ORDER.find(_mode)
				_mode = MODE_ORDER[(idx + 1) % MODE_ORDER.size()]
				_apply_mode(true)
				get_viewport().set_input_as_handled()
			KEY_R:
				_timer = 0.0
				randomize_lights()
				get_viewport().set_input_as_handled()
			KEY_1:
				lit_ratio = 0.15
				randomize_lights()
				get_viewport().set_input_as_handled()
			KEY_2:
				lit_ratio = 0.42
				randomize_lights()
				get_viewport().set_input_as_handled()
			KEY_3:
				lit_ratio = 0.75
				randomize_lights()
				get_viewport().set_input_as_handled()


func _update_ui() -> void:
	if status_label != null:
		if _mode == "day":
			status_label.text = "День — окна не горят (N — вечер)"
		else:
			status_label.text = "Горит окон: %d из %d" % [_lit_count, _rooms.size()]
	if time_label != null:
		time_label.text = "Время суток: %s  ·  N — сменить" % MODES[_mode]["title"]

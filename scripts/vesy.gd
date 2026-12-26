extends Node3D
## Весы: измеряют суммарную массу предметов (RigidBody3D) и игрока (CharacterBody3D),
## стоящих на платформе, и показывают результат только на экране самих весов
## (панели на HUD игрока нет).
##
## Размеры и координаты ниже — в локальных координатах модели «весы.glb»
## (после импорта Blender Z-up -> Godot Y-up):
##   платформа: y = 0.16, x ∈ [-0.46..0.46], z ∈ [-0.34..0.34],
##   бортик вокруг неё: до y = 0.1675, внешние границы x ±0.50, z ±0.38;
##   дисплей Vesy_Display: x ∈ [-0.49..-0.11], y ∈ [1.105..1.295], z ≈ -0.188 (лицом в +Z).
## API: get_total_weight(), get_measured_count(), get_measured_bodies(), force_update().

signal weight_changed(total_weight: float, object_count: int)

@export_group("Платформа")
## Верх платформы по локальной вертикали, м.
@export var deck_top_y: float = 0.16
## Полуразмеры зоны платформы (по внешнему краю бортика), м.
@export var deck_half_x: float = 0.50
@export var deck_half_z: float = 0.38
## Допуск касания платформы или предмета-подставки, м.
@export var contact_tolerance: float = 0.04
## Минимальное перекрытие по X/Z, чтобы предмет считался стоящим на платформе, м.
@export var min_overlap: float = 0.02
## Как часто пересчитывать вес, с.
@export var scan_interval: float = 0.05

@export_group("Экран весов")
## Локальные позиции надписей поверх дисплея Vesy_Display.
@export var weight_label_pos: Vector3 = Vector3(-0.315, 1.222, -0.182)
@export var unit_label_pos: Vector3 = Vector3(-0.140, 1.198, -0.182)
@export var count_label_pos: Vector3 = Vector3(-0.300, 1.138, -0.182)
@export var display_color: Color = Color(0.50, 1.0, 0.62, 1.0)
@export var display_font_size: int = 84
@export var display_pixel_size: float = 0.00138

@export_group("Игрок")
## Путь к игроку (CharacterBody3D), вес которого тоже показывается, если он стоит на платформе.
@export var player_path: NodePath = ^"../Player"
## Масса игрока, кг, добавляемая к показаниям весов.
@export var player_weight_kg: float = 75.0
## Полуразмер опоры игрока для проверки, что он стоит на платформе, м.
@export var player_foot_margin: float = 0.22

var _weight_label: Label3D
var _unit_label: Label3D
var _count_label: Label3D
var _player: Node3D

var _timer := 0.0
var _total_weight := 0.0
var _player_weight := 0.0
var _measured_count := 0
var _measured_bodies: Array[RigidBody3D] = []
var _last_emitted_cents := -1
var _last_emitted_count := -1
var _last_display_number := ""
var _last_display_count := -1


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node3D
	if _player == null:
		var tree := get_tree()
		var root: Node = tree.current_scene if tree.current_scene != null else tree.root
		if root != null:
			_player = root.get_node_or_null("Player") as Node3D
	_create_scale_display()
	_recalculate()


func _physics_process(delta: float) -> void:
	_timer += delta
	if _timer >= scan_interval:
		_timer = 0.0
		_recalculate()


# ---------------- Публичное API ----------------

## Суммарная масса предметов на платформе, кг.
func get_total_weight() -> float:
	return _total_weight


## Количество предметов на платформе.
func get_measured_count() -> int:
	return _measured_count


## Предметы, которые сейчас считаются стоящими на платформе.
func get_measured_bodies() -> Array[RigidBody3D]:
	return _measured_bodies.duplicate()


## Стоит ли сейчас игрок на платформе весов (его масса входит в get_total_weight()).
func is_player_on_scale() -> bool:
	return _player_weight > 0.0


## Пересчитать вес немедленно (например, из теста или после телепорта предмета).
func force_update() -> void:
	_recalculate()


## Текст, который сейчас показан на экране весов (крупные цифры).
func get_display_text() -> String:
	return _weight_label.text if _weight_label != null else ""


# ---------------- Внешний вид ----------------

func _create_scale_display() -> void:
	var font := load("res://assets/ui/fonts/Play-Bold.ttf") as Font
	_weight_label = _make_label3d("WeightDigits", "0.00", display_font_size, display_pixel_size, weight_label_pos, font, display_color, 6)
	_unit_label = _make_label3d("WeightUnit", "кг", 28, display_pixel_size, unit_label_pos, font, Color(display_color.r, display_color.g, display_color.b, 0.88), 4)
	_count_label = _make_label3d("WeightCount", "предметов: 0", 22, display_pixel_size, count_label_pos, font, Color(display_color.r * 0.8, display_color.g * 0.9, display_color.b * 0.85, 0.92), 4)


func _make_label3d(label_name: String, text: String, font_size: int, pixel_size: float, pos: Vector3, font: Font, color: Color, outline: int) -> Label3D:
	var lbl := Label3D.new()
	lbl.name = label_name
	lbl.text = text
	lbl.font = font
	lbl.font_size = font_size
	lbl.pixel_size = pixel_size
	lbl.modulate = color
	lbl.outline_size = outline
	lbl.outline_modulate = Color(0.01, 0.07, 0.03, 0.95)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.shaded = false
	lbl.double_sided = false
	lbl.no_depth_test = false
	lbl.position = pos
	add_child(lbl)
	return lbl


# ---------------- Измерение ----------------

func _recalculate() -> void:
	var inv := global_transform.affine_inverse()
	var tree := get_tree()
	var root: Node = tree.current_scene if tree.current_scene != null else tree.root
	var found: Array = root.find_children("*", "RigidBody3D", true, false)
	var entries: Array[Dictionary] = []

	for node in found:
		var rb := node as RigidBody3D
		if rb == null or not is_instance_valid(rb) or rb.is_queued_for_deletion() or not rb.is_inside_tree():
			continue
		if rb.has_meta("held_by_grab") and bool(rb.get_meta("held_by_grab")):
			continue
		var box := _rigid_body_local_aabb(rb, inv)
		if box.size == Vector3.ZERO:
			continue
		entries.append({"body": rb, "box": box, "counted": false, "mass": maxf(0.0, rb.mass)})

	# 1) Предметы, которые непосредственно стоят на платформе (или на её бортике).
	for e in entries:
		var b: AABB = e["box"]
		if b.position.y >= deck_top_y - contact_tolerance and b.position.y <= deck_top_y + contact_tolerance and _overlaps_deck(b):
			e["counted"] = true

	# 2) Предметы, стоящие на уже учтённых предметах (стопкой).
	var changed := true
	var guard := 0
	while changed and guard < 16:
		changed = false
		guard += 1
		for e in entries:
			if e["counted"]:
				continue
			var b: AABB = e["box"]
			for s in entries:
				if not s["counted"]:
					continue
				var sb: AABB = s["box"]
				if absf(b.position.y - sb.end.y) <= contact_tolerance and _overlaps_xz(b, sb):
					e["counted"] = true
					changed = true
					break

	var total := 0.0
	var count := 0
	var measured: Array[RigidBody3D] = []
	for e in entries:
		if e["counted"]:
			total += float(e["mass"])
			count += 1
			measured.append(e["body"] as RigidBody3D)

	_player_weight = player_weight_kg if _is_player_on_deck() else 0.0
	_total_weight = total + _player_weight
	_measured_count = count
	_measured_bodies = measured
	_apply_readout()

	var cents := roundi(_total_weight * 100.0)
	if cents != _last_emitted_cents or count != _last_emitted_count:
		_last_emitted_cents = cents
		_last_emitted_count = count
		weight_changed.emit(_total_weight, _measured_count)


## Стоит ли игрок обеими ногами/корпусом на платформе весов.
func _is_player_on_deck() -> bool:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		return false
	if _player is CharacterBody3D:
		var body := _player as CharacterBody3D
		if body.has_method("is_on_floor") and not body.is_on_floor():
			return false
	var local: Vector3 = global_transform.affine_inverse() * _player.global_position
	if absf(local.y - deck_top_y) > contact_tolerance:
		return false
	var foot := AABB(
		Vector3(local.x - player_foot_margin, local.y, local.z - player_foot_margin),
		Vector3(player_foot_margin * 2.0, 0.01, player_foot_margin * 2.0)
	)
	return _overlaps_deck(foot) and _is_over_deck_center(local, player_foot_margin)


func _is_over_deck_center(local: Vector3, margin: float) -> bool:
	return absf(local.x) <= deck_half_x + margin and absf(local.z) <= deck_half_z + margin


func _apply_readout() -> void:
	var number_text := _format_number(_total_weight)
	if number_text != _last_display_number:
		_last_display_number = number_text
		if _weight_label != null:
			_weight_label.text = number_text
	if _measured_count != _last_display_count:
		_last_display_count = _measured_count
		var count_text := "предметов: %d" % _measured_count
		if _count_label != null:
			_count_label.text = count_text


func _format_number(value: float) -> String:
	if absf(value) < 0.005:
		value = 0.0
	return "%.2f" % value


func _overlaps_deck(b: AABB) -> bool:
	var ox := minf(b.end.x, deck_half_x) - maxf(b.position.x, -deck_half_x)
	var oz := minf(b.end.z, deck_half_z) - maxf(b.position.z, -deck_half_z)
	return ox >= min_overlap and oz >= min_overlap


func _overlaps_xz(a: AABB, b: AABB) -> bool:
	var ox := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var oz := minf(a.end.z, b.end.z) - maxf(a.position.z, b.position.z)
	return ox >= min_overlap and oz >= min_overlap


## AABB тела в локальных координатах весов (через коллайдеры, иначе по мешам).
func _rigid_body_local_aabb(rb: RigidBody3D, inv: Transform3D) -> AABB:
	var acc := AABB()
	var any := false

	var shapes := rb.find_children("*", "CollisionShape3D", true, false)
	for node in shapes:
		var cs := node as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null or not cs.is_inside_tree():
			continue
		var shape_box := _shape_local_aabb(cs.shape)
		if shape_box.size == Vector3.ZERO:
			continue
		var xf: Transform3D = inv * cs.global_transform
		for c in _aabb_corners(shape_box):
			var p: Vector3 = xf * c
			if not any:
				acc = AABB(p, Vector3.ZERO)
				any = true
			else:
				acc = acc.expand(p)

	if not any:
		var meshes := rb.find_children("*", "MeshInstance3D", true, false)
		for node in meshes:
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null or not mi.is_inside_tree():
				continue
			var xf2: Transform3D = inv * mi.global_transform
			var mesh_box: AABB = mi.mesh.get_aabb()
			for c in _aabb_corners(mesh_box):
				var p2: Vector3 = xf2 * c
				if not any:
					acc = AABB(p2, Vector3.ZERO)
					any = true
				else:
					acc = acc.expand(p2)

	return acc


func _shape_local_aabb(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var s: Vector3 = (shape as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if shape is SphereShape3D:
		var r: float = (shape as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(2.0 * r, 2.0 * r, 2.0 * r))
	if shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		return AABB(Vector3(-cap.radius, -cap.height * 0.5, -cap.radius), Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0))
	if shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		return AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	if shape is ConcavePolygonShape3D:
		var faces: PackedVector3Array = (shape as ConcavePolygonShape3D).get_faces()
		if faces.size() > 0:
			var box := AABB(faces[0], Vector3.ZERO)
			for i in range(1, faces.size()):
				box = box.expand(faces[i])
			return box
	if shape is ConvexPolygonShape3D:
		var pts: PackedVector3Array = (shape as ConvexPolygonShape3D).points
		if pts.size() > 0:
			var box2 := AABB(pts[0], Vector3.ZERO)
			for i in range(1, pts.size()):
				box2 = box2.expand(pts[i])
			return box2
	return AABB()


func _aabb_corners(b: AABB) -> Array[Vector3]:
	var p := b.position
	var e := b.end
	return [
		Vector3(p.x, p.y, p.z), Vector3(e.x, p.y, p.z),
		Vector3(p.x, e.y, p.z), Vector3(e.x, e.y, p.z),
		Vector3(p.x, p.y, e.z), Vector3(e.x, p.y, e.z),
		Vector3(p.x, e.y, e.z), Vector3(e.x, e.y, e.z),
	]

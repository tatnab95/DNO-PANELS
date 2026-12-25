class_name Consumable
extends RigidBody3D
## Съедобный или питьевой предмет.
## Пока предмет в руках: R — откусить / глотнуть / выпить порцию (кроме кофе: usable = false).
## Твёрдая еда (kind == "food") не сжимается целиком: от неё плоскостью отрезается часть
## (реальный разрез меша), кусок отделяется, немного летит/падает и исчезает.
## Напитки визуально не сжимаются: уменьшается число порций и масса,
## после последней порции предмет исчезает.
## API: consume_portion(player), is_depleted(), get_portions_left(), get_kind(), get_title().

signal portion_consumed(item: RigidBody3D, portions_left: int)
signal depleted(item: RigidBody3D)

const FoodSlicer := preload("res://scripts/food_slicer.gd")
const BitePieceScript := preload("res://scripts/bite_piece.gd")

## Порции на предмет и эффект одной порции (доли шкал 0..1).
const ITEMS := {
	# --- Твёрдая еда (едят по частям; отрезается кусок) ---
	"khlebzavod-6": {"title": "Хлеб №6", "kind": "food", "portions": 5, "food": 0.10, "water": 0.0, "stamina": 0.0},
	"doktor-khryun": {"title": "Колбаса «Доктор Хрюн»", "kind": "food", "portions": 4, "food": 0.12, "water": 0.0, "stamina": 0.0},
	"myasnoy-baron": {"title": "Колбаса «Мясной барон»", "kind": "food", "portions": 5, "food": 0.09, "water": 0.0, "stamina": 0.0},
	"babkin-karavai": {"title": "Каравай «Бабкин»", "kind": "food", "portions": 3, "food": 0.12, "water": 0.0, "stamina": 0.0},
	"student-noodles": {"title": "Лапша «Студент»", "kind": "food", "portions": 2, "food": 0.14, "water": 0.02, "stamina": 0.0},
	"sakura-vasyan-cup": {"title": "Лапша «Сакура ВасЯн»", "kind": "food", "portions": 2, "food": 0.18, "water": 0.03, "stamina": 0.0},
	# --- Напитки ---
	"rodnichok": {"title": "Вода «Родничок»", "kind": "drink", "portions": 4, "food": 0.0, "water": 0.12, "stamina": 0.0},
	"batareika": {"title": "Энергетик «Батарейка»", "kind": "drink", "portions": 3, "food": 0.0, "water": 0.08, "stamina": 0.06},
	"razgon": {"title": "Энергетик «Разгон»", "kind": "drink", "portions": 3, "food": 0.0, "water": 0.08, "stamina": 0.07},
	"berezovaya-dusha": {"title": "Водка «Берёзовая душа»", "kind": "drink", "portions": 3, "food": 0.0, "water": 0.05, "stamina": 0.03},
	"chistogan": {"title": "Водка «Чистоган»", "kind": "drink", "portions": 3, "food": 0.0, "water": 0.04, "stamina": 0.02},
	"gromovskoe": {"title": "Пиво «Громовское»", "kind": "drink", "portions": 3, "food": 0.0, "water": 0.06, "stamina": 0.02},
	"ponyatiya": {"title": "Водка «Понятия»", "kind": "drink", "portions": 3, "food": 0.0, "water": 0.05, "stamina": 0.03},
	"tri-karasya": {"title": "Пиво «Три карася»", "kind": "drink", "portions": 3, "food": 0.0, "water": 0.06, "stamina": 0.02},
	# --- Кофе: пока нельзя использовать (usable = false, R не расходует порции) ---
	"bodry-ofis": {"title": "Кофе «Бодрый офис»", "kind": "coffee", "portions": 4, "food": 0.0, "water": 0.08, "stamina": 0.08, "usable": false},
	"madam-arabika": {"title": "Кофе «Мадам Арабика»", "kind": "coffee", "portions": 4, "food": 0.0, "water": 0.07, "stamina": 0.07, "usable": false},
}

## Как отрезается кусок у твёрдой еды: ось в локальных координатах предмета
## (откусываем со стороны +оси) и цвет среза («мякоть»).
const FOOD_CUT := {
	"khlebzavod-6": {"axis": Vector3(1, 0, 0), "color": Color(0.91, 0.80, 0.58)},
	"doktor-khryun": {"axis": Vector3(1, 0, 0), "color": Color(0.92, 0.66, 0.66)},
	"myasnoy-baron": {"axis": Vector3(1, 0, 0), "color": Color(0.60, 0.28, 0.24)},
	"babkin-karavai": {"axis": Vector3(1, 0, 0), "color": Color(0.90, 0.77, 0.52)},
	"student-noodles": {"axis": Vector3(1, 0, 0), "color": Color(0.94, 0.83, 0.55)},
	"sakura-vasyan-cup": {"axis": Vector3(0, 1, 0), "color": Color(0.94, 0.84, 0.58)},
}

@export var item_id: String = ""

var kind := ""
var title := ""
var usable := true
var portions_total := 0
var portions_left := 0
var food_per_portion := 0.0
var water_per_portion := 0.0
var stamina_per_portion := 0.0

var _depleted := false
var _model: Node3D
var _shape: CollisionShape3D
var _base_mass := 1.0
var _meshes: Array[Dictionary] = []
var _item_cut: Dictionary = {}
var _orig_axis_min := 0.0
var _orig_axis_max := 0.0
var _has_axis_bounds := false
var _cut_material: StandardMaterial3D


func _ready() -> void:
	if item_id == "":
		item_id = name
	var cfg: Dictionary = ITEMS.get(item_id, {})
	if cfg.is_empty():
		return
	title = cfg["title"]
	kind = cfg["kind"]
	usable = bool(cfg.get("usable", true))
	portions_total = int(cfg["portions"])
	portions_left = portions_total
	food_per_portion = float(cfg["food"])
	water_per_portion = float(cfg["water"])
	stamina_per_portion = float(cfg["stamina"])
	_model = get_node_or_null("Model") as Node3D
	_shape = get_node_or_null("Shape") as CollisionShape3D
	_base_mass = mass
	if kind == "food" and FOOD_CUT.has(item_id):
		_item_cut = FOOD_CUT[item_id]
		if _model != null:
			_collect_meshes(_model, Transform3D.IDENTITY)
		_compute_orig_axis_bounds()


func _collect_meshes(node: Node, xf: Transform3D) -> void:
	var local := xf
	if node is Node3D:
		local = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			_meshes.append({"node": mi, "to_body": local})
	for c in node.get_children():
		_collect_meshes(c, local)


func _compute_orig_axis_bounds() -> void:
	if _meshes.is_empty():
		return
	var axis: Vector3 = (_item_cut["axis"] as Vector3).normalized()
	var aabb := AABB()
	var any := false
	for e in _meshes:
		var mi: MeshInstance3D = e["node"]
		if mi.mesh == null:
			continue
		var box: AABB = (e["to_body"] as Transform3D) * mi.mesh.get_aabb()
		if not any:
			aabb = box
			any = true
		else:
			aabb = aabb.merge(box)
	if not any:
		return
	var min_p := aabb.position
	var max_p := aabb.position + aabb.size
	var lo := INF
	var hi := -INF
	for ix in 2:
		for iy in 2:
			for iz in 2:
				var corner := Vector3(
					max_p.x if ix == 1 else min_p.x,
					max_p.y if iy == 1 else min_p.y,
					max_p.z if iz == 1 else min_p.z
				)
				var a := corner.dot(axis)
				lo = minf(lo, a)
				hi = maxf(hi, a)
	_orig_axis_min = lo
	_orig_axis_max = hi
	_has_axis_bounds = hi > lo + 0.0001


func is_configured() -> bool:
	return portions_total > 0


func is_usable() -> bool:
	return usable and not _depleted and portions_left > 0


func get_kind() -> String:
	return kind


func get_title() -> String:
	return title


func get_portions_left() -> int:
	return portions_left


func get_portions_total() -> int:
	return portions_total


func is_depleted() -> bool:
	return _depleted


## Съесть / выпить одну порцию. Возвращает true, если порция использована.
func consume_portion(partaker: Node = null) -> bool:
	if not usable or _depleted or portions_left <= 0:
		return false
	portions_left -= 1
	if partaker != null and partaker.has_method("add_resources"):
		partaker.add_resources(food_per_portion, water_per_portion, stamina_per_portion)
	portion_consumed.emit(self, portions_left)
	if portions_left <= 0:
		_depleted = true
		depleted.emit(self)
		if kind == "food" and not _item_cut.is_empty() and _has_axis_bounds:
			# Последний кусок — всё оставшееся отделяется и пропадает.
			_bite_off(true)
		mass = maxf(0.05, _base_mass * 0.05)
		collision_layer = 0
		collision_mask = 0
		freeze = true
		visible = false
		queue_free()
	else:
		_update_visuals()
	return true


func _update_visuals() -> void:
	if portions_total <= 0:
		return
	if kind == "food" and not _item_cut.is_empty() and _has_axis_bounds:
		_bite_off(false)
	mass = maxf(0.05, _base_mass * float(portions_left) / float(portions_total))


## Отрезать от еды кусок. final = true — забрать всё оставшееся (последняя порция).
func _bite_off(final: bool) -> void:
	var axis: Vector3 = (_item_cut["axis"] as Vector3).normalized()
	var eaten := portions_total - portions_left
	var cut_a: float
	if final:
		cut_a = _orig_axis_min - maxf(0.01, (_orig_axis_max - _orig_axis_min) * 0.05)
	else:
		cut_a = _orig_axis_max - (float(eaten) / float(portions_total)) * (_orig_axis_max - _orig_axis_min)
	var cut_color: Color = _item_cut.get("color", Color(0.9, 0.78, 0.55))
	if _cut_material == null:
		_cut_material = StandardMaterial3D.new()
		_cut_material.albedo_color = cut_color
		_cut_material.roughness = 0.92
		_cut_material.metallic = 0.0
		_cut_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var parent_node := get_parent()
	var dir_world: Vector3 = (global_transform.basis * axis).normalized()
	var kept_aabb := AABB()
	var kept_any := false
	for e in _meshes:
		var mi: MeshInstance3D = e["node"]
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		var to_body: Transform3D = e["to_body"]
		# Плоскость реза в локальных координатах меша:
		# p_body = B·p + o; s = axis·(B·p + o) - cut_a = (B^T·axis)·p + (axis·o - cut_a)
		var n_local: Vector3 = to_body.basis.transposed() * axis
		var c_local: float = axis.dot(to_body.origin) - cut_a
		var res: Dictionary = FoodSlicer.slice_mesh(mi.mesh, n_local, c_local, _cut_material)
		var kept_mesh = res.get("kept")
		var piece_mesh = res.get("piece")
		if kept_mesh != null and not final:
			mi.mesh = kept_mesh
			var box: AABB = to_body * (kept_mesh as Mesh).get_aabb()
			if not kept_any:
				kept_aabb = box
				kept_any = true
			else:
				kept_aabb = kept_aabb.merge(box)
		else:
			mi.mesh = null
		if piece_mesh != null and parent_node != null:
			_spawn_piece(parent_node, mi.global_transform, piece_mesh, dir_world)
	if kept_any:
		_update_shape_from_aabb(kept_aabb)


func _update_shape_from_aabb(box: AABB) -> void:
	if _shape == null or not (_shape.shape is BoxShape3D):
		return
	var bs := _shape.shape as BoxShape3D
	bs.size = Vector3(maxf(box.size.x, 0.02), maxf(box.size.y, 0.02), maxf(box.size.z, 0.02))
	_shape.position = box.get_center()


func _spawn_piece(parent_node: Node, world_tf: Transform3D, mesh: Mesh, dir_world: Vector3) -> void:
	var piece := Node3D.new()
	piece.name = "BitePiece"
	piece.set_script(BitePieceScript)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var side := Vector3.UP.cross(dir_world)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var vel := dir_world * rng.randf_range(1.1, 1.6) + Vector3.UP * rng.randf_range(0.6, 1.0) + side * rng.randf_range(-0.5, 0.5)
	piece.set("velocity", vel)
	piece.set("spin", Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0)))
	piece.set("lifetime", 0.75)
	parent_node.add_child(piece)
	piece.global_transform = world_tf
	var pmi := MeshInstance3D.new()
	pmi.name = "Mesh"
	pmi.mesh = mesh
	piece.add_child(pmi)
	pmi.transform = Transform3D.IDENTITY

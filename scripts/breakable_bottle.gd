extends "res://scripts/consumable.gd"
## Водка, которая разбивается только от СИЛЬНОГО удара — например, при падении с высоты
## или жёстком броске. Лёгкое касание, перенос в руках, толчок или падение с небольшой
## высоты её не разбивают. После разбития появляются осколки и лужица, бутылка исчезает.

@export var break_speed: float = 5.0
@export var shard_count: int = 10
@export var shard_collision_layer: int = 4
@export var shard_color: Color = Color(0.78, 0.90, 0.98, 0.55)

var broken := false
## Скорости за последние два физических кадра: одну из них и берём как скорость удара.
var _speed_now := 0.0
var _speed_prev := 0.0


func _ready() -> void:
	super._ready()
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(_on_body_entered)


func _physics_process(_delta: float) -> void:
	if broken:
		return
	_speed_prev = _speed_now
	_speed_now = linear_velocity.length()


func _on_body_entered(body: Node) -> void:
	if broken or is_depleted():
		return
	# Пока бутылка в руках, удары о стены/предметы её не разбивают — только свободное падение/бросок.
	if has_meta("held_by_grab") and bool(get_meta("held_by_grab")):
		return
	var impact_speed := maxf(_speed_now, _speed_prev)
	impact_speed = maxf(impact_speed, linear_velocity.length())
	if body is RigidBody3D:
		impact_speed = maxf(impact_speed, (linear_velocity - (body as RigidBody3D).linear_velocity).length())
	if impact_speed >= break_speed:
		shatter()


## Разбить бутылку (вызывается при сильном ударе или из кода/теста).
func shatter(impact_velocity: Vector3 = Vector3.ZERO) -> void:
	if broken:
		return
	broken = true
	var origin := global_position
	var parent := get_parent()
	var shards_root := Node3D.new()
	shards_root.name = "VodkaShards"
	if parent != null:
		parent.add_child(shards_root)
		shards_root.global_position = origin
	else:
		shards_root.position = origin

	var glass := StandardMaterial3D.new()
	glass.albedo_color = shard_color
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.12
	glass.metallic = 0.1
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED

	var velocity_hint := impact_velocity if impact_velocity.length() > 0.01 else Vector3.ZERO
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(origin.snapped(Vector3.ONE * 0.01))
	for i in shard_count:
		var shard := RigidBody3D.new()
		shard.name = "Shard%d" % i
		shard.mass = 0.05
		shard.collision_layer = shard_collision_layer
		shard.collision_mask = 1
		var mesh := PrismMesh.new()
		mesh.size = Vector3(rng.randf_range(0.035, 0.08), rng.randf_range(0.04, 0.12), rng.randf_range(0.02, 0.045))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = glass
		shard.add_child(mi)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = mesh.size * 0.9
		cs.shape = box
		shard.add_child(cs)
		shards_root.add_child(shard)
		var ang := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(0.04, 0.2)
		shard.position = Vector3(cos(ang) * radius, rng.randf_range(-0.12, 0.15), sin(ang) * radius)
		shard.rotation = Vector3(rng.randf_range(-PI, PI), rng.randf_range(-PI, PI), rng.randf_range(-PI, PI))
		shard.linear_velocity = velocity_hint * 0.35 \
			+ Vector3(cos(ang), 0.35, sin(ang)).normalized() * rng.randf_range(1.0, 2.4) \
			+ Vector3.UP * rng.randf_range(0.7, 1.8)
		shard.angular_velocity = Vector3(rng.randf_range(-8, 8), rng.randf_range(-8, 8), rng.randf_range(-8, 8))

	# Лужица на полу под местом разбития.
	var puddle := MeshInstance3D.new()
	puddle.name = "Puddle"
	var disk := CylinderMesh.new()
	disk.top_radius = 0.32
	disk.bottom_radius = 0.40
	disk.height = 0.006
	disk.radial_segments = 24
	var liquid := StandardMaterial3D.new()
	liquid.albedo_color = Color(0.72, 0.82, 0.9, 0.32)
	liquid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid.roughness = 0.05
	puddle.mesh = disk
	puddle.material_override = liquid
	shards_root.add_child(puddle)
	var floor_y := origin.y - 0.3
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(origin + Vector3(0, 0.2, 0), origin + Vector3(0, -4.0, 0), 1)
			query.exclude = [get_rid()]
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				floor_y = (hit["position"] as Vector3).y + 0.004
	puddle.position = Vector3(0, floor_y - origin.y, 0)

	# Убираем бутылку из физики и захвата.
	collision_layer = 0
	collision_mask = 0
	freeze = true
	visible = false
	queue_free()

extends Node3D
## Отрезанный кусок еды: отделяется от предмета, немного летит/падает, крутится
## и пропадает (сжимается в точку и удаляется).

var velocity := Vector3.ZERO
var spin := Vector3.ZERO
var lifetime := 0.75

var _age := 0.0
var _base_scale := Vector3.ONE
var _base_captured := false


func _process(delta: float) -> void:
	if not _base_captured:
		_base_scale = scale
		_base_captured = true
	_age += delta
	velocity.y -= 7.5 * delta
	global_position += velocity * delta
	rotate_x(spin.x * delta)
	rotate_y(spin.y * delta)
	rotate_z(spin.z * delta)
	var t := _age / maxf(lifetime, 0.01)
	if t > 0.45:
		var k := clampf(1.0 - (t - 0.45) / 0.55, 0.0, 1.0)
		scale = _base_scale * k
	if _age >= lifetime:
		queue_free()

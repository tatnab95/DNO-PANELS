extends Control
## Фон меню паузы: затемнение, мягкая сетка, диагональные блики и виньетка.
## Игровая сцена остаётся видна сквозь затемнение (время в игре не останавливается).

var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(true)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4.0 or h < 4.0:
		return
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.015, 0.022, 0.038, 0.62))
	# тёплое пятно справа сверху
	var glow_center := Vector2(w * 0.88, h * 0.06)
	for i in 8:
		var r := 60.0 + float(i) * 70.0
		draw_circle(glow_center, r, Color(0.8, 0.35, 0.24, 0.012 * float(8 - i)))
	# нижнее затемнение
	for i in 12:
		var t := float(i) / 11.0
		draw_rect(Rect2(0.0, h * t, w, h / 11.0 + 1.0), Color(0.01, 0.015, 0.025, 0.20 * t))
	# движущаяся сетка
	var step := 72.0
	var off := fposmod(_t * 6.0, step)
	for ix in range(-1, int(w / step) + 2):
		var px := float(ix) * step + off
		draw_line(Vector2(px, 0.0), Vector2(px, h), Color(1, 1, 1, 0.018), 1.0)
	for iy in range(0, int(h / step) + 2):
		var py := float(iy) * step
		draw_line(Vector2(0.0, py), Vector2(w, py), Color(1, 1, 1, 0.018), 1.0)
	# медленные диагональные блики
	for k in 3:
		var base_x := fposmod(_t * (14.0 + float(k) * 6.0) + float(k) * 420.0, w + h * 1.2) - h * 0.6
		draw_line(Vector2(base_x, 0.0), Vector2(base_x - h, h), Color(0.8, 0.35, 0.24, 0.05), 2.0 + float(k))
	# виньетка по краям
	var bands := 16
	for i in bands:
		var t := float(i) / float(bands)
		var a := (1.0 - t) * 0.28
		var bw := 22.0
		draw_rect(Rect2(float(i) * bw, 0.0, bw + 1.0, h), Color(0, 0, 0, a))
		draw_rect(Rect2(w - float(i + 1) * bw, 0.0, bw + 1.0, h), Color(0, 0, 0, a))

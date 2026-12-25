extends Control
## Живой рисованный фон главного меню: закат над двором с панельками.
## Рисуется процедурно (без картинок): небо, солнце, панельные дома с окнами,
## забор, деревья, пылинки. Всё анимируется в _process.

var _t := 0.0
var _stars: Array[Dictionary] = []
var _dust: Array[Dictionary] = []
var _clouds: Array[Dictionary] = []
var _far_blocks: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	var rng := RandomNumberGenerator.new()
	rng.seed = 14081997
	for i in 90:
		_stars.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.0, 0.55),
			"r": rng.randf_range(0.7, 2.0),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.6, 2.2),
		})
	for i in 34:
		_dust.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.35, 0.95),
			"r": rng.randf_range(1.0, 2.3),
			"speed": rng.randf_range(0.008, 0.022),
			"phase": rng.randf_range(0.0, TAU),
		})
	for i in 6:
		_clouds.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.12, 0.52),
			"w": rng.randf_range(0.18, 0.42),
			"h": rng.randf_range(0.018, 0.04),
			"speed": rng.randf_range(0.002, 0.006),
			"alpha": rng.randf_range(0.035, 0.085),
		})
	var x := -0.02
	while x < 1.03:
		var bw := rng.randf_range(0.05, 0.12)
		var bh := rng.randf_range(0.10, 0.30)
		_far_blocks.append({"x": x, "w": bw, "h": bh, "seed": rng.randf_range(1.0, 100.0)})
		x += bw + rng.randf_range(-0.015, 0.02)
	set_process(true)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _hash01(a: float, b: float, s: float) -> float:
	var v := sin(a * 12.9898 + b * 78.233 + s * 37.719) * 43758.5453
	return fposmod(v, 1.0)


func _ellipse(center: Vector2, rx: float, ry: float, color: Color, segments: int = 28) -> void:
	var pts := PackedVector2Array()
	for i in segments:
		var ang := TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	draw_colored_polygon(pts, color)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4.0 or h < 4.0:
		return
	var horizon := h * 0.72
	_draw_sky(w, horizon)
	_draw_sun(w, h, horizon)
	_draw_stars(w, horizon)
	_draw_moon(w, h)
	_draw_clouds(w, h, horizon)
	_draw_far_skyline(w, h, horizon)
	_draw_houses(w, h, horizon)
	_draw_tree(w, h, horizon)
	_draw_ground(w, h, horizon)
	_draw_fence(w, h, horizon)
	_draw_dust(w, h)
	_draw_left_shade(w, h)


func _draw_sky(w: float, horizon: float) -> void:
	var top := Color(0.027, 0.043, 0.082)
	var mid := Color(0.075, 0.105, 0.175)
	var horiz := Color(0.38, 0.205, 0.185)
	var bands := 64
	for i in bands:
		var t := float(i) / float(bands - 1)
		var c: Color
		if t < 0.62:
			c = top.lerp(mid, t / 0.62)
		else:
			c = mid.lerp(horiz, (t - 0.62) / 0.38)
		draw_rect(Rect2(0.0, t * horizon, w, horizon / float(bands) + 1.5), c)


func _draw_sun(w: float, h: float, horizon: float) -> void:
	var c := Vector2(w * 0.615, horizon - h * 0.135)
	var base := Color(0.95, 0.58, 0.36)
	var radii := [h * 0.42, h * 0.30, h * 0.20, h * 0.14]
	for i in radii.size():
		var r: float = radii[i]
		draw_circle(c, r, Color(base.r, base.g, base.b, 0.035 + float(i) * 0.025))
	draw_circle(c, h * 0.088, Color(1.0, 0.79, 0.55, 0.95))
	draw_circle(c + Vector2(-h * 0.02, -h * 0.02), h * 0.06, Color(1.0, 0.88, 0.68, 0.55))


func _draw_stars(w: float, horizon: float) -> void:
	for s in _stars:
		var px: float = s["x"] * w
		var py: float = s["y"] * horizon
		var tw: float = 0.55 + 0.45 * sin(_t * s["speed"] + s["phase"])
		draw_circle(Vector2(px, py), s["r"], Color(0.86, 0.92, 1.0, 0.35 * tw))


func _draw_moon(w: float, h: float) -> void:
	var c := Vector2(w * 0.615, h * 0.125)
	var r := h * 0.045
	for i in 4:
		draw_circle(c, r * (2.9 - 0.5 * float(i)), Color(0.85, 0.87, 0.92, 0.028))
	draw_circle(c, r, Color(0.93, 0.90, 0.82, 0.95))
	draw_circle(c + Vector2(-r * 0.3, -r * 0.2), r * 0.18, Color(0.78, 0.76, 0.70, 0.35))
	draw_circle(c + Vector2(r * 0.25, r * 0.28), r * 0.13, Color(0.78, 0.76, 0.70, 0.30))
	draw_circle(c + Vector2(r * 0.1, -r * 0.42), r * 0.10, Color(0.78, 0.76, 0.70, 0.28))


func _draw_clouds(w: float, h: float, horizon: float) -> void:
	for c in _clouds:
		var cx: float = fposmod(c["x"] + _t * c["speed"], 1.3) - 0.15
		_ellipse(Vector2(cx * w, c["y"] * horizon), c["w"] * w * 0.5, c["h"] * h, Color(0.95, 0.66, 0.55, c["alpha"]))


func _draw_far_skyline(w: float, h: float, horizon: float) -> void:
	var col := Color(0.095, 0.13, 0.20, 0.95)
	for b in _far_blocks:
		var bx: float = b["x"] * w
		var bw: float = b["w"] * w
		var bh: float = b["h"] * h
		draw_rect(Rect2(bx, horizon - bh, bw, bh + 2.0), col)
		var cols := int(maxf(1.0, bw / (w * 0.011)))
		var floors := int(maxf(1.0, bh / (h * 0.024)))
		for f in floors:
			for c in cols:
				if _hash01(float(c), float(f), b["seed"]) < 0.22:
					var wx := bx + bw * (float(c) + 0.35) / float(cols)
					var wy := horizon - bh + bh * (float(f) + 0.3) / float(floors)
					draw_rect(
						Rect2(wx, wy, maxf(2.0, bw / float(cols) * 0.3), maxf(2.0, bh / float(floors) * 0.35)),
						Color(1.0, 0.78, 0.48, 0.22)
					)


func _draw_houses(w: float, h: float, horizon: float) -> void:
	_draw_house(Rect2(-w * 0.04, horizon - h * 0.46, w * 0.22, h * 0.46 + 4.0), 9, 4, Color(0.045, 0.068, 0.115), 0.22, 0.11)
	_draw_house(Rect2(w * 0.17, horizon - h * 0.36, w * 0.16, h * 0.36 + 4.0), 9, 4, Color(0.055, 0.082, 0.135), 0.27, 0.21)
	_draw_house(Rect2(w * 0.335, horizon - h * 0.21, w * 0.12, h * 0.21 + 4.0), 5, 3, Color(0.07, 0.10, 0.16), 0.26, 0.44)
	_draw_house(Rect2(w * 0.465, horizon - h * 0.30, w * 0.13, h * 0.30 + 4.0), 6, 3, Color(0.062, 0.092, 0.15), 0.30, 0.33)
	_draw_house(Rect2(w * 0.635, horizon - h * 0.43, w * 0.345, h * 0.43 + 4.0), 9, 5, Color(0.05, 0.076, 0.128), 0.30, 0.72)
	_draw_house(Rect2(w * 0.99, horizon - h * 0.33, w * 0.12, h * 0.33 + 4.0), 9, 3, Color(0.05, 0.076, 0.128), 0.28, 0.88)


func _draw_house(rect: Rect2, floors: int, cols: int, base_color: Color, lit_prob: float, seed_value: float) -> void:
	draw_rect(rect, base_color)
	# карниз крыши
	draw_rect(Rect2(rect.position.x - 2.0, rect.position.y - 4.0, rect.size.x + 4.0, 5.0), base_color.lightened(0.08))
	# тёплый блик заката по правому краю
	draw_rect(Rect2(rect.position.x + rect.size.x - 3.0, rect.position.y, 3.0, rect.size.y), Color(1.0, 0.62, 0.45, 0.12))
	var inner_x := rect.position.x + rect.size.x * 0.05
	var inner_w := rect.size.x * 0.90
	var inner_y := rect.position.y + rect.size.y * 0.07
	var inner_h := rect.size.y * 0.86
	for c in range(cols + 1):
		var x := inner_x + inner_w * float(c) / float(cols)
		draw_line(Vector2(x, inner_y), Vector2(x, inner_y + inner_h), Color(1, 1, 1, 0.035), 1.0)
	for f in range(floors + 1):
		var y := inner_y + inner_h * float(f) / float(floors)
		draw_line(Vector2(inner_x, y), Vector2(inner_x + inner_w, y), Color(1, 1, 1, 0.03), 1.0)
	var cw := inner_w / float(cols)
	var fh := inner_h / float(floors)
	var win_w := cw * 0.52
	var win_h := fh * 0.5
	for f in floors:
		for c in cols:
			var r := _hash01(float(c), float(f), seed_value)
			var wx := inner_x + float(c) * cw + (cw - win_w) * 0.5
			var wy := inner_y + float(f) * fh + (fh - win_h) * 0.42
			var wr := Rect2(wx, wy, win_w, win_h)
			if r < lit_prob:
				var flick := 0.82 + 0.18 * sin(_t * (0.6 + r * 7.0) + r * 41.0)
				var warm := Color(1.0, 0.74, 0.42, 0.92 * flick)
				if r < lit_prob * 0.18:
					warm = Color(0.72, 0.85, 1.0, 0.72 * flick)
				draw_rect(wr, warm)
				# рамка окна
				draw_rect(wr, Color(0.04, 0.05, 0.08, 0.75), false, 1.0)
			else:
				draw_rect(wr, Color(0.03, 0.05, 0.09, 0.9))
				draw_line(wr.position + Vector2(0.0, wr.size.y), wr.position + Vector2(wr.size.x, 0.0), Color(1, 1, 1, 0.035), 1.0)


func _draw_tree(w: float, h: float, horizon: float) -> void:
	var bx := w * 0.603
	var by := horizon + h * 0.105
	var fork_y := horizon - h * 0.055
	var dark := Color(0.022, 0.03, 0.05, 0.96)
	draw_line(Vector2(bx, by), Vector2(bx + w * 0.004, fork_y), dark, 6.0)
	draw_line(Vector2(bx, fork_y), Vector2(bx - w * 0.045, fork_y - h * 0.11), dark, 3.5)
	draw_line(Vector2(bx, fork_y), Vector2(bx + w * 0.04, fork_y - h * 0.09), dark, 3.5)
	draw_line(Vector2(bx, fork_y - h * 0.035), Vector2(bx - w * 0.018, fork_y - h * 0.155), dark, 2.6)
	draw_line(Vector2(bx, fork_y - h * 0.025), Vector2(bx + w * 0.024, fork_y - h * 0.165), dark, 2.6)
	draw_line(Vector2(bx, fork_y - h * 0.09), Vector2(bx + w * 0.075, fork_y - h * 0.145), dark, 2.2)
	draw_line(Vector2(bx, fork_y - h * 0.10), Vector2(bx - w * 0.08, fork_y - h * 0.165), dark, 2.2)
	draw_line(Vector2(bx - w * 0.045, fork_y - h * 0.11), Vector2(bx - w * 0.062, fork_y - h * 0.185), dark, 2.0)
	draw_line(Vector2(bx + w * 0.04, fork_y - h * 0.09), Vector2(bx + w * 0.064, fork_y - h * 0.178), dark, 2.0)
	draw_line(Vector2(bx - w * 0.018, fork_y - h * 0.155), Vector2(bx - w * 0.034, fork_y - h * 0.205), dark, 1.6)
	draw_line(Vector2(bx + w * 0.024, fork_y - h * 0.165), Vector2(bx + w * 0.036, fork_y - h * 0.22), dark, 1.6)


func _draw_ground(w: float, h: float, horizon: float) -> void:
	var bands := 24
	var depth := h - horizon
	for i in bands:
		var t := float(i) / float(bands - 1)
		var c := Color(0.035, 0.045, 0.072).lerp(Color(0.012, 0.016, 0.028), t)
		draw_rect(Rect2(0.0, horizon + depth * float(i) / float(bands), w, depth / float(bands) + 2.0), c)
	# тротуар и бордюр
	draw_rect(Rect2(0.0, horizon, w, h * 0.028), Color(0.065, 0.085, 0.125))
	draw_rect(Rect2(0.0, horizon + h * 0.028, w, 2.0), Color(0.8, 0.5, 0.38, 0.22))


func _draw_fence(w: float, h: float, horizon: float) -> void:
	var top_y := horizon + h * 0.043
	var base_y := horizon + h * 0.086
	var col := Color(0.028, 0.038, 0.062, 0.85)
	draw_line(Vector2(0.0, top_y), Vector2(w, top_y), col, 2.0)
	draw_line(Vector2(0.0, base_y), Vector2(w, base_y), col, 2.0)
	var step := w * 0.022
	var x := 0.0
	while x <= w:
		draw_line(Vector2(x, top_y), Vector2(x, base_y + h * 0.014), col, 2.0)
		x += step


func _draw_dust(w: float, h: float) -> void:
	for d in _dust:
		var px: float = fposmod(d["x"] + _t * d["speed"] * 0.35, 1.0) * w
		var py: float = fposmod(d["y"] - _t * d["speed"] * 0.15, 1.0) * h
		var tw: float = 0.4 + 0.6 * sin(_t * 0.8 + d["phase"])
		draw_circle(Vector2(px, py), d["r"], Color(1.0, 0.82, 0.56, 0.08 + 0.10 * maxf(0.0, tw)))


func _draw_left_shade(w: float, h: float) -> void:
	var shade := Color(0.015, 0.022, 0.04)
	draw_rect(Rect2(0.0, 0.0, w * 0.42, h), Color(shade.r, shade.g, shade.b, 0.34))
	var bands := 20
	var start := w * 0.42
	var width := w * 0.19
	for i in bands:
		var t := float(i) / float(bands - 1)
		draw_rect(Rect2(start + width * float(i) / float(bands), 0.0, width / float(bands) + 1.0, h), Color(shade.r, shade.g, shade.b, 0.34 * (1.0 - t)))

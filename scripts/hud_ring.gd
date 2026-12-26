class_name HudRing
extends Control
## Круговой индикатор в стиле Sons of the Forest: тёмный диск, кольцо прогресса,
## иконка по центру и короткая подпись (процент или дебаф) под кольцом.

const FONT: Font = preload("res://assets/ui/fonts/Play-Bold.ttf")

var value := 1.0:
	set(v):
		value = clampf(v, 0.0, 1.0)
		queue_redraw()
var accent := Color(0.5, 0.81, 0.56, 1.0):
	set(v):
		accent = v
		queue_redraw()
var icon_texture: Texture2D:
	set(v):
		icon_texture = v
		queue_redraw()
var caption := "":
	set(v):
		caption = v
		queue_redraw()
var caption_color := Color(0.92, 0.9, 0.86, 1.0):
	set(v):
		caption_color = v
		queue_redraw()
var dimmed := false:
	set(v):
		dimmed = v
		queue_redraw()


func _ready() -> void:
	custom_minimum_size = Vector2(58, 72)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var center := Vector2(size.x * 0.5, 29.0)
	var radius := 22.0
	var ring_width := 4.0
	# тёмный диск с лёгкой обводкой
	draw_circle(center, radius + ring_width + 2.0, Color(0.03, 0.04, 0.06, 0.55))
	draw_circle(center, radius + ring_width, Color(0.047, 0.063, 0.086, 0.88))
	# фоновое кольцо
	draw_arc(center, radius, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.16), ring_width, true)
	# заполнение по часовой стрелке сверху
	if value > 0.002:
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * value, 48, accent, ring_width, true)
	# иконка
	if icon_texture != null:
		var icon_size := 24.0
		var modulate_color := Color(1, 1, 1, 0.45 if dimmed else 0.96)
		draw_texture_rect(icon_texture, Rect2(center - Vector2(icon_size, icon_size) * 0.5, Vector2(icon_size, icon_size)), false, modulate_color)
	# подпись
	if caption != "":
		var font_size := 10
		draw_string(FONT, Vector2(0.0, 68.0), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, caption_color)

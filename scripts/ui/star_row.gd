class_name StarRow
extends Control
## Zero to three drawn stars.

var stars := 0:
	set(value):
		stars = value
		queue_redraw()
var star_size := 13.0
## White stars for use on a red button.
var on_accent := false:
	set(value):
		on_accent = value
		queue_redraw()


func _init(count := 0, radius := 13.0) -> void:
	stars = count
	star_size = radius
	custom_minimum_size = Vector2(radius * 7.2, radius * 2.2)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	for i in 3:
		var center := Vector2(star_size * (1.1 + i * 2.4), size.y * 0.5)
		var points := PackedVector2Array()
		for k in 10:
			points.append(center + Vector2.UP.rotated(TAU * k / 10.0) * star_size * (1.0 if k % 2 == 0 else 0.44))
		draw_colored_polygon(points, (UIStyle.TEXT if on_accent else UIStyle.RED_BRIGHT) if i < stars else Color(0, 0, 0, 0.3) if on_accent else UIStyle.LINE)

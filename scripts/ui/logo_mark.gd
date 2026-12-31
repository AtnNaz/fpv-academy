class_name LogoMark
extends Control
## The logo, drawn from its parts so that the propellers can turn. As a control it shows the
## resting sign in its middle; the opening animation calls paint() itself.
## The geometry is that of tools/logo/make_logo.py, in a box of 1000 units.

const FRAME := preload("res://assets/logo/frame.svg")
const RING := preload("res://assets/logo/ring.svg")
const PROP := preload("res://assets/logo/prop.svg")
const REACH := 245.0
const PART := 380.0              # box of ring.svg and prop.svg
const MOTORS := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
const RESTING := 300.0           # side on the 1080 lines of the loading screen and of splash.png


func _init() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	paint(self, size / 2.0, RESTING)


## turn: how far the propellers have turned (rad); blur 0..1: resting blades to a spinning disc.
static func paint(on: CanvasItem, at: Vector2, side: float, turn := 0.0, blur := 0.0, lean := 0.0, alpha := 1.0) -> void:
	var unit := side / 1000.0
	var part := Rect2(-Vector2.ONE * PART / 2.0, Vector2.ONE * PART)
	for i in 4:
		var place: Vector2 = at + (MOTORS[i] * REACH * unit).rotated(lean)
		on.draw_set_transform(place, lean, Vector2.ONE * unit)
		if blur > 0.0:
			on.draw_circle(Vector2.ZERO, 150.0, Color(UIStyle.TEXT, 0.16 * blur * alpha))
		on.draw_texture_rect(RING, part, false, Color(UIStyle.RED if i < 2 else UIStyle.TEXT, alpha))
	on.draw_set_transform(at, lean, Vector2.ONE * unit)
	on.draw_texture_rect(FRAME, Rect2(-500, -500, 1000, 1000), false, Color(1, 1, 1, alpha))
	for i in 4:
		var place: Vector2 = at + (MOTORS[i] * REACH * unit).rotated(lean)
		# Propellers side by side turn against each other.
		var way := 1.0 if i in [0, 3] else -1.0
		var angle := deg_to_rad(20.0 + 35.0 * i) + turn * way
		for ghost in (6 if blur > 0.02 else 1):
			on.draw_set_transform(place, lean + angle - way * ghost * 0.3 * blur, Vector2.ONE * unit)
			var share := lerpf(1.0, 0.3, blur) if ghost == 0 else 0.26 * blur * (1.0 - ghost / 6.0)
			on.draw_texture_rect(PROP, part, false, Color(UIStyle.TEXT, share * alpha))
	on.draw_set_transform(Vector2.ZERO)

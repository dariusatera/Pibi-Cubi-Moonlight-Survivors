class_name EnemySwarmer
extends EnemyPawn
## EnemySwarmer: kerumunan kecil HP rendah yang mengejar player.
## 1-2 hit Beam (HP 2) — cocok disapu Beam Plasma/AoE.
## Perilaku gerak turunan dari base (chase + slow + knockback).

func setup(_variant: int, pos: Vector2) -> void:
	position = pos
	_kind = "swarmer"
	_hp = 2.0
	_speed = 96.0
	_touch_damage = 5
	_exp_value = 1
	_variant_scale = 0.65
	_body_color = Color(0.95, 0.75, 0.35)
	_dark_color = Color(0.78, 0.55, 0.2)
	_light_color = Color(1.0, 0.88, 0.55)


func _draw() -> void:
	var draw_scale := _draw_scale_value()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)
	var fill := _body_fill_color()
	var cy := -15.0 + _bob_offset

	draw_colored_polygon(_foot_left_points, _dark_color)
	draw_colored_polygon(_foot_right_points, _dark_color)

	# Badan+outline+perut lewat transform offset (identik _offset_points
	# lama, tanpa alokasi array titik per _draw).
	draw_set_transform(Vector2(0, cy) * draw_scale, 0.0, Vector2.ONE * draw_scale)
	draw_colored_polygon(_body_local_points, fill)
	draw_polyline(_body_outline_local, OUTLINE, 2.5)
	draw_colored_polygon(_belly_local_points, Color(1, 1, 1, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)

	# Tunas khas swarmer (kuning terang)
	draw_line(Vector2(0, cy - 12), Vector2(2, cy - 19 + _bob_offset), OUTLINE, 2.0)
	draw_set_transform(Vector2(5, cy - 20 + _bob_offset) * draw_scale,
		0.0, Vector2.ONE * draw_scale)
	draw_colored_polygon(_sprout_local_points, _light_color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)

	var eye_offset := _look_dir * 1.3
	for ex in [-5.5, 5.5]:
		var eye_pos := Vector2(ex, cy - 1) + eye_offset
		draw_circle(eye_pos, 3.4, Color.WHITE)
		draw_circle(eye_pos, 1.8, Color(0.16, 0.1, 0.12))
		draw_circle(eye_pos + Vector2(-0.6, -0.6), 0.7, Color.WHITE)
	draw_arc(Vector2(0, cy + 3), 3.0, 0.15 * PI, 0.85 * PI, 12, OUTLINE, 1.5)

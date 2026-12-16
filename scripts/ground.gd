extends Node2D
## Dekorasi di atas ground tiles asset-map (node GroundTiles di main.tscn,
## grid 9x7 tile 256px): patch terang/gelap, rumbai rumput, bunga
## berkelopak, dan semak digambar di sini di atas tiles. Terrain utamanya
## (rumput/dirt modular) berasal dari asset-map/PNG.
##
## Batas arena harus sama dengan dinding collision di main.tscn:
## Rect2(-1152, -896, 2304, 1792).

const ARENA_RECT := Rect2(-1152, -896, 2304, 1792)
const OUTLINE := Color(0.23, 0.14, 0.09, 0.85)

var _tufts: Array[Vector2] = []
var _flowers: Array[Vector2] = []
var _flower_colors: Array[Color] = []
var _patches: Array[Vector2] = []
var _patch_radii: Array[Vector2] = []
var _patch_light: Array[bool] = []
var _bushes: Array[Vector2] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	for i in 320:
		_tufts.append(Vector2(
			rng.randf_range(ARENA_RECT.position.x + 20.0, ARENA_RECT.end.x - 20.0),
			rng.randf_range(ARENA_RECT.position.y + 20.0, ARENA_RECT.end.y - 20.0)
		))
	# Patch rumput terang/gelap tersebar (elips lembut).
	for i in 80:
		_patches.append(Vector2(
			rng.randf_range(ARENA_RECT.position.x + 40.0, ARENA_RECT.end.x - 40.0),
			rng.randf_range(ARENA_RECT.position.y + 40.0, ARENA_RECT.end.y - 40.0)
		))
		_patch_radii.append(Vector2(
			rng.randf_range(42.0, 110.0), rng.randf_range(18.0, 42.0)
		))
		_patch_light.append(rng.randf() > 0.5)
	# Bunga dengan warna kelopak bergantian.
	var petal_palette: Array[Color] = [
		Color(0.98, 0.72, 0.82),
		Color(1.00, 0.98, 0.92),
		Color(0.80, 0.72, 0.98),
		Color(1.00, 0.92, 0.62),
	]
	for i in 70:
		_flowers.append(Vector2(
			rng.randf_range(ARENA_RECT.position.x + 24.0, ARENA_RECT.end.x - 24.0),
			rng.randf_range(ARENA_RECT.position.y + 24.0, ARENA_RECT.end.y - 24.0)
		))
		_flower_colors.append(petal_palette[i % petal_palette.size()])
	# Semak: hanya di luar area spawn tengah.
	while _bushes.size() < 18:
		var p := Vector2(
			rng.randf_range(ARENA_RECT.position.x + 60.0, ARENA_RECT.end.x - 60.0),
			rng.randf_range(ARENA_RECT.position.y + 60.0, ARENA_RECT.end.y - 60.0)
		)
		if absf(p.x) > 130.0 and absf(p.y) > 130.0:
			_bushes.append(p)


func _draw() -> void:
	# Terrain utama digambar node GroundTiles (asset-map) di bawah node ini;
	# di sini hanya dekorasi di atasnya: patch, rumbai, bunga, semak, border.

	# Patch rumput terang/gelap (elips lembut).
	for i in _patches.size():
		var patch_col := Color(0.22, 0.48, 0.20, 0.12)
		if _patch_light[i]:
			patch_col = Color(1.0, 1.0, 1.0, 0.10)
		draw_colored_polygon(_blob_points(_patches[i], _patch_radii[i], float(i) * 0.7), patch_col)

	# Rumbai rumput: 3 garis kecil dua nada hijau.
	var tuft_col := Color(0.32, 0.56, 0.26)
	var tuft_light := Color(0.62, 0.84, 0.46)
	for p in _tufts:
		draw_line(p + Vector2(-4, 0), p + Vector2(-7, -8), tuft_col, 2.0)
		draw_line(p, p + Vector2(0, -10), tuft_light, 2.0)
		draw_line(p + Vector2(4, 0), p + Vector2(7, -8), tuft_col, 2.0)

	# Bunga berkelopak.
	for i in _flowers.size():
		_draw_flower(_flowers[i], _flower_colors[i])

	# Semak membulat tiga tumpuk + berry kecil.
	for p in _bushes:
		_draw_blob(p, Vector2(30, 20), Color(0.38, 0.62, 0.34), p.x * 0.1)
		_draw_blob(p + Vector2(-17, -7), Vector2(20, 14), Color(0.47, 0.70, 0.40), p.y * 0.1)
		_draw_blob(p + Vector2(15, -11), Vector2(22, 15), Color(0.55, 0.76, 0.46), p.x * 0.2)
		draw_circle(p + Vector2(-10, -13), 3.0, Color(0.98, 0.72, 0.82))
		draw_circle(p + Vector2(7, -19), 3.0, Color(1.00, 0.98, 0.92))
		draw_circle(p + Vector2(19, -5), 3.0, Color(0.98, 0.72, 0.82))

	# Garis tepi arena + tiang sudut kayu.
	draw_rect(ARENA_RECT, Color(0.78, 0.56, 0.36), false, 8.0)
	for corner in [
		ARENA_RECT.position, ARENA_RECT.position + Vector2(ARENA_RECT.size.x, 0),
		ARENA_RECT.position + Vector2(0, ARENA_RECT.size.y), ARENA_RECT.end,
	]:
		draw_circle(corner, 11.0, Color(0.62, 0.42, 0.24))
		draw_arc(corner, 11.0, 0.0, TAU, 24, OUTLINE, 3.0)


## Titik-titik blob (lingkaran bergelombang halus) untuk patch/semak/kerikil.
func _blob_points(center: Vector2, radii: Vector2, phase: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		var wobble := 1.0 + 0.06 * sin(a * 3.0 + phase) + 0.04 * sin(a * 7.0 + phase * 1.7)
		points.append(center + Vector2(cos(a) * radii.x * wobble, sin(a) * radii.y * wobble))
	return points


func _draw_blob(center: Vector2, radii: Vector2, fill: Color, phase: float) -> void:
	var points := _blob_points(center, radii, phase)
	draw_colored_polygon(points, fill)
	var outline_points := points
	outline_points.append(points[0])
	draw_polyline(outline_points, OUTLINE, 3.0)


func _draw_flower(p: Vector2, petal_color: Color) -> void:
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.4
		draw_circle(p + Vector2(cos(a), sin(a)) * 4.2, 3.4, petal_color)
	draw_circle(p, 2.3, Color(1.00, 0.82, 0.35))

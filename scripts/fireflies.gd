extends CPUParticles2D
## Kunang-kunang ambient Fase 2: partikel titik kecil aditif yang beterbangan
## di sekitar player (referensi Emissive Bloom / Bioluminescent Glow).
## Emitter mengikuti player lewat group "player" tiap _process;
## local_coords=false supaya kunang yang sudah spawn tertinggal di dunia
## dan memudar oleh umurnya sendiri, bukan ikut terbawa kamera.
## Semua konfigurasi di kode agar node di scene cukup kosong.


func _ready() -> void:
	amount = 36
	lifetime = 7.0
	lifetime_randomness = 0.5
	local_coords = false
	emission_shape = EMISSION_SHAPE_RECTANGLE
	emission_rect_extents = Vector2(700.0, 400.0)
	direction = Vector2(0.0, -1.0)
	spread = 180.0
	gravity = Vector2.ZERO
	initial_velocity_min = 4.0
	initial_velocity_max = 14.0
	angular_velocity_min = -30.0
	angular_velocity_max = 30.0
	scale_amount_min = 0.018
	scale_amount_max = 0.040
	color = Color(0.75, 1.25, 0.50, 0.85) # kuning-hijau terang (sedikit HDR)
	# Ramp alpha: muncul lembut, menyala stabil, memudar di akhir umur.
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	ramp.colors = PackedColorArray([
		Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 0.85),
		Color(1, 1, 1, 0.85),
		Color(1, 1, 1, 0.0),
	])
	color_ramp = ramp
	texture = UiStyle.make_radial_glow_texture()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	# Turbulensi ringan + prewarm: properti ini ada di 4.x, di-set lewat
	# set() supaya bila build berbeda tetap aman (tidak error parse).
	set("turbulence_enabled", true)
	set("turbulence_noise_strength", 6.0)
	set("preprocess", 6.0)
	emitting = true


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null:
		global_position = player.global_position

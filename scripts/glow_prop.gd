class_name GlowProp
extends Node2D
## Props dekoratif menyala prosedural (Fase 2 bioluminescent): jamur,
## kristal, bunga, api unggun. Visualnya shader glow_prop pada
## MeshInstance2D anak (nilai HDR memicu glow Environment); cahaya
## post-grade di layar dibaca player.gd dari registry statis di bawah
## (maks 6 sumber -> uniform prop_light_* di
## screen_lighting.gdshader), pola yang sama dengan ExpGem Fase 1.

const PROP_SHADER: Shader = preload("res://shaders/glow_prop.gdshader")

enum Kind { MUSHROOM, CRYSTAL, FLOWER, CAMPFIRE }

const QUAD_SIZES := {
	Kind.MUSHROOM: Vector2(40.0, 40.0),
	Kind.CRYSTAL: Vector2(44.0, 44.0),
	Kind.FLOWER: Vector2(28.0, 28.0),
	Kind.CAMPFIRE: Vector2(104.0, 104.0),
}

@export var kind: Kind = Kind.MUSHROOM
## Warna pendaran HDR (RGB dipakai shader + tint post-grade di layar).
@export var glow_color: Color = Color(0.35, 1.50, 1.90)
## Radius halo post-grade dalam satuan tinggi layar.
@export var light_radius: float = 0.035
## Kekuatan dasar cahaya layar sebelum denyut/flicker.
@export var base_amount: float = 0.9
## Offset visual quad terhadap origin node (mis. api unggun di atas
## sprite batunya, jamur di posisi tudungnya). Sekaligus jangkar cahaya.
@export var visual_offset: Vector2 = Vector2.ZERO
## Geser posisi lidah api dalam piksel dunia (khusus kind CAMPFIRE):
## +x ke kanan, +y ke bawah di layar. Atur dari Inspector node api
## unggunnya sampai lidah api duduk di tengah kayu bakar sprite di
## bawahnya; setter langsung menerapkan ke shader sehingga bisa
## disetel hidup-hidup saat game berjalan dari editor. Jangkar cahaya
## post-grade ikut bergeser bersamanya.
@export var flame_offset: Vector2 = Vector2.ZERO:
	set(value):
		flame_offset = value
		if _material != null:
			_material.set_shader_parameter("flame_offset", value)

var _time := 0.0
var _pulse_phase := 0.0
var _material: ShaderMaterial

## Registry semua prop hidup untuk sumber cahaya layar post-grade.
## Register di _ready, cabut di _exit_tree; query nearest_sources tetap
## menyaring instance tidak valid demi aman saat ganti scene.
static var _live_props: Array[GlowProp] = []


## Maksimum prop terdekat dari origin (untuk uniform cahaya layar;
## jumlah lajur prop di screen_lighting memang 6).
static func nearest_sources(origin: Vector2, max_count: int) -> Array[GlowProp]:
	var result: Array[GlowProp] = []
	var dists: Array[float] = []
	for i in range(_live_props.size() - 1, -1, -1):
		if not is_instance_valid(_live_props[i]):
			_live_props.remove_at(i)
	for prop in _live_props:
		var d := prop.global_position.distance_squared_to(origin)
		# Sisipkan sebagai kandidat terurut naik; buang yang terjauh > maks.
		var slot := result.size()
		while slot > 0 and dists[slot - 1] > d:
			slot -= 1
		if slot >= max_count:
			continue
		result.insert(slot, prop)
		dists.insert(slot, d)
		if result.size() > max_count:
			result.resize(max_count)
			dists.resize(max_count)
	return result


## Titik pusat cahaya layar prop ini (visual_offset diterapkan, mis.
## lidah api unggun di atas origin node-nya).
func light_global_position() -> Vector2:
	var anchor := global_position + visual_offset
	if kind == Kind.CAMPFIRE:
		anchor += flame_offset
	return anchor


## Kekuatan cahaya layar: denyut lambat mengikuti shader; api unggun
## ditambah flicker sinus gabungan supaya kolam cahayanya bergetar.
func get_light_amount() -> float:
	var pulse := 0.88 + 0.12 * sin(_time * 1.6 + _pulse_phase)
	if kind == Kind.CAMPFIRE:
		var flicker := 0.84 + 0.16 * sin(_time * 11.0 + _pulse_phase) \
			+ 0.08 * sin(_time * 23.0 + _pulse_phase * 2.0)
		return clampf(base_amount * (0.5 * pulse + 0.5 * flicker), 0.0, 1.2)
	return clampf(base_amount * pulse, 0.0, 1.2)


func _process(delta: float) -> void:
	_time += delta


func _exit_tree() -> void:
	_live_props.erase(self)


func _ready() -> void:
	_pulse_phase = randf() * TAU
	if not _live_props.has(self):
		_live_props.append(self)
	var quad_size: Vector2 = QUAD_SIZES[kind]
	_material = ShaderMaterial.new()
	_material.shader = PROP_SHADER
	_material.set_shader_parameter("kind", int(kind))
	_material.set_shader_parameter(
		"glow_color", Vector3(glow_color.r, glow_color.g, glow_color.b))
	_material.set_shader_parameter("quad_size_px", quad_size)
	_material.set_shader_parameter("pulse_phase", _pulse_phase)
	_material.set_shader_parameter("flame_offset", flame_offset)
	var visual := MeshInstance2D.new()
	var quad := QuadMesh.new()
	quad.size = quad_size
	visual.mesh = quad
	visual.material = _material
	visual.position = visual_offset
	add_child(visual)

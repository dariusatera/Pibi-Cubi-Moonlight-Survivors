class_name BeamPlasmaSkill
extends BaseSkill
## Beam plasma kuning ala anime dengan animasi charge (skill "beam_plasma").
## Logika ini sebelumnya adalah scripts/beam.gd (class PlasmaBeam), dipindah
## apa adanya ke sistem SkillManager/BaseSkill tanpa mengubah mekanik/feel:
## angka charge, durasi, panjang, dan damage per detik tetap sama.
##
## Cara pakai: instance-kan scenes/beam.tscn di bawah Player/SkillManager,
## arahkan node ke target (rotation), lalu panggil set_input_held(true)
## saat tombol ditahan.
##   - Ditahan  : CHARGING - orb energi dikelilingi cincin energi
##                berputar di sumber (tanpa precursor beam panjang),
##                percikan beterbangan, dan map digelapkan bertahap
##                (jumlahnya dibaca SkillManager.darkness_amount()).
##   - Dilepas : FIRING - beam utama menyala penuh sesuai charge
##                (lepas cepat = beam kecil pendek, charge penuh =
##                beam besar panjang 900px yang menyala lebih lama),
##                map tetap gelap supaya beam kontras, lalu cahaya
##                kembali normal setelahnya.
## Beam dipotong otomatis oleh raycast saat mengenai dinding/objek,
## dengan percikan impact di titik kena.

const MAX_LENGTH := 900.0
const BASE_HALF := 450.0 # MAX_LENGTH / 2, posisi tengah quad
const CHARGE_TIME := 0.9 # detik tahan sampai charge penuh
const MIN_FIRE_CHARGE := 0.18 # charge minimum walau lepas cepat
const FALLBACK_BASE_DAMAGE := 55.0 # DPS charge penuh bila SkillData belum terpasang
const BEAM_SCENE: PackedScene = preload("res://scenes/beam.tscn") # untuk spawn echo paralel

## Visual FIRING kini dari maneki-vfx (vfx/beam_plasma_s*.vfx.json), dipilih
## per tier kekuatan dari _fire_charge: makin penuh charge, makin putih
## terang beam-nya (s1 kuning hangat -> s4 putih-panas). Charge tetap
## orb+ring shader lama. Set false untuk kembali ke quad+splat lama.
const Vfx := preload("res://addons/maneki_vfx/maneki_vfx.gd")
const USE_MANEKI_BEAM := true
const TIER_SPECS: Array[String] = [
	"res://vfx/beam_plasma_s1.vfx.json",
	"res://vfx/beam_plasma_s2.vfx.json",
	"res://vfx/beam_plasma_s3.vfx.json",
	"res://vfx/beam_plasma_s4.vfx.json",
]
## Warna kartu beam (resources/upgrades/beam_color_*.tres) -> house-style
## maneki yang palettenya menggantikan warna spec per tier.
const TINT_STYLES := {
	Color(0.25, 0.95, 1.0, 1.0): "res://vfx/styles/beam_cyan.json",
	Color(1.0, 0.3, 0.85, 1.0): "res://vfx/styles/beam_magenta.json",
	Color(0.65, 0.4, 1.0, 1.0): "res://vfx/styles/beam_ungu.json",
	Color(0.4, 1.0, 0.55, 1.0): "res://vfx/styles/beam_hijau.json",
}
## Jangkauan kunci auto-aim kartu beam_auto_aim (px dari sumber beam).
const AUTO_AIM_RANGE := 1000.0
## Tint gain default spill layar bila belum ada kartu warna (hangat, sama
## seperti default uniform di main.tscn). Bila kartu warna terpasang,
## tint spill mengikuti warna kartu itu (lihat get_light_beam_tint).
const LIGHT_BEAM_TINT_DEFAULT := Vector3(1.75, 1.50, 1.05)
const LIGHT_CHARGE_TINT_DEFAULT := Vector3(1.45, 1.20, 0.82)
const LIGHT_BEAM_TINT_LUM := 1.5207 # luminans LIGHT_BEAM_TINT_DEFAULT (0.2126/0.7152/0.0722); tint warna apa pun dinormalisasi ke luminans ini
const LIGHT_CHARGE_TINT_RATIO := Vector3(0.83, 0.80, 0.78) # charge default / beam default per channel

enum State { IDLE, CHARGING, FIRING }

@export var debug_fire_on_ready := false # mode preview: beam penuh menyala terus
## Damage tiap echo relatif ke beam utama (kartu Beam Paralel).
@export var echo_damage_multiplier: float = 0.6
## Jarak antar-beam paralel (px), simetris dari garis bidikan utama.
@export var echo_spacing: float = 28.0

@onready var _mesh: MeshInstance2D = $Mesh
@onready var _sparks: CPUParticles2D = $Sparks
@onready var _orb: MeshInstance2D = $ChargeOrb
@onready var _charge_sparks: CPUParticles2D = $ChargeSparks
@onready var _splat: MeshInstance2D = $ImpactSplat
@onready var _charge_sfx: AudioStreamPlayer = $ChargeSfx
@onready var _blast_sfx: AudioStreamPlayer = $BeamBlastSfx
@onready var _hum_sfx: AudioStreamPlayer = $BeamHumSfx
@onready var _impact_sfx: AudioStreamPlayer = $ImpactSfx
@onready var _ring: MeshInstance2D = $ChargeRing
@onready var _voice_charge: AudioStreamPlayer = $VoiceCharge
@onready var _voice_fire: AudioStreamPlayer = $VoiceFire

var _material: ShaderMaterial
var _orb_material: ShaderMaterial
var _splat_material: ShaderMaterial
var _ring_material: ShaderMaterial
var _state: State = State.IDLE
var _input_held := false
var _intensity := 0.0
var _impact := 0.0 # 0..1 halus untuk flare ujung (hanya saat menabrak)
var _hit_wall := false
var _was_hitting := false
var _was_charging := false
var _was_firing := false
var _len_factor := 1.0
var _exclude_rid: RID
var _time := 0.0
var _is_echo := false # instance echo paralel: audio dimute, damage x echo_damage_multiplier
var _echoes: Array[BeamPlasmaSkill] = []
var _beam_color := Color(0.0, 0.0, 0.0, 0.0) # alpha 0 = belum diwarnai kartu (shader default)
var _fx = null # player maneki-vfx beam_plasma_s* saat FIRING (untyped: API-nya dinamis)
var _fx_age := 0.0 # umur fx ini (watchdog: cegah effect yatim menggantung)
var _fx_spawned := false # sudah spawn untuk cast ini (jaga jangan respawn tiap frame)
var _fx_released := false # release() maneki sudah dipanggil untuk cast ini
var _light_release_amount := 0.0 # beam amount saat release(); patokan fade outro cahaya (0 = belum release)
var _ranked_targets: Array[Node2D] = [] # musuh terurut jarak dari beam utama (auto-aim per lapis)
var _echo_index := 0 # slot echo ini: 0 = echo pertama (kiri), 1 = echo kedua (kanan)
var _tint_style := "" # house-style tint kartu aktif, "" = warna spec apa adanya
var _hit_pos := Vector2.ZERO # titik kena raycast terakhir (ujung beam maneki)

## Nilai charge saat ini 0..1 (dipakai player.gd untuk kegelapan map).
var charge := 0.0
var _fire_charge := 0.0
var _fire_time_left := 0.0


func _ready() -> void:
	_duplicate_materials()
	_set_loop(_charge_sfx)
	_set_loop(_hum_sfx)
	# Tempo dulu: parent langsung adalah player (CollisionObject2D).
	# Kini beam duduk di Player/SkillManager/BeamPlasma, jadi telusuri
	# ancestor sampai CollisionObject2D untuk exclude raycast dari badan player.
	var ancestor: Node = get_parent()
	while ancestor != null and not ancestor is CollisionObject2D:
		ancestor = ancestor.get_parent()
	if ancestor is CollisionObject2D:
		_exclude_rid = (ancestor as CollisionObject2D).get_rid()
	# Voice charge dibuat loop menyambung ("cuuuu" berkelanjutan), dari player.gd lama.
	var charge_voice_stream := _voice_charge.stream as AudioStreamWAV
	if charge_voice_stream != null:
		charge_voice_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		charge_voice_stream.loop_begin = 0
		charge_voice_stream.loop_end = charge_voice_stream.data.size() / 2
	var fire_voice_stream := _voice_fire.stream as AudioStreamWAV
	if fire_voice_stream != null:
		fire_voice_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		fire_voice_stream.loop_begin = 0
		fire_voice_stream.loop_end = fire_voice_stream.data.size() / 2
	# Bayar biaya compile shader keempat tier di loading, bukan hitch saat
	# tembakan pertama (echo tidak ikut: shader-nya cache yang sama).
	# Deferred: warm_up menempelkan node ke current_scene, dan current_scene
	# masih sibuk memasang anak-anaknya saat _ready ini jalan bila scene
	# dibuka lewat change_scene (alur Mulai dari menu) — langsung di sini
	# memicu "Parent node is busy setting up children".
	if USE_MANEKI_BEAM and not _is_echo:
		call_deferred("_warm_up_beam_tiers")
	if debug_fire_on_ready:
		_state = State.FIRING
		_fire_charge = 1.0
		charge = 1.0


## Warm-up shader keempat tier di current_scene, ditunda sampai scene
## selesai dipasang (lihat _ready).
func _warm_up_beam_tiers() -> void:
	if _is_echo or not is_inside_tree() or get_tree().current_scene == null:
		return
	for spec_path in TIER_SPECS:
		Vfx.warm_up(spec_path, get_tree().current_scene)


## Fx maneki tinggal di current_scene (bukan anak node ini): bila instance
## beam mati di tengah cast, fx-nya ikut dibebaskan supaya tidak yatim.
func _exit_tree() -> void:
	if is_instance_valid(_fx):
		_fx.queue_free()
	_fx = null


func set_input_held(held: bool) -> void:
	_input_held = held
	for echo in _echoes:
		echo.set_input_held(held)


## Skill continuous: context boleh membawa "input_held" (bool) dan
## "aim_angle" (float, radian). Beam tidak punya cooldown antar-cast.
func activate(context: Dictionary = {}) -> bool:
	if context.has("input_held"):
		set_input_held(bool(context["input_held"]))
	if context.has("aim_angle"):
		rotation = float(context["aim_angle"])
	return true


func is_active() -> bool:
	return is_charging() or is_firing()


## Dipanggil player (lewat SkillManager) saat respawn.
func stop_voices() -> void:
	_voice_charge.stop()
	_voice_fire.stop()
	if is_instance_valid(_fx):
		_fx.queue_free()
	_fx = null
	_fx_spawned = false


## Duplicate semua ShaderMaterial scene per instance, supaya pewarnaan
## kartu warna di satu beam tidak menular ke instance lain (echo).
func _duplicate_materials() -> void:
	if _mesh.material is ShaderMaterial:
		_mesh.material = (_mesh.material as ShaderMaterial).duplicate()
		_material = _mesh.material as ShaderMaterial
	if _orb.material is ShaderMaterial:
		_orb.material = (_orb.material as ShaderMaterial).duplicate()
		_orb_material = _orb.material as ShaderMaterial
	if _ring.material is ShaderMaterial:
		_ring.material = (_ring.material as ShaderMaterial).duplicate()
		_ring_material = _ring.material as ShaderMaterial
	if _splat.material is ShaderMaterial:
		_splat.material = (_splat.material as ShaderMaterial).duplicate()
		_splat_material = _splat.material as ShaderMaterial


## Terapkan warna kartu beam ke semua lapisan (shader + partikel + echo).
func set_beam_color(color: Color) -> void:
	_beam_color = color
	_tint_style = _match_tint_style(color)
	_apply_beam_color(color)
	for echo in _echoes:
		echo.set_beam_color(color)


func _apply_beam_color(color: Color) -> void:
	if _material != null:
		_material.set_shader_parameter("beam_tint", color)
	if _splat_material != null:
		_splat_material.set_shader_parameter("beam_tint", color)
	if _ring_material != null:
		_ring_material.set_shader_parameter("beam_tint", color)
	if _orb_material != null:
		_orb_material.set_shader_parameter("glow_color", color)
	_sparks.color = color
	_charge_sparks.color = color


## Echo paralel yang sedang hidup (salinan array; urutan = urutan lajur:
## 0 = echo pertama/kiri, 1 = echo kedua/kanan). Dipakai SkillManager
## untuk menyuplai segmen cahaya layar per lajur.
func get_echoes() -> Array[BeamPlasmaSkill]:
	return _echoes.duplicate()


## Jaga jumlah echo sesuai kartu Beam Paralel (stat parallel_beams, 0..2).
## Echo yang baru muncul langsung menyalin state & modifier beam utama.
func _sync_echoes() -> void:
	if _is_echo:
		return
	var desired := clampi(int(get_final_stat(&"parallel_beams")), 0, 2)
	while _echoes.size() < desired:
		_spawn_echo()
	while _echoes.size() > desired:
		var extra: BeamPlasmaSkill = _echoes.pop_back()
		if is_instance_valid(extra):
			extra.queue_free()
	# Echo BERBAGI dictionary stat dengan beam utama (bukan salinan): kartu
	# yang diambil setelah echo lahir (auto_aim, damage, dst) langsung
	# berlaku di echo juga. Tanpa ini auto_aim di echo selamanya 0.
	for echo in _echoes:
		if is_instance_valid(echo):
			echo._stat_additions = _stat_additions
			echo._stat_multipliers = _stat_multipliers


func _spawn_echo() -> void:
	var echo := BEAM_SCENE.instantiate() as BeamPlasmaSkill
	if echo == null:
		return
	var index := _echoes.size()
	echo._is_echo = true
	echo._echo_index = index
	echo.echo_damage_multiplier = echo_damage_multiplier
	echo.echo_spacing = echo_spacing
	echo.data = data
	echo.level = level
	echo._stat_multipliers = _stat_multipliers.duplicate()
	echo._stat_additions = _stat_additions.duplicate()
	# Simetris: echo pertama kiri (-spacing), kedua kanan (+spacing);
	# beam utama tetap di garis bidikan (offset 0). Total 3 beam:
	# -28, 0, +28 -> DPS maks vs satu target = 1.0 + 0.6 + 0.6 = 2.2x.
	echo.position = Vector2(0.0, -echo_spacing if index == 0 else echo_spacing)
	add_child(echo)
	# Sinkronkan state saat ini (mid-cast): charge penuh & waktu tembak ikut.
	echo._state = _state
	echo.charge = charge
	echo._fire_charge = _fire_charge
	echo._fire_time_left = _fire_time_left
	echo._intensity = _intensity
	echo._len_factor = _len_factor
	if _beam_color.a > 0.0:
		echo.set_beam_color(_beam_color)
	_echoes.append(echo)


func _fallback_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"base_damage", &"damage":
			return FALLBACK_BASE_DAMAGE
		&"charge_speed": # pengali kecepatan charge; dasar 1.0 (x1)
			return 1.0
		&"parallel_beams": # jumlah echo paralel dari kartu Beam Paralel
			return 0.0
		&"fire_duration": # pengali durasi tembak (kartu warna Hijau)
			return 1.0
		&"echo_damage_multiplier": # damage echo relatif beam utama (kartu warna Ungu)
			return echo_damage_multiplier
		_:
			return 0.0


## Tingkat penggelapan map yang diminta beam ini (0..1). Dibaca player.gd
## tiap frame dan ditulis ke uniform charge_darkness di shader layar.
## Makin kuat beam makin gelap: saat charging mengikuti charge, saat
## firing mengikuti _fire_charge (tap nyaris terang, full charge malam
## pekat) ditambah bonus kecil per tier kekuatan.
func darkness_amount() -> float:
	match _state:
		State.CHARGING:
			return charge * 0.85
		State.FIRING:
			return minf(0.55 + pow(_fire_charge, 1.5) * 0.4 + 0.08 * float(_tier_index()), 0.95)
	return 0.0


func is_charging() -> bool:
	return _state == State.CHARGING


func is_firing() -> bool:
	return _state == State.FIRING


## --- API cahaya layar (screen-space fake GI / light spill) ----------------
## Publik untuk SkillManager -> player.gd -> shader layar. player.gd tidak
## boleh membaca _orb/_fx/_intensity/_impact/_beam_end_global langsung.
## Ini bukan GI sejati: segmen bebas menembus objek, spill hanya berbasis
## posisi layar, tanpa oklusi fisik.

## Posisi orb (sumber cahaya charge/muzzle) dalam koordinat global.
func get_light_orb_global() -> Vector2:
	if is_instance_valid(_orb):
		return _orb.global_position
	return global_position


## Segmen beam [orb, ujung beam] dalam koordinat global. Tersedia selama
## FIRING dan selama FX maneki masih hidup pada outro setelah state berubah
## IDLE, supaya cahaya tidak mati mendadak sebelum visual beam selesai
## fade. Kosong bila tak ada beam yang layak diterangi (charging/idle mati).
func get_light_beam_segment_global() -> PackedVector2Array:
	if not is_instance_valid(_orb):
		return PackedVector2Array()
	if _state != State.FIRING and not is_instance_valid(_fx):
		return PackedVector2Array()
	return PackedVector2Array([get_light_orb_global(), _beam_end_global()])


## Kekuatan cahaya orb 0..1. Charging: orb_intensity sekarang
## (0.25 + 0.55*charge, maks 0.80) dinormalisasi. Firing: sisa muzzle kecil
## dari orb firing (_intensity*0.35 dinormalisasi, lalu dikecilkan x0.35).
## Idle: 0.
func get_light_charge_amount() -> float:
	match _state:
		State.CHARGING:
			return clampf((0.25 + 0.55 * charge) / 0.80, 0.0, 1.0)
		State.FIRING:
			return clampf((_intensity * 0.35) / 0.80, 0.0, 1.0) * 0.35
	return 0.0


## Energy spill segmen beam 0..1 dari _intensity yang sudah dihaluskan
## (target firing maks 0.75 + 0.55*1.0 = 1.30). Charging selalu 0 (belum
## ada beam, precursor adalah orb).
##
## Sinkronisasi outro: begitu release() Maneki dipanggil, _intensity tidak
## dipakai lagi — energy = nilai saat release dikali faktor outro visual
## fx (_light_fx_outro_factor). Tanpa ini cahaya tetap penuh selama visual
## beam sudah mulai fade di outro, lalu mati mendadak saat IDLE sementara
## ekor beam masih terlihat. Dengan ini cahaya hilang bersama beam.
func get_light_beam_amount() -> float:
	if _state == State.CHARGING:
		return 0.0
	if is_instance_valid(_fx) and _light_release_amount > 0.0:
		return _light_release_amount * _light_fx_outro_factor()
	var amount := clampf(_intensity / 1.30, 0.0, 1.0)
	if is_instance_valid(_fx):
		amount *= _light_fx_outro_factor()
	return amount


## Faktor envelope outro visual beam Maneki: 1.0 = sustain penuh,
## 0.0 = outro selesai. Outro fx mulai di outro_at = enter + passes*pass
## (sustain_plan core fx) dan berakhir di effect_end; posisi timeline
## diambil dari fx.time() yang sudah termasuk percepatan speed 2x.
## Sebelum release() dipanggil (passes masih held) faktor selalu 1.
## Fallback bila field core tak terbaca: sisa durasi fx setelah release.
func _light_fx_outro_factor() -> float:
	if not is_instance_valid(_fx):
		return 0.0
	var fx_time: float = float(_fx.time()) if _fx.has_method("time") else _fx_age
	var core = _fx.get("core")
	if core != null:
		var plan: Dictionary = core.get("sustain_plan")
		var passes: int = int(core.get("passes"))
		if passes > 0 and not plan.is_empty() \
				and plan.has("enter") and plan.has("pass") \
				and plan.has("end") and plan.has("effect_end"):
			var outro_at: float = float(plan["enter"]) + float(passes) * float(plan["pass"])
			var outro_end: float = outro_at + float(plan["effect_end"]) - float(plan["end"])
			if fx_time < outro_at:
				return 1.0
			var span := maxf(outro_end - outro_at, 0.001)
			return clampf(1.0 - (fx_time - outro_at) / span, 0.0, 1.0)
	# _fx_released direset di IDLE, jadi penanda release di sini adalah
	# _light_release_amount yang tertangkap saat release() dipanggil.
	if not _fx_released and _light_release_amount <= 0.0:
		return 1.0
	var total: float = float(_fx.duration()) if _fx.has_method("duration") else 0.0
	if total > 0.001 and is_finite(total):
		return clampf((total - fx_time) / 0.4, 0.0, 1.0)
	return clampf(_intensity / 1.30, 0.0, 1.0)


## Cahaya titik impact 0..1 dari _impact (yang hanya naik saat FIRING
## menabrak dinding/objek lewat _hit_wall) dikali skala _fire_charge.
## Beam bebas/off-screen tidak menaikkan _impact, jadi tidak ada glow
## endpoint yatim. Ikut difade faktor outro fx supaya glow impact hilang
## bersama flare visualnya, bukan mendadak di IDLE.
func get_light_impact_amount() -> float:
	var amount := clampf(
		_impact * lerpf(0.35, 1.0, clampf(_fire_charge, 0.0, 1.0)), 0.0, 1.0)
	if is_instance_valid(_fx):
		amount *= _light_fx_outro_factor()
	return amount


## Setengah ketebalan core visual beam dalam satuan tinggi layar, untuk
## masking spill di shader (core yang sudah putih tidak makin clip).
func get_light_beam_core_halfwidth() -> float:
	return lerpf(0.018, 0.040, clampf(_fire_charge, 0.0, 1.0))


## Tint gain spill segmen beam di shader layar, mengikuti warna kartu beam
## yang sedang terpasang (_beam_color dari set_beam_color): spill berubah
## warna bersama beam-nya. Tanpa kartu (alpha 0) tetap hangat default.
##
## Mapping: tint = 1 + warna × k, dengan k dipilih supaya luminans tint
## selalu sama dengan tint default hangat (LIGHT_BEAM_TINT_LUM). Mapping
## lama (warna × 1.75 langsung) membuat magenta/ungu jauh lebih redup:
## channel hijaunya (bobot luminans 0.72) tertekan di bawah 1. Dengan
## offset +1 tidak ada channel yang diredupkan, hue tetap terbaca dari
## rasio antar-channel, dan kilau semua warna setara beam normal.
func get_light_beam_tint() -> Vector3:
	if _beam_color.a <= 0.0:
		return LIGHT_BEAM_TINT_DEFAULT
	var color := Vector3(_beam_color.r, _beam_color.g, _beam_color.b)
	var lum := color.dot(Vector3(0.2126, 0.7152, 0.0722))
	var k := (LIGHT_BEAM_TINT_LUM - 1.0) / maxf(lum, 0.001)
	return Vector3.ONE + color * k


## Tint gain halo orb charge, mengikuti warna kartu yang sama dengan
## rasio charge/beam default per channel.
func get_light_charge_tint() -> Vector3:
	if _beam_color.a <= 0.0:
		return LIGHT_CHARGE_TINT_DEFAULT
	return get_light_beam_tint() * LIGHT_CHARGE_TINT_RATIO


func _process(delta: float) -> void:
	_tick_cooldown(delta)
	_sync_echoes()
	_time += delta
	if debug_fire_on_ready:
		_state = State.FIRING
		_fire_charge = 1.0
		charge = 1.0
		_fire_time_left = 1.0
	elif _input_held:
		if _state == State.IDLE:
			_state = State.CHARGING
			charge = 0.0
		elif _state == State.CHARGING:
			charge = minf(charge + delta / CHARGE_TIME * get_final_stat(&"charge_speed"), 1.0)
	else:
		if _state == State.CHARGING:
			_begin_fire()

	if _state == State.FIRING:
		_fire_time_left -= delta
		if _fire_time_left <= 0.0 and not debug_fire_on_ready:
			_state = State.IDLE
			charge = 0.0

	# Spawn beam maneki sekali per cast (juga untuk echo yang state-nya
	# disalin di tengah cast dan tidak lewat _begin_fire).
	if USE_MANEKI_BEAM and _state == State.FIRING and _fire_time_left > 0.0 and not _fx_spawned:
		_spawn_maneki_beam()
	elif _state != State.FIRING:
		_fx_spawned = false
		_fx_released = false

	# Ujung beam mengikuti bidikan sampai effect-nya benar-benar selesai,
	# termasuk outro setelah burn berakhir (di physics update ini berhenti).
	# Saat sisa burn tinggal 0.25s, release + percepat 2x supaya ekor
	# sustain/outro tidak menggantung setelah tembakan selesai.
	if USE_MANEKI_BEAM and is_instance_valid(_fx):
		_fx_age += delta
		_fx.set_point("to", _beam_end_global())
		if _state == State.FIRING and _fire_time_left <= 0.25 and not _fx_released:
			_fx_released = true
			# Patokan fade cahaya: dari sini energy spill mengikuti envelope
			# outro visual fx (lihat _light_fx_outro_factor), bukan _intensity
			# yang tetap penuh sampai burn habis lalu anjlok di IDLE.
			_light_release_amount = clampf(_intensity / 1.30, 0.0, 1.0)
			_fx.release()
			_fx.speed = 2.0
		elif _state == State.IDLE and _fx_age > 1.5:
			# Pengaman terakhir: outro normal selesai < ~0.7s setelah burn;
			# fx yang masih hidup jauh setelah IDLE berarti yatim — bebasin.
			_fx.queue_free()
			_fx = null
			_fx_spawned = false
			_fx_released = false
			_fx_age = 0.0

	# Intensitas: precursor charge redup->terang, beam utama terang penuh.
	var target_intensity := 0.0
	if _state == State.CHARGING:
		target_intensity = 0.25 + 0.45 * charge
		if _material != null:
			_material.set_shader_parameter("core_width", lerpf(0.036, 0.072, charge))
	elif _state == State.FIRING:
		target_intensity = 0.75 + 0.55 * _fire_charge
	var rate := 8.0 if _state != State.IDLE else 10.0
	_intensity = move_toward(_intensity, target_intensity, rate * delta)
	if _material != null:
		_material.set_shader_parameter("intensity", _intensity)
		var impact_target := 1.0 if (_state == State.FIRING and _hit_wall) else 0.0
		_impact = move_toward(_impact, impact_target, delta * 10.0)
		_material.set_shader_parameter("impact", _impact)

	# Splat impact di titik tabrak: blob cahaya menyembur saat menabrak.
	# (Dimatikan saat maneki menggambar beam — impact flare spec-nya pengganti.)
	_splat.visible = _impact > 0.02 and not USE_MANEKI_BEAM
	var splat_scale := (0.50 + 0.35 * _impact) * (0.75 + 0.25 * _fire_charge)
	splat_scale *= 1.0 + 0.08 * sin(_time * 31.0)
	_splat.scale = Vector2.ONE * splat_scale
	if _splat_material != null:
		_splat_material.set_shader_parameter(
			"intensity", _impact * (0.60 + 0.40 * _fire_charge))

	# Cincin energi berputar mengelilingi orb selama charging.
	var ring_intensity := 0.0
	var ring_scale := 0.0
	if _state == State.CHARGING:
		ring_intensity = 0.25 + 0.75 * charge
		ring_scale = (0.45 + 0.50 * charge) * (1.0 + 0.04 * sin(_time * 13.0))
	_ring.visible = ring_intensity > 0.02
	_ring.scale = Vector2.ONE * maxf(ring_scale, 0.001)
	if _ring_material != null:
		_ring_material.set_shader_parameter("intensity", ring_intensity)

	# Orb energi di sumber: membesar & berdenyut saat charging.
	var orb_intensity := 0.0
	var orb_scale := 0.0
	if _state == State.CHARGING:
		orb_intensity = 0.25 + 0.55 * charge
		orb_scale = 0.22 + 0.55 * charge + sin(_time * 18.0) * 0.04 * charge
	elif _state == State.FIRING:
		orb_intensity = _intensity * 0.35
		orb_scale = 0.55 + 0.08 * sin(_time * 25.0)
	_orb.visible = orb_intensity > 0.02
	_orb.scale = Vector2.ONE * maxf(orb_scale, 0.001)
	if _orb_material != null:
		_orb_material.set_shader_parameter("intensity", orb_intensity)
	_charge_sparks.emitting = _state == State.CHARGING

	# Voice Pibi: clip charge-beam berputar selama charging (pitch naik),
	# lalu digantikan clip saat-lepas-charge yang juga berputar selama
	# beam menyala ("cuuuu" tidak putus), berhenti saat beam selesai.
	# Dipindah apa adanya dari player.gd lama. Echo: semua audio dimute.
	if not _is_echo:
		if is_charging() and not _was_charging:
			_voice_charge.pitch_scale = 0.85
			_play_voice(_voice_charge)
		_was_charging = is_charging()
		if is_firing() and not _was_firing:
			_voice_charge.stop()
			_voice_fire.pitch_scale = 1.05
			_voice_fire.volume_db = -3.0
			_play_voice(_voice_fire)
		_was_firing = is_firing()
		if is_charging():
			_voice_charge.pitch_scale = lerpf(0.85, 1.18, charge)
			_voice_charge.volume_db = lerpf(-9.0, -3.0, charge)
		elif is_firing():
			if not _voice_fire.playing:
				_voice_fire.play()
		elif _voice_charge.playing or _voice_fire.playing:
			_voice_charge.stop()
			_voice_fire.stop()

	# SFX: dengung naik saat charging, hum stabil saat firing.
	if _state == State.CHARGING and not _is_echo:
		if not _charge_sfx.playing:
			_charge_sfx.play()
		_charge_sfx.pitch_scale = lerpf(0.75, 1.3, charge)
		_charge_sfx.volume_db = lerpf(-12.0, -5.0, charge)
	elif _charge_sfx.playing:
		_charge_sfx.stop()
	if _state == State.FIRING and not _is_echo:
		if not _hum_sfx.playing:
			_hum_sfx.play()
		_hum_sfx.pitch_scale = lerpf(0.85, 1.12, _fire_charge)
		_hum_sfx.volume_db = lerpf(-14.0, -9.0, _fire_charge)
	elif _hum_sfx.playing:
		_hum_sfx.stop()

	_mesh.visible = false if USE_MANEKI_BEAM else _state != State.CHARGING # precursor panjang diganti orb+ring; beam-nya kini maneki
	if _intensity <= 0.001 and _state == State.IDLE:
		visible = false
		_sparks.emitting = false
		return
	visible = true


func _set_loop(p: AudioStreamPlayer) -> void:
	var s := p.stream as AudioStreamOggVorbis
	if s != null:
		s.loop = true


## Tier kekuatan (0..3) dari charge tembakan: makin penuh, makin putih
## terang beam-nya (s1 kuning hangat -> s4 putih-panas). Dipakai bersama
## pemilihan spec dan intensitas penggelapan malam.
func _tier_index() -> int:
	if _fire_charge < 0.45:
		return 0
	elif _fire_charge < 0.65:
		return 1
	elif _fire_charge < 0.85:
		return 2
	return 3


func _tier_spec_path() -> String:
	return TIER_SPECS[_tier_index()]


## Kartu tint -> house-style maneki terdekat ("" bila tak ada yang cocok).
func _match_tint_style(color: Color) -> String:
	var best := ""
	var best_d := 1.0e9
	for c in TINT_STYLES:
		var d: float = (color.r - c.r) ** 2 + (color.g - c.g) ** 2 + (color.b - c.b) ** 2
		if d < best_d:
			best_d = d
			best = TINT_STYLES[c]
	return best if best_d < 0.1225 else ""


## Ujung beam dalam koordinat global: titik raycast saat kena dinding/
## musuh, atau panjang bebas mengikuti _len_factor yang sudah halus.
func _beam_end_global() -> Vector2:
	if _state == State.FIRING and _hit_wall:
		return _hit_pos
	var dir := Vector2.RIGHT.rotated(global_rotation)
	return global_position + dir * MAX_LENGTH * _len_factor


## Spawn beam maneki untuk cast ini: dari orb, ke titik raycast,
## ditahan tanpa rencana pass (release dipanggil dari _process saat burn
## hampir habis — hold_for mendiskontisasi durasi per pass sustain dan
## membuat tap singkat menggantung), lebar mengikuti charge.
## Tint kartu jalan lewat house-style yang menimpa palette spec per tier.
func _spawn_maneki_beam() -> void:
	_fx_spawned = true
	_fx_released = false
	_light_release_amount = 0.0
	_fx_age = 0.0
	# Cast sebelumnya harus sudah selesai; bila masih ada sisa outro,
	# bebaskan supaya tidak pernah menumpuk dua beam di titik yang sama.
	if is_instance_valid(_fx):
		_fx.queue_free()
		_fx = null
	var parent := get_tree().current_scene
	if parent == null:
		return
	var opts := {}
	if _tint_style != "":
		opts["style"] = _tint_style
	_fx = Vfx.spawn(_tier_spec_path(), parent, Vector2.ZERO, opts)
	if _fx == null:
		return
	# Echo sedikit lebih tipis dari beam utama: dengan spacing 28px, tiga
	# beam selebar penuh dulu menyatu jadi satu blob putih raksasa di layar
	# (lebar sheath maneki 61-92px x scale fx). Core echo yang lebih tipis
	# tetap menyisakan celah gelap antar-lajur sehingga tiga beam paralel
	# terbaca sebagai tiga beam, bukan satu beam superlebar.
	_fx.scale = Vector2.ONE * (0.5 + 0.7 * _fire_charge) * (0.82 if _is_echo else 1.0)
	_fx.bind_point("from", _orb)
	_fx.set_point("to", _beam_end_global())
	_fx.finished.connect(_on_maneki_finished)


func _on_maneki_finished() -> void:
	_fx = null


## Semua musuh dalam jangkauan auto-aim, terurut dari terdekat (diukur
## dari beam utama). Dipanggil auto_aim_angle tiap physics frame; echo
## membaca daftar yang sama dan mengambil slot peringkatnya sendiri.
func _ranked_enemies() -> Array[Node2D]:
	var list: Array[Node2D] = []
	# Daftar cache per-frame + jarak kuadrat: fungsi ini dipanggil tiap
	# physics frame saat kartu auto-aim aktif (pola lama mengalokasikan
	# array grup baru dan mengambil sqrt di setiap perbandingan sort).
	var range_sq := AUTO_AIM_RANGE * AUTO_AIM_RANGE
	for e in EnemyPawn.get_enemies_cached(get_tree()):
		if e == null:
			continue
		if global_position.distance_squared_to(e.global_position + Vector2(0.0, -14.0)) <= range_sq:
			list.append(e)
	var origin := global_position
	list.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	return list


## Sudut bidikan efektif beam utama: musuh terdekat bila kartu auto-aim
## aktif, fallback (kursor) bila tidak ada musuh dalam jangkauan.
## Dipakai SkillManager.update_beam — satu-satunya penulis rotation beam
## utama, supaya raycast physics dan visual tidak berperang dengan kursor.
func auto_aim_angle(fallback: float) -> float:
	if get_final_stat(&"auto_aim") <= 0.5:
		return fallback
	_ranked_targets = _ranked_enemies()
	if _ranked_targets.is_empty():
		return fallback
	var target := _ranked_targets[0]
	return (target.global_position + Vector2(0.0, -14.0) - global_position).angle()


## Khusus echo: bidik dari posisinya sendiri di awal physics frame,
## sebelum raycast-nya sendiri — lapisannya konvergen ke musuh yang sama.
## Beam utama tidak disentuh di sini (rotasinya dari SkillManager).
func _apply_auto_aim() -> void:
	if not _is_echo:
		return
	var main_beam := get_parent() as BeamPlasmaSkill
	var target: Node2D = null
	if get_final_stat(&"auto_aim") > 0.5 and (_input_held or is_charging() or is_firing()) \
			and main_beam != null and not main_beam._ranked_targets.is_empty():
		# Lapis ini mengambil target peringkatnya sendiri (slot 1 = echo
		# pertama -> musuh kedua, slot 2 -> musuh ketiga). Bila musuh
		# kurang dari jumlah lapis, lapis sisanya fokus ke target utama.
		var ranked := main_beam._ranked_targets
		var slot := 1 + _echo_index
		target = ranked[slot] if slot < ranked.size() else ranked[0]
	if target == null or not is_instance_valid(target):
		rotation = 0.0
		return
	if main_beam != null:
		var ga := (target.global_position + Vector2(0.0, -14.0) - global_position).angle()
		rotation = ga - main_beam.global_rotation


func _begin_fire() -> void:
	_fire_charge = maxf(charge, MIN_FIRE_CHARGE)
	_blast_sfx.pitch_scale = lerpf(0.9, 1.15, _fire_charge)
	if not _is_echo:
		if _blast_sfx.playing:
			_blast_sfx.stop()
		_blast_sfx.play()
	_fire_time_left = lerpf(0.25, 1.7, _fire_charge) * float(get_final_stat(&"fire_duration"))
	_state = State.FIRING
	if _material != null:
		_material.set_shader_parameter("core_width", lerpf(0.06, 0.132, _fire_charge))


## Setengah lebar badan beam untuk damage (px dari garis tengah beam).
## Badan visual maneki (lapis streaks/core) jauh lebih tebal dari raycast
## garis-tengah yang lama, jadi musuh yang tertutup visual beam tapi tidak
## tepat di garis tengah dulu tidak kena damage sama sekali. Khususnya
## fatal di echo paralel: offsetnya +/-echo_spacing (28px) dari garis
## bidikan, sedangkan radius badan musuh hanya 14px — kedua echo selalu
## meleset dari musuh yang dibidik persis di tengah (damage paralel x2
## terukur sama dengan solo). Lebar ini mengikuti badan streaks visual
## per tier charge dan selalu >= echo_spacing - radius musuh terkecil
## (28 - 14 = 14), supaya ketiga beam tetap mengenai satu target yang sama
## seperti desain kartu (DPS maks 1.0 + 0.6 + 0.6 = 2.2x) di segala charge.
func _damage_halfwidth() -> float:
	return lerpf(14.0, 18.0, clampf(_fire_charge, 0.0, 1.0))


## Damage beam selebar badan visualnya: 3 ray sejajar (tengah + kedua tepi
## badan beam) dari sumber beam ini. Musuh yang sama tidak didamage dua
## kali oleh beam yang sama dalam satu frame (dedupe per collider), tapi
## beam utama dan tiap echo tetap menumpuk damage-nya masing-masing.
## Ray tepi dibatasi panjang titik kena ray tengah (dinding), dengan
## kelonggaran sebesar halfwidth supaya tepian beam yang miring terhadap
## dinding tidak terpotong sebelum dindingnya.
func _apply_beam_damage(
		from: Vector2, dir: Vector2, length: float, hit_wall: bool,
		exclude: Array[RID], delta: float) -> void:
	var half := _damage_halfwidth()
	var perp := dir.orthogonal()
	var reach := length + half if hit_wall else MAX_LENGTH
	var dmg := get_final_stat(&"base_damage")
	if _is_echo:
		dmg *= float(get_final_stat(&"echo_damage_multiplier"))
	dmg *= _fire_charge * delta
	var damaged := {}
	for offset_value in [-half, 0.0, half]:
		var offset := float(offset_value)
		var ray_from: Vector2 = from + perp * offset
		var ray_to: Vector2 = from + dir * reach + perp * offset
		var query := PhysicsRayQueryParameters2D.create(ray_from, ray_to, 0xFFFFFFFF, exclude)
		query.collide_with_bodies = true
		query.collide_with_areas = false
		var result := get_world_2d().direct_space_state.intersect_ray(query)
		if result.is_empty():
			continue
		var collider := result["collider"] as Object
		if collider is EnemyPawn and not damaged.has(collider.get_instance_id()):
			damaged[collider.get_instance_id()] = true
			(collider as EnemyPawn).take_damage(dmg, global_position, 0.0)


func _physics_process(delta: float) -> void:
	if _state == State.IDLE and _intensity <= 0.001:
		_sparks.emitting = false
		_hit_wall = false
		_was_hitting = false
		return
	if _state == State.CHARGING:
		_mesh.visible = false
		_sparks.emitting = false
		_hit_wall = false
		_was_hitting = false
		return
	# Echo auto-aim dari posisinya sendiri, sebelum raycast di bawah.
	_apply_auto_aim()
	var from := global_position
	# global_rotation: echo adalah anak beam utama yang ikut berputar,
	# rotasi lokalnya selalu 0 — arah tembak harus dari rotasi global.
	var dir := Vector2.RIGHT.rotated(global_rotation)
	var to := from + dir * MAX_LENGTH
	var exclude: Array[RID] = []
	if _exclude_rid.is_valid():
		exclude.append(_exclude_rid)
	var query := PhysicsRayQueryParameters2D.create(from, to, 0xFFFFFFFF, exclude)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var result := get_world_2d().direct_space_state.intersect_ray(query)

	var hit := not result.is_empty()
	_hit_wall = hit
	if hit:
		_hit_pos = result["position"] as Vector2
	if hit and not _was_hitting and _state == State.FIRING and not _is_echo:
		if _impact_sfx.playing:
			_impact_sfx.stop()
		_impact_sfx.play()
	_was_hitting = hit
	var length := MAX_LENGTH
	if hit:
		length = from.distance_to(result["position"] as Vector2)
	if _state == State.FIRING:
		_apply_beam_damage(from, dir, length, hit, exclude, delta)
	var target_factor := clampf(length / MAX_LENGTH, 0.05, 1.0)
	var thickness := 0.3
	match _state:
		State.CHARGING:
			target_factor *= 0.25 + 0.75 * charge
			thickness = lerpf(0.30, 0.55, charge)
		State.FIRING:
			target_factor *= 0.45 + 0.55 * _fire_charge
			thickness = lerpf(0.55, 1.25, _fire_charge)
	if not hit:
		target_factor *= randf_range(0.96, 1.05) # flicker panjang saat bebas
	_len_factor = lerpf(_len_factor, target_factor, 0.65)

	_mesh.scale = Vector2(_len_factor, thickness)
	_mesh.position = Vector2(BASE_HALF * _len_factor, 0.0)
	_sparks.position = Vector2(MAX_LENGTH * _len_factor, 0.0)
	_splat.position = Vector2(MAX_LENGTH * _len_factor, 0.0)
	_sparks.emitting = _state == State.FIRING and hit and not USE_MANEKI_BEAM

	# Ujung beam maneki mengikuti titik raycast (atau panjang bebas yang
	# sudah dihaluskan _len_factor di atas).
	if USE_MANEKI_BEAM and is_instance_valid(_fx):
		_fx.set_point("to", _beam_end_global())

class_name SkillManager
extends Node2D
## Host semua skill aktif player (Player/SkillManager).
## player.gd hanya meneruskan intent input ke sini; logika per-skill
## hidup di node anak BaseSkill (BeamPlasmaSkill, NovaBurstSkill, dan
## katalog skill baru: SparkVolley, ChibiDrone, PhotonBoomerang,
## StaticField, DashShockwave).

signal skill_activated(skill: BaseSkill)

# Urutan untuk level_up_lowest_skill() (demo/playtest, tombol L di player).
const LEVEL_UP_PRIORITY: Array[String] = [
	"spark_volley", "chibi_drone", "photon_boomerang", "static_field", "dash_shockwave", "sky_smite",
]

var beam_plasma: BeamPlasmaSkill
var nova_burst: NovaBurstSkill
var spark_volley: SparkVolleySkill
var chibi_drone: ChibiDroneSkill
var photon_boomerang: PhotonBoomerangSkill
var static_field: StaticFieldSkill
var dash_shockwave: DashShockwaveSkill
var sky_smite: SkySmiteSkill

## Sudut bidikan terakhir player (diperbarui player.gd tiap physics frame);
## dipakai skill AUTO_COOLDOWN sebagai fallback bila tidak ada musuh.
var aim_angle: float = PI / 2.0


func _ready() -> void:
	for child in get_children():
		var skill := child as BaseSkill
		if skill == null:
			continue
		skill.activated.connect(_on_skill_activated)
		if skill is BeamPlasmaSkill:
			beam_plasma = skill as BeamPlasmaSkill
		elif skill is NovaBurstSkill:
			nova_burst = skill as NovaBurstSkill
		elif skill is SparkVolleySkill:
			spark_volley = skill as SparkVolleySkill
		elif skill is ChibiDroneSkill:
			chibi_drone = skill as ChibiDroneSkill
		elif skill is PhotonBoomerangSkill:
			photon_boomerang = skill as PhotonBoomerangSkill
		elif skill is StaticFieldSkill:
			static_field = skill as StaticFieldSkill
		elif skill is DashShockwaveSkill:
			dash_shockwave = skill as DashShockwaveSkill
		elif skill is SkySmiteSkill:
			sky_smite = skill as SkySmiteSkill


## Cari skill anak berdasarkan SkillData.id, mis. get_skill_by_id("nova_burst").
func get_skill_by_id(skill_id: String) -> BaseSkill:
	for child in get_children():
		var skill := child as BaseSkill
		if skill != null and skill.data != null and skill.data.id == skill_id:
			return skill
	return null


func upgrade_skill(skill_id: String) -> bool:
	var skill := get_skill_by_id(skill_id)
	if skill == null or not skill.unlocked:
		return false
	return skill.upgrade()


## Buka skill yang terkunci (hanya dari kartu draft Level-Up).
func unlock_skill(skill_id: String) -> bool:
	var skill := get_skill_by_id(skill_id)
	return skill != null and skill.unlock_skill()


## Terapkan satu kartu UpgradeData ke skill tujuan (target_skill_id).
## Kartu global (magnet/heal) ditangani ExperienceManager, bukan ke sini.
func apply_upgrade(upgrade: UpgradeData) -> bool:
	if upgrade == null or upgrade.target_skill_id == "":
		return false
	var skill := get_skill_by_id(upgrade.target_skill_id)
	if skill == null:
		return false
	skill.add_stat_modifier(upgrade.stat_name, upgrade.operation, upgrade.value)
	return true


func try_activate_nova(context: Dictionary = {}) -> bool:
	return nova_burst != null and nova_burst.activate(context)


func get_nova_cooldown_left() -> float:
	if nova_burst == null:
		return 0.0
	return nova_burst.cooldown_left


func try_activate_spark_volley(context: Dictionary = {}) -> bool:
	return spark_volley != null and spark_volley.activate(context)


func try_activate_photon_boomerang(context: Dictionary = {}) -> bool:
	return photon_boomerang != null and photon_boomerang.activate(context)


## Diteruskan dari signal dash_ended player: picu Dash Shockwave di titik
## akhir dash (dengan titik awalnya untuk mode Trail Shockwave).
func on_dash_ended(at_position: Vector2, from_position: Vector2) -> void:
	if dash_shockwave != null:
		dash_shockwave.trigger_at(at_position, from_position)


## Level skill berdasarkan SkillData.id (0 bila belum dimiliki/terkunci,
## mis. Spark Volley & Photon Boomerang sebelum dapat dari draft).
func get_skill_level(skill_id: String) -> int:
	var skill := get_skill_by_id(skill_id)
	if skill == null or not skill.unlocked:
		return 0
	return skill.level


## Sementara untuk demo/playtest (tombol L): naikkan skill katalog baru
## dengan level terendah (urutan LEVEL_UP_PRIORITY bila seri).
## Ganti dengan draft choice saat sistem XP/progression dibuat.
func level_up_lowest_skill() -> bool:
	var best: BaseSkill = null
	var best_level := 999
	for skill_id in LEVEL_UP_PRIORITY:
		var skill := get_skill_by_id(skill_id)
		if skill == null or skill.data == null:
			continue
		if not skill.unlocked:
			continue # skill draft terkunci hanya bisa naik lewat kartu draft
		if skill.level >= maxi(skill.data.max_level, 1):
			continue
		if skill.level < best_level:
			best = skill
			best_level = skill.level
	return best != null and best.upgrade()


## Simpan sudut bidikan player terbaru (fallback auto-target skill AUTO_COOLDOWN).
func set_aim_angle(angle: float) -> void:
	aim_angle = angle


## Teruskan input beam per-frame dari player: tombol ditahan + sudut bidikan.
## Urutan dipertahankan dari player.gd lama: input di-set dulu, baru
## rotasi dibaca dari state beam (charging/firing memakai sudut bidikan,
## sisanya jatuh ke sudut sektor 8 arah facing terakhir).
func update_beam(held: bool, aim_angle: float, fallback_angle_degrees: float) -> void:
	if beam_plasma == null:
		return
	beam_plasma.set_input_held(held)
	if held or beam_plasma.is_charging() or beam_plasma.is_firing():
		# Kartu auto-aim beam: sudut efektif dari skill-nya sendiri
		# (musuh terdekat); aim_angle kursor hanya jadi fallback-nya.
		# Ini mencegah dua penulis rotasi berperang (physics vs process).
		var effective_aim := aim_angle
		if beam_plasma.has_method("auto_aim_angle"):
			effective_aim = beam_plasma.auto_aim_angle(aim_angle)
		beam_plasma.rotation = effective_aim
	else:
		beam_plasma.rotation_degrees = fallback_angle_degrees


func is_beam_active() -> bool:
	return beam_plasma != null and beam_plasma.is_active()


func is_beam_charging() -> bool:
	return beam_plasma != null and beam_plasma.is_charging()


func is_beam_firing() -> bool:
	return beam_plasma != null and beam_plasma.is_firing()


func get_beam_charge() -> float:
	if beam_plasma == null:
		return 0.0
	return beam_plasma.charge


func get_darkness_amount() -> float:
	if beam_plasma == null:
		return 0.0
	return beam_plasma.darkness_amount()


## Pass-through sumber cahaya layar (fake GI) beam. Segmen spill kini
## per lajur (utama + echo paralel): tiap lajur berhenti di titik
## tabraknya sendiri, jadi cahaya tidak lagi tembus/berhenti di titik
## yang berbeda dari beam visualnya saat Beam Paralel aktif.
func get_light_orb_global() -> Vector2:
	if beam_plasma == null:
		return Vector2.ZERO
	return beam_plasma.get_light_orb_global()


func get_light_beam_segment_global() -> PackedVector2Array:
	if beam_plasma == null:
		return PackedVector2Array()
	return beam_plasma.get_light_beam_segment_global()


func get_light_charge_amount() -> float:
	if beam_plasma == null:
		return 0.0
	return beam_plasma.get_light_charge_amount()


func get_light_beam_amount() -> float:
	if beam_plasma == null:
		return 0.0
	return beam_plasma.get_light_beam_amount()


## Semua lajur beam untuk spill layar, urutan tetap: [utama, echo0, echo1].
## Tiap entri {from, to, amount} dalam koordinat global; amount 0 bila
## lajur itu tidak menyala (charging/idle/mati), from/to jatuh ke orb
## lajur itu supaya shader tidak menggambar segmen yatim. Maksimal 3
## lajur (sesuai maks kartu Beam Paralel), selebihnya diabaikan.
func get_light_beam_lanes() -> Array:
	var lanes: Array = []
	if beam_plasma == null:
		return lanes
	var beams: Array[BeamPlasmaSkill] = [beam_plasma]
	beams.append_array(beam_plasma.get_echoes())
	for beam in beams.slice(0, 3):
		var segment: PackedVector2Array = beam.get_light_beam_segment_global()
		var from: Vector2 = beam.get_light_orb_global()
		var to: Vector2 = from
		var amount: float = 0.0
		if segment.size() >= 2:
			from = segment[0]
			to = segment[1]
			amount = beam.get_light_beam_amount()
		lanes.append({"from": from, "to": to, "amount": amount})
	return lanes


## Impact glow layar memakai lajur dengan tabrakan terkuat (bukan selalu
## beam utama): bila echo yang menabrak tapi beam utama luput, glow titik
## tabrak harus tetap muncul di ujung echo itu.
func get_light_impact_amount() -> float:
	var best := 0.0
	for beam in _all_beam_lanes():
		best = maxf(best, beam.get_light_impact_amount())
	return best


## Ujung lajur dengan impact terkuat (titik tabrak untuk glow impact).
## Fallback ke ujung beam utama bila tidak ada lajur yang menabrak.
func get_light_impact_pos_global() -> Vector2:
	if beam_plasma == null:
		return Vector2.ZERO
	var best_beam: BeamPlasmaSkill = beam_plasma
	var best := -1.0
	for beam in _all_beam_lanes():
		var amount := beam.get_light_impact_amount()
		if amount > best:
			best = amount
			best_beam = beam
	var segment := best_beam.get_light_beam_segment_global()
	if segment.size() >= 2:
		return segment[1]
	return best_beam.get_light_orb_global()


func _all_beam_lanes() -> Array[BeamPlasmaSkill]:
	var beams: Array[BeamPlasmaSkill] = []
	if beam_plasma != null:
		beams.append(beam_plasma)
		beams.append_array(beam_plasma.get_echoes())
	return beams


func get_light_beam_core_halfwidth() -> float:
	if beam_plasma == null:
		return 0.018
	return beam_plasma.get_light_beam_core_halfwidth()


## Tint spill mengikuti warna kartu beam yang terpasang (fallback hangat).
func get_light_beam_tint() -> Vector3:
	if beam_plasma == null:
		return Vector3(1.75, 1.50, 1.05)
	return beam_plasma.get_light_beam_tint()


func get_light_charge_tint() -> Vector3:
	if beam_plasma == null:
		return Vector3(1.45, 1.20, 0.82)
	return beam_plasma.get_light_charge_tint()


## Sumber cahaya layar meteor Sky Smite (kepala meteor / titik impact),
## diteruskan dari strike aktif ke shader layar oleh player.gd.
func get_meteor_light_pos_global() -> Vector2:
	if sky_smite == null:
		return Vector2.ZERO
	return sky_smite.get_meteor_light_pos_global()


func get_meteor_light_amount() -> float:
	if sky_smite == null:
		return 0.0
	return sky_smite.get_meteor_light_amount()


## Sumber cahaya layar cakram Photon Boomerang (post-grade, tidak
## ikut tint malam), diteruskan dari skill pemilik ke shader layar.
func get_boomerang_light_pos_global() -> Vector2:
	if photon_boomerang == null:
		return Vector2.ZERO
	return photon_boomerang.get_light_pos_global()


func get_boomerang_light_amount() -> float:
	if photon_boomerang == null:
		return 0.0
	return photon_boomerang.get_light_amount()


## Sumber cahaya layar ring Dash Shockwave (post-grade, tidak ikut
## tint malam), diteruskan dari skill pemilik ke shader layar.
func get_dash_light_pos_global() -> Vector2:
	if dash_shockwave == null:
		return Vector2.ZERO
	return dash_shockwave.get_light_pos_global()


func get_dash_light_amount() -> float:
	if dash_shockwave == null:
		return 0.0
	return dash_shockwave.get_light_amount()


## Dipakai player saat respawn: hentikan voice beam yang sedang berputar.
func stop_beam_voices() -> void:
	if beam_plasma != null:
		beam_plasma.stop_voices()


func _on_skill_activated(skill: BaseSkill) -> void:
	skill_activated.emit(skill)

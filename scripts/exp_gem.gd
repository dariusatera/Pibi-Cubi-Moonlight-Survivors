class_name ExpGem
extends Area2D
## Permata EXP yang jatuh saat musuh mati.
## Di dalam radius magnet permata meluncur ke player dan memberi EXP
## begitu menyentuh radius koleksi. Di-spawn oleh EnemyPawn saat _die().
##
## Visual: shader xp_gem (inti putih-cyan HDR + halo) pada MeshInstance2D
## anak; inti HDR-nya memicu glow Environment. Cahaya post-grade di shader
## layar (tahan tint malam, mekanisme sama seperti beam/boomerang) dibaca
## player.gd dari registry statis di bawah: maks 8 gem terdekat ke player
## dikirim sebagai uniform gem_light_* ke screen_lighting.gdshader.

const GEM_SHADER: Shader = preload("res://shaders/xp_gem.gdshader")
const GEM_QUAD_SIZE := Vector2(44.0, 44.0)
const COLLECT_RADIUS := 26.0
const MAGNET_SPEED_MIN := 260.0
const MAGNET_SPEED_MAX := 560.0
const PLAYER_CENTER_OFFSET := Vector2(0.0, -20.0) # titik dada player

var _exp_value: int = 1
var _magnet_radius: float = 120.0
var _player: Node2D
var _exp_manager: ExperienceManager
var _time := 0.0
var _spawn_t := 0.0
var _collected := false

## Registry semua gem hidup untuk sumber cahaya layar post-grade.
## Register di _ready, cabut di _exit_tree (termasuk jalur _collect yang
## queue_free); query nearest_gems tetap menyaring instance tidak valid
## demi aman saat ganti scene / restart run.
static var _live_gems: Array[ExpGem] = []


## Dipanggil enemy spawner (EnemyPawn._die) SEBELUM gem masuk tree.
func setup(pos: Vector2, exp_value: int, magnet_radius: float,
		player: Node2D, exp_manager: ExperienceManager) -> void:
	global_position = pos
	_exp_value = exp_value
	_magnet_radius = magnet_radius
	_player = player
	_exp_manager = exp_manager


## Maksimum gem terdekat dari origin (untuk uniform cahaya layar;
## jumlah lajur di screen_lighting memang 8).
static func nearest_gems(origin: Vector2, max_count: int) -> Array[ExpGem]:
	var result: Array[ExpGem] = []
	var dists: Array[float] = []
	for i in range(_live_gems.size() - 1, -1, -1):
		if not is_instance_valid(_live_gems[i]):
			_live_gems.remove_at(i)
	for gem in _live_gems:
		if gem._collected:
			continue
		var d := gem.global_position.distance_squared_to(origin)
		# Sisipkan sebagai kandidat terurut naik; buang yang terjauh > maks.
		var slot := result.size()
		while slot > 0 and dists[slot - 1] > d:
			slot -= 1
		if slot >= max_count:
			continue
		result.insert(slot, gem)
		dists.insert(slot, d)
		if result.size() > max_count:
			result.resize(max_count)
			dists.resize(max_count)
	return result


## Kekuatan cahaya layar gem ini: fade-in mengikuti scale-in spawn
## (0.15 detik di _process) x denyut yang sama dengan skala visual gem.
func light_amount() -> float:
	var fade := clampf(_spawn_t / 0.15, 0.0, 1.0)
	return clampf(fade * (1.0 + 0.10 * sin(_time * 5.0)), 0.0, 1.0)


func _exit_tree() -> void:
	_live_gems.erase(self)


func _ready() -> void:
	if not _live_gems.has(self):
		_live_gems.append(self)
	var material := ShaderMaterial.new()
	material.shader = GEM_SHADER
	material.set_shader_parameter("quad_size_px", GEM_QUAD_SIZE)
	var crystal := MeshInstance2D.new()
	var quad := QuadMesh.new()
	quad.size = GEM_QUAD_SIZE
	crystal.mesh = quad
	crystal.material = material
	add_child(crystal)


func _process(delta: float) -> void:
	_time += delta
	_spawn_t += delta
	var s := lerpf(0.3, 1.0, clampf(_spawn_t / 0.15, 0.0, 1.0))
	# Denyut pelan supaya gem gampang terlihat di tengah map yang ramai.
	scale = Vector2.ONE * s * (1.0 + 0.10 * sin(_time * 5.0))
	# Animasi putar lewat transform node: _draw cukup digambar sekali.
	rotation = _time * 2.0


func _physics_process(delta: float) -> void:
	if _collected or not is_instance_valid(_player):
		return
	var to_player := (_player.global_position + PLAYER_CENTER_OFFSET) - global_position
	var dist := to_player.length()
	if dist <= COLLECT_RADIUS:
		_collect()
		return
	if dist <= _magnet_radius:
		var t := clampf(dist / maxf(_magnet_radius, 1.0), 0.0, 1.0)
		var speed := lerpf(MAGNET_SPEED_MAX, MAGNET_SPEED_MIN, t)
		global_position += to_player.normalized() * speed * delta


func _collect() -> void:
	_collected = true
	if is_instance_valid(_exp_manager):
		_exp_manager.add_exp(_exp_value)
	queue_free()


# Visual tidak lagi lewat _draw(); lihat _ready (shader xp_gem).
# Rotasi & skala (termasuk denyut) tetap diterapkan node di _process.

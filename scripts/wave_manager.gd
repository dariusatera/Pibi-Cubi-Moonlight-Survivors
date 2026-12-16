class_name WaveManager
extends Node2D
## Sistem Enemy Wave Spawn: menjalankan WaveEntry berdasarkan waktu run.
##
## - Posisi spawn di luar pandangan: titik acak radius 650-800px dari player
##   (RING), satu titik acak untuk gerombolan (CLUSTER), atau lingkaran penuh
##   radius ~780px mengelilingi player (ENCIRCLE).
## - Posisi selalu dicoba di dalam arena; kandidat yang keluar arena atau
##   menimpa titik obstacle diulang, fallback terakhir di-clamp ke arena.
## - Batas musuh aktif max_enemies (default 150) menjaga FPS.
## - Wrap: musuh yang berjarak > wrap_distance (1100px) dari player
##   dipindahkan ke luar layar di depan arah gerak terakhir player,
##   bukan dihapus — populasi tetap menekan dari arah yang dihadapi.
##
## Node ini menggantikan EnemySpawner lama di Main/World (script lama
## dibiarkan di proyek, tidak lagi terpasang di scene).

signal wave_started(entry: WaveEntry)
signal wave_ended(entry: WaveEntry)
signal waves_looped(cycle_count: int)
## Diteruskan dari sinyal `died` tiap musuh (lihat _on_enemy_died):
## dipakai Main untuk penghitung total kill di HUD/Game Over.
signal enemy_killed(enemy: EnemyPawn)

const ARENA_RECT := Rect2(-1090, -835, 2180, 1670) # sama dengan spawner lama
const OBSTACLES: Array[Vector2] = [
	Vector2(-320, -180), Vector2(300, 150), Vector2(190, -310), Vector2(-170, 300), # crate lama
	Vector2(-560, -380), Vector2(560, -360), Vector2(-580, 330), Vector2(590, 310), # pohon prosedural
	Vector2(-850, -620), Vector2(950, -650), Vector2(250, -800), Vector2(880, 620), # house/windmill/castle/tower
	Vector2(-950, 650), Vector2(-480, 620), Vector2(-350, -650), Vector2(180, -350), # magic tower/tenda/well/rock
]
const CLUSTER_RADIUS := 70.0

## Daftar wave yang dijalankan (diisi dari Inspector, mis. resources/waves/*.tres).
@export var waves: Array[WaveEntry] = []
## Batas maksimal musuh aktif sekaligus di seluruh wave.
@export var max_enemies: int = 150
@export_range(200.0, 1500.0) var spawn_radius_min: float = 650.0
@export_range(200.0, 1800.0) var spawn_radius_max: float = 800.0
## Musuh lebih jauh dari ini dari player akan di-wrap ke depan arah gerak player.
@export_range(300.0, 3000.0) var wrap_distance: float = 1100.0
## Seed RNG spawn (0 = acak dari OS). Isi angka untuk run yang reproduksibel.
@export var rng_seed: int = 0
## Mode endless: setelah wave terakhir selesai (end_time terbesar),
## timeline diulang dari detik 0. Matikan untuk run dengan durasi tetap
## (setelah end terakhir tidak ada spawn lagi).
@export var loop_waves: bool = true
## Mode tanpa musuh (showcase/screenshot): false = tidak ada spawn baru
## dan musuh aktif dibersihkan. Di-toggle runtime dengan N (main.gd),
## dari Inspector node ini, atau otomatis dari argumen --no-enemies.
@export var spawning_enabled: bool = true

## Waktu run berjalan sejak WaveManager masuk tree (detik).
var elapsed_time: float = 0.0

var _enemies: Array[Node2D] = []
var _spawn_timers: Array[float] = []
var _wave_active: Array[bool] = []
var _player_body: CharacterBody2D
var _count_label: Label
var _rng := RandomNumberGenerator.new()
var _last_move_dir := Vector2.DOWN
var _cycle_length := 0.0 # end_time terbesar di waves (dihitung ulang bila waves berubah)
var _cycle_count := 0


func _ready() -> void:
	if rng_seed != 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	if OS.get_cmdline_user_args().has("--no-enemies"):
		spawning_enabled = false
	_spawn_timers.resize(waves.size())
	_wave_active.resize(waves.size())
	_recompute_cycle_length()
	_count_label = get_node_or_null("../../HUD/EnemyCountLabel") as Label
	_update_label()


func _process(delta: float) -> void:
	# waves bisa diganti runtime (test/editor); jaga ukuran array sejajar dengannya.
	if _spawn_timers.size() != waves.size():
		_spawn_timers.resize(waves.size())
		_wave_active.resize(waves.size())
		_recompute_cycle_length()
	if not spawning_enabled:
		return # mode tanpa musuh: timeline berhenti, tidak ada spawn baru
	elapsed_time += delta
	# Endless loop: lewati akhir timeline terakhir -> ulang dari detik 0.
	# Tanpa ini semua entry berhenti aktif setelah end_time terbesar (180 dtk)
	# dan tidak ada spawn lagi selamanya.
	if loop_waves and _cycle_length > 0.0 and elapsed_time >= _cycle_length:
		elapsed_time -= _cycle_length
		_cycle_count += 1
		for i in waves.size():
			if _wave_active[i]:
				_wave_active[i] = false
				if waves[i] != null:
					wave_ended.emit(waves[i])
		waves_looped.emit(_cycle_count)
	if _player_body == null or not is_instance_valid(_player_body):
		_player_body = get_tree().get_first_node_in_group("player") as CharacterBody2D
	if _player_body != null and _player_body.velocity.length() > 20.0:
		_last_move_dir = _player_body.velocity.normalized()

	for i in waves.size():
		var entry := waves[i]
		if entry == null:
			continue
		var active := entry.is_active_at(elapsed_time)
		if active and not _wave_active[i]:
			_wave_active[i] = true
			_spawn_timers[i] = 0.0 # batch pertama langsung saat wave mulai
			wave_started.emit(entry)
		elif not active and _wave_active[i]:
			_wave_active[i] = false
			wave_ended.emit(entry)
		if not active:
			continue
		_spawn_timers[i] -= delta
		if _spawn_timers[i] <= 0.0:
			_spawn_timers[i] = maxf(entry.spawn_interval, 0.05) * _rng.randf_range(0.85, 1.15)
			_spawn_batch(entry)

	_wrap_far_enemies()


## Nyalakan/matikan spawn (mode tanpa musuh). Mematikan membersihkan
## semua musuh aktif tanpa memicu sinyal died/kill (mode showcase,
## bukan kemenangan); menyalakan melanjutkan timeline dari titik berhenti.
func set_spawning_enabled(enabled: bool) -> void:
	spawning_enabled = enabled
	if not enabled:
		for enemy in _enemies:
			if is_instance_valid(enemy):
				enemy.queue_free()
		_enemies.clear()
		_update_label()


## Panjang satu siklus timeline = end_time terbesar di antara waves.
func _recompute_cycle_length() -> void:
	_cycle_length = 0.0
	for entry in waves:
		if entry != null:
			_cycle_length = maxf(_cycle_length, entry.end_time)


## Berapa kali timeline sudah di-loop (mode endless).
func get_cycle_count() -> int:
	return _cycle_count


## Jumlah musuh aktif saat ini (daftar dibersihkan dari instance yang sudah bebas).
func get_active_enemy_count() -> int:
	_prune_invalid_enemies()
	return _enemies.size()


func _spawn_batch(entry: WaveEntry) -> void:
	if not spawning_enabled or _player_body == null or entry == null or entry.enemy_scene == null:
		return
	_prune_invalid_enemies()
	var remaining := maxi(max_enemies - _enemies.size(), 0)
	if remaining <= 0:
		return
	var count := mini(entry.batch_count, remaining)
	match entry.pattern:
		WaveEntry.Pattern.RING:
			for n in count:
				_spawn_one(entry, _ring_position())
		WaveEntry.Pattern.CLUSTER:
			var center := _ring_position()
			for n in count:
				var a := _rng.randf_range(0.0, TAU)
				var d := sqrt(_rng.randf()) * CLUSTER_RADIUS
				_spawn_one(entry, _clamp_to_arena(center + Vector2.from_angle(a) * d))
		WaveEntry.Pattern.ENCIRCLE:
			var offset := _rng.randf_range(0.0, TAU)
			var radius := _rng.randf_range(spawn_radius_min, spawn_radius_max)
			for n in count:
				var a := offset + TAU * float(n) / float(maxi(count, 1))
				var pos := _player_body.global_position + Vector2.from_angle(a) * radius
				_spawn_one(entry, _clamp_to_arena(pos))


func _spawn_one(entry: WaveEntry, pos: Vector2) -> void:
	var enemy := entry.enemy_scene.instantiate() as Node2D
	if enemy == null:
		return
	# Varian acak seperti spawner lama bila scene musuh mendukung setup(variant, pos).
	if enemy.has_method("setup"):
		var roll := _rng.randf()
		var variant := 0
		if roll > 0.80:
			variant = 2
		elif roll > 0.55:
			variant = 1
		enemy.call("setup", variant, pos)
	else:
		enemy.global_position = pos
	if enemy is EnemyPawn:
		(enemy as EnemyPawn).died.connect(_on_enemy_died)
	get_parent().add_child(enemy) # anak langsung World -> ikut Y-sort yang benar
	_enemies.append(enemy)
	_update_label()


## Titik acak radius spawn di sekeliling player, di dalam arena dan
## tidak menimpa titik obstacle. Fallback: sudut acak lalu di-clamp.
func _ring_position() -> Vector2:
	for attempt in 12:
		var a := _rng.randf_range(0.0, TAU)
		var r := _rng.randf_range(spawn_radius_min, spawn_radius_max)
		var pos := _player_body.global_position + Vector2.from_angle(a) * r
		if not ARENA_RECT.has_point(pos):
			continue
		if _near_obstacle(pos, 60.0):
			continue
		return pos
	var fallback_angle := _rng.randf_range(0.0, TAU)
	return _clamp_to_arena(
		_player_body.global_position + Vector2.from_angle(fallback_angle) * spawn_radius_max)


## Pindahkan musuh yang terlalu jauh dari player ke depan arah gerak
## terakhir player (tetap di luar layar), alih-alih menghapusnya.
func _wrap_far_enemies() -> void:
	if _player_body == null:
		return
	for i in range(_enemies.size() - 1, -1, -1):
		var e := _enemies[i]
		if not is_instance_valid(e):
			_enemies.remove_at(i)
			continue
		if e.global_position.distance_to(_player_body.global_position) > wrap_distance:
			e.global_position = _wrap_position()


func _wrap_position() -> Vector2:
	var base_angle := _last_move_dir.angle()
	for attempt in 8:
		var a := base_angle + _rng.randf_range(-1.1, 1.1)
		var r := _rng.randf_range(spawn_radius_min, spawn_radius_max)
		var pos := _player_body.global_position + Vector2.from_angle(a) * r
		if ARENA_RECT.has_point(pos) and not _near_obstacle(pos, 60.0):
			return pos
	var a := base_angle + _rng.randf_range(-1.1, 1.1)
	return _clamp_to_arena(
		_player_body.global_position + Vector2.from_angle(a) * spawn_radius_max)


func _near_obstacle(pos: Vector2, min_dist: float) -> bool:
	for obs in OBSTACLES:
		if pos.distance_to(obs) < min_dist:
			return true
	return false


func _clamp_to_arena(pos: Vector2) -> Vector2:
	var inset := Vector2(30.0, 30.0)
	return pos.clamp(ARENA_RECT.position + inset, ARENA_RECT.end - inset)


func _prune_invalid_enemies() -> void:
	for i in range(_enemies.size() - 1, -1, -1):
		if not is_instance_valid(_enemies[i]):
			_enemies.remove_at(i)


func _on_enemy_died(enemy: EnemyPawn) -> void:
	_enemies.erase(enemy)
	enemy_killed.emit(enemy)
	_update_label()


func _update_label() -> void:
	if _count_label != null:
		_count_label.text = "Musuh aktif: %d" % _enemies.size()

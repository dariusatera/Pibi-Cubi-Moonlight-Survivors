extends Node2D
## Spawn musuh random di arena: interval mengecil seiring waktu,
## batas jumlah musuh aktif bertambah pelan. Posisi spawn dipilih jauh
## dari player dan tidak menimpa crate/pohon.

const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy.tscn")
const ARENA_RECT := Rect2(-1090, -835, 2180, 1670)
const OBSTACLES: Array[Vector2] = [
	Vector2(-320, -180), Vector2(300, 150), Vector2(190, -310), Vector2(-170, 300), # crate lama
	Vector2(-560, -380), Vector2(560, -360), Vector2(-580, 330), Vector2(590, 310), # pohon prosedural
	Vector2(-850, -620), Vector2(950, -650), Vector2(250, -800), Vector2(880, 620), # house/windmill/castle/tower
	Vector2(-950, 650), Vector2(-480, 620), Vector2(-350, -650), Vector2(180, -350), # magic tower/tenda/well/rock
]

var _timer := 1.2
var _elapsed := 0.0
var _enemies: Array = []
var _count_label: Label


func _ready() -> void:
	_count_label = get_node_or_null("../../HUD/EnemyCountLabel") as Label
	_update_label()


func _process(delta: float) -> void:
	_elapsed += delta
	_timer -= delta
	var cap := mini(6 + int(_elapsed / 20.0), 18)
	var interval := maxf(2.2 - _elapsed * 0.01, 0.9)
	if _timer <= 0.0:
		_timer = interval * randf_range(0.8, 1.2)
		if _enemies.size() < cap:
			_spawn_enemy()


func _spawn_enemy() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var pos := _pick_spawn_pos(player)
	var roll := randf()
	var variant := 0
	if roll > 0.80:
		variant = 2
	elif roll > 0.55:
		variant = 1
	var enemy := ENEMY_SCENE.instantiate() as EnemyPawn
	enemy.setup(variant, pos)
	enemy.died.connect(_on_enemy_died)
	get_parent().add_child(enemy) # anak langsung World -> ikut Y-sort yang benar
	_enemies.append(enemy)
	_update_label()


func _pick_spawn_pos(player: Node2D) -> Vector2:
	var best := Vector2.ZERO
	var best_score := -1.0
	for i in 24:
		var candidate := Vector2(
			randf_range(ARENA_RECT.position.x, ARENA_RECT.end.x),
			randf_range(ARENA_RECT.position.y, ARENA_RECT.end.y))
		var score := 9999.0
		if player != null:
			score = minf(score, candidate.distance_to(player.global_position))
		for obs in OBSTACLES:
			score = minf(score, candidate.distance_to(obs))
		if score > 280.0:
			return candidate
		if score > best_score:
			best_score = score
			best = candidate
	return best


func _on_enemy_died(enemy) -> void:
	_enemies.erase(enemy)
	_update_label()


func _update_label() -> void:
	if _count_label != null:
		_count_label.text = "Musuh aktif: %d" % _enemies.size()

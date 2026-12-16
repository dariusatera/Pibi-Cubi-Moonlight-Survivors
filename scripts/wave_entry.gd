class_name WaveEntry
extends Resource
## Konfigurasi satu wave/gelombang musuh (diatur dari Inspector).
## Resource ini cukup data; yang menjalankan adalah WaveManager.

enum Pattern {
	RING, ## Titik acak di sekeliling pemain pada radius spawn.
	CLUSTER, ## Gerombolan musuh berdekatan di satu titik acak (umpan Beam/AoE).
	ENCIRCLE, ## Formasi lingkaran penuh mengepung pemain (sekali trigger per batch).
}

## Detik sejak run mulai saat wave ini aktif.
@export var start_time: float = 0.0
## Detik sejak run mulai saat wave ini berhenti (eksklusif).
@export var end_time: float = 60.0
## Scene musuh yang di-spawn (mis. res://scenes/enemy.tscn).
@export var enemy_scene: PackedScene
## Jeda detik antar-batch spawn selama wave aktif (ada jitter ±15% saat runtime).
## Untuk ENCIRCLE pakai nilai besar agar hanya ter-trigger sekali per jendela.
@export_range(0.1, 120.0, 0.1) var spawn_interval: float = 2.0
## Jumlah musuh per batch spawn. Untuk ENCIRCLE = jumlah musuh mengitari lingkaran.
@export_range(1, 64, 1) var batch_count: int = 1
@export var pattern: Pattern = Pattern.RING


func is_active_at(t: float) -> bool:
	return t >= start_time and t < end_time

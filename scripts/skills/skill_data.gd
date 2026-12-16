class_name SkillData
extends Resource
## Data statis satu skill roguelike (arsenal: godot-roguelike-arsenal).
## Nilai di sini adalah nilai dasar level 1; upgrade/modifier diterapkan
## lewat BaseSkill.get_modified_stat(), bukan dengan mengubah Resource ini.

enum TriggerMode {
	MANUAL, ## Di-cast player lewat input/context (Beam held, Nova tekan).
	AUTO_COOLDOWN, ## Menembak sendiri tiap cooldown ke target otomatis.
}

## Cara skill ini terpicu. Spark Volley & Photon Boomerang = AUTO_COOLDOWN.
@export var trigger_mode: TriggerMode = TriggerMode.MANUAL
## ID stabil untuk lookup di SkillManager, mis. "beam_plasma".
@export var id: String = ""
## Nama tampil untuk HUD/UI.
@export var skill_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var max_level: int = 5
## Cooldown dasar antar-cast (detik). 0 untuk skill continuous/input-held seperti beam.
@export var cooldown: float = 0.0
## Damage dasar per skill. Untuk beam = DPS saat charge penuh.
@export var base_damage: float = 0.0
## Tag untuk sinergi antar-skill, mis. ["Beam"], ["AoE"], ["DashModifier"].
@export var tags: Array[String] = []

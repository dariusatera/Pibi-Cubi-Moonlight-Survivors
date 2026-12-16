class_name UpgradeData
extends Resource
## Satu pilihan kartu upgrade pada layar Level-Up (diatur dari Inspector).
## Efek diterapkan ExperienceManager/SkillManager berdasarkan field di bawah.

enum Operation {
	MULTIPLY, ## stat = stat * value (mis. damage x1.2, cooldown x0.8)
	ADD, ## stat = stat + value
}

## ID unik upgrade ini (mis. "beam_damage_up", "heal").
@export var id: String = ""
## Nama tampil pada kartu.
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## Skill tujuan (SkillData.id, mis. "beam_plasma"). String kosong/"magnet"
## berarti efek global ditangani ExperienceManager; id "heal" = sembuh.
@export var target_skill_id: String = ""
## Stat tujuan: "damage" (alias "base_damage"), "cooldown", "charge_speed",
## "radius", "magnet_radius", dst.
@export var stat_name: StringName = &"damage"
@export var operation: Operation = Operation.MULTIPLY
## Nilai efek sesuai operation (1.2 = +20% untuk MULTIPLY).
@export var value: float = 1.0
## Batas jumlah kartu ini boleh diambil per run (0 = tanpa batas).
@export var max_stacks: int = 0
## Grup draft eksklusif (mis. "beam_color"): maksimal 1 kartu dari grup
## yang sama per roll draft, dan setelah satu dipilih seluruh grup
## keluar dari pool untuk sisa run.
@export var draft_group: StringName = &""
## Warna beam untuk kartu grup beam_color (diabaikan kartu lain).
@export var beam_color: Color = Color(1, 1, 1)
## Kartu ini membuka skill baru di Lv1 (hanya dari draft; target_skill_id = id skill).
@export var skill_unlock: bool = false
## Kartu ini menaikkan level skill 1x Lv2-5 (hanya dari draft; target_skill_id = id skill).
@export var is_skill_level_up: bool = false

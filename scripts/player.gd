extends CharacterBody2D
## Player top-down 3/4, gerak & animasi 8 arah (S, SE, E, NE, N, NW, W, SW).
##
## Animasi terdaftar di player.tscn (SpriteFrames):
##   idle_<arah>  : 8 arah, dari assets/spritesheets/processed/idle_*.png
##   walk_<arah>  : semua 8 arah punya walk. s/se/sw/n/nw/e/w dari sheet
##                  asli; ne adalah cerminan horizontal per-frame dari nw
##                  (NE memang cerminan NW).
## Bobbing di _update_bob hanya aktif untuk arah yang tidak ada di
## WALK_DIRS — saat ini tidak ada (semua arah punya walk), jadi bob = 0.

## Dipancarkan tepat setelah dash selesai (posisi akhir dash).
## Didengar SkillManager untuk memicu DashShockwaveSkill.
signal dash_ended(at_position: Vector2, from_position: Vector2)

## Dipancarkan sekali saat HP habis. Didengar Main (main.gd) untuk
## membuka Game Over; player sendiri tidak lagi teleport/refill.
signal died

const WALK_SPEED := 190.0
const RUN_SPEED := 320.0
const ACCEL := 1400.0 # px/detik^2, untuk akselerasi & deselerasi
const SPRITE_BASE_Y := -42.7 # posisi sprite supaya kaki tepat di origin player
const BOB_AMOUNT := 3.0
const JOY_DEADZONE := 0.2 # analog kiri (gamepad) di bawah ini dianggap diam

# Indeks 0..7 searah jarum jam dari kanan, karena sudut layar Godot:
# kanan 0deg, bawah 90deg, kiri 180deg, atas -90deg.
const DIR_ORDER: Array[String] = ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
const DIR_LABELS := {
	"e": "E (kanan)",
	"se": "SE (kanan-bawah)",
	"s": "S (bawah/depan)",
	"sw": "SW (kiri-bawah)",
	"w": "W (kiri)",
	"nw": "NW (kiri-atas)",
	"n": "N (atas/belakang)",
	"ne": "NE (kanan-atas)",
}
const WALK_DIRS: Array[String] = ["e", "se", "s", "sw", "w", "nw", "n", "ne"] # semua 8 arah punya walk
# Sudut beam per arah (derajat, searah DIR_ORDER; 0 = ke kanan/east).
const AIM_ANGLES: Array[float] = [0.0, 45.0, 90.0, 135.0, 180.0, -135.0, -90.0, -45.0]
const DASH_SPEED := 620.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 1.1
const ARENA_HALF_EXTENT := Vector2(1152.0, 896.0) # setengah arena di dalam dinding Bounds
const ARENA_MARGIN := Vector2(18.0, 12.0) # margin badan player ke dinding arena saat dash
# Cooldown/radius/damage Nova Burst kini di NovaBurstSkill + nova_burst.tres.
const PLAYER_MAX_HP := 100

@export var screen_fx_path: NodePath

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var skill_manager: SkillManager = $SkillManager
@onready var camera: Camera2D = $Camera2D
@onready var _voice_dash: AudioStreamPlayer = $VoiceDash
@onready var _voice_dash_2: AudioStreamPlayer = $VoiceDash2
@onready var _voice_hurt: AudioStreamPlayer = $VoiceHurt
@onready var _voice_hurt_2: AudioStreamPlayer = $VoiceHurt2
@onready var _voice_death: AudioStreamPlayer = $VoiceDeath
@onready var _dash_sfx: AudioStreamPlayer = $DashSfx

var facing_index: int = 2 # mulai menghadap S (depan kamera)
var _bob_time := 0.0
var _hp_bar: ProgressBar
var _dash_bar: ProgressBar
var _nova_bar: ProgressBar
var _aim_angle := PI / 2.0 # sudut bidikan terakhir (radian), awalnya ke bawah/S
var _darkness := 0.0 # tingkat penggelapan map saat charge/firing
var _screen_material: ShaderMaterial
var _sprite_material: ShaderMaterial
var hp := PLAYER_MAX_HP
var _dead := false
var _invuln_timer := 0.0
var _dash_time_left := 0.0
var _dash_cd_left := 0.0
var _dash_dir := Vector2.DOWN
var _dash_start_pos := Vector2.ZERO # titik awal dash terakhir (untuk Trail Shockwave)
var _dash_saved_mask := 1 # collision_mask sebelum dash (phase-through selama dash)
var _dash_held_prev := false
var _dash_voice_last := -1 # indeks voice dash terakhir (0/1), -1 = belum pernah
var _hurt_voice_last := -1 # indeks voice hurt terakhir (0/1), -1 = belum pernah
var _nova_held_prev := false
var _level_held_prev := false
var _shake_time_left := 0.0
var _ghost_timer := 0.0
var _ghosts: Array[Sprite2D] = []
var _ghost_lives: Array[float] = []
var _god_mode := false # mode kebal debug (tombol HUD / K): take_damage diabaikan
var _god_key_prev := false
var _god_button: Button


func _ready() -> void:
	_ensure_input_actions()
	# Bar HUD di scene utama (opsional: absen saat player.tscn jalan
	# sendiri), dicari langsung sebagai CanvasLayer "HUD" di root scene
	# (sebelumnya lewat DirectionLabel yang kini sudah dihapus dari HUD).
	var hud := _find_hud_canvas()
	if hud != null:
		_hp_bar = hud.get_node_or_null("HpBar") as ProgressBar
		_dash_bar = hud.get_node_or_null("DashBar") as ProgressBar
		_nova_bar = hud.get_node_or_null("NovaBar") as ProgressBar
	UiStyle.style_bar(_hp_bar, Color(0.35, 0.95, 0.55))
	UiStyle.style_bar(_dash_bar, Color(0.45, 0.80, 1.0))
	UiStyle.style_bar(_nova_bar, Color(1.0, 0.75, 0.35))
	_setup_god_button()
	if not screen_fx_path.is_empty():
		var fx_node := get_node_or_null(screen_fx_path) as CanvasItem
		if fx_node != null:
			_screen_material = fx_node.material as ShaderMaterial
	if _screen_material == null:
		# Fallback: path eksportir tidak terisi di player.tscn (LightingFX
		# sekarang di root main scene). Tanpa ini charge_darkness tidak
		# pernah tertulis ke shader dan map tidak pernah gelap.
		var scene := get_tree().current_scene
		if scene != null:
			var fx_fallback := scene.get_node_or_null("LightingFX/LightingQuad") as CanvasItem
			if fx_fallback != null:
				_screen_material = fx_fallback.material as ShaderMaterial
	sprite.position = Vector2(0.0, SPRITE_BASE_Y)
	_sprite_material = sprite.material as ShaderMaterial
	add_to_group("player")
	# Shake kamera saat Nova Burst di-cast (feedback lama, kini via signal skill).
	skill_manager.skill_activated.connect(_on_skill_activated)
	# Dash selesai -> Dash Shockwave (SkillManager meneruskan ke skill-nya).
	dash_ended.connect(skill_manager.on_dash_ended)
	_play_current_animation(false)


func _physics_process(delta: float) -> void:
	if _dead:
		velocity = Vector2.ZERO
		return
	var input_vector := Input.get_vector(
		"move_left", "move_right", "move_up", "move_down"
	)
	var moving := input_vector.length() > 0.01
	var sprinting := moving and Input.is_physical_key_pressed(KEY_SHIFT)
	var analog_factor := 1.0

	# Gamepad Xbox dipakai hanya saat keyboard/panah diam, supaya keduanya
	# tidak berebut. Analog kiri/d-pad untuk gerak, RB/LB/RT untuk lari.
	var joy_move := _get_gamepad_move_vector()
	if not moving and joy_move.length() > 0.01:
		input_vector = joy_move
		moving = true
		analog_factor = joy_move.length() # miring sedikit = jalan pelan
		sprinting = _is_gamepad_sprint_pressed()

	# Sudut bidikan (kursor / analog kanan) dihitung pagi-pagi supaya
	# dash dan beam memakai arah yang sama di frame ini.
	var pad_aim := _get_gamepad_aim_vector()
	var mouse_aim := get_global_mouse_position() - global_position
	if pad_aim.length() > 0.05:
		_aim_angle = pad_aim.angle()
	elif mouse_aim.length() > 10.0:
		_aim_angle = mouse_aim.angle()
	# Fallback bidikan skill AUTO_COOLDOWN (Spark Volley/Photon Boomerang)
	# bila tidak ada musuh terdekat untuk di-auto-target.
	skill_manager.set_aim_angle(_aim_angle)

	_dash_cd_left = maxf(_dash_cd_left - delta, 0.0)
	_invuln_timer = maxf(_invuln_timer - delta, 0.0)

	var speed := (RUN_SPEED if sprinting else WALK_SPEED) * analog_factor

	if moving:
		facing_index = _direction_index_from_vector(input_vector)

	# Dash: Space / klik kanan / tombol B Xbox. Arah: analog kanan bila
	# digerakkan, lalu arah gerak, terakhir arah bidikan kursor. Selama
	# dash phase-through (tembus prop/musuh); posisi di-clamp arena.
	var dash_held := (
		Input.is_physical_key_pressed(KEY_SPACE)
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		or _is_gamepad_button_pressed(JOY_BUTTON_B)
	)
	if dash_held and not _dash_held_prev and _dash_cd_left <= 0.0 and _dash_time_left <= 0.0:
		_dash_start_pos = global_position
		# Phase-through selama dash: mask tabrakan dimatikan supaya dash
		# menembus prop/musuh (tidak nyangkut di objek); posisi akhir
		# di-clamp ke dalam arena di bawah, mask dipulihkan saat selesai.
		_dash_saved_mask = collision_mask
		collision_mask = 0
		_dash_time_left = DASH_TIME
		_dash_cd_left = DASH_COOLDOWN
		_play_random_dash_voice()
		_play_voice(_dash_sfx)
		if pad_aim.length() > 0.05:
			_dash_dir = pad_aim.normalized()
		elif moving:
			_dash_dir = input_vector.normalized()
		else:
			_dash_dir = Vector2.from_angle(_aim_angle)
	_dash_held_prev = dash_held

	var target_velocity: Vector2 = input_vector.normalized() * speed if moving else Vector2.ZERO
	var dash_just_ended := false
	if _dash_time_left > 0.0:
		_dash_time_left -= delta
		if _dash_time_left <= 0.0:
			dash_just_ended = true
		velocity = _dash_dir * DASH_SPEED
		_ghost_timer -= delta
		if _ghost_timer <= 0.0:
			_spawn_ghost()
			_ghost_timer = 0.03
	else:
		velocity = velocity.move_toward(target_velocity, ACCEL * delta)
	move_and_slide()
	if _dash_time_left > 0.0 or dash_just_ended:
		# Selama dash (mask=0) jaga posisi tetap di dalam arena.
		global_position.x = clampf(global_position.x,
			-ARENA_HALF_EXTENT.x + ARENA_MARGIN.x, ARENA_HALF_EXTENT.x - ARENA_MARGIN.x)
		global_position.y = clampf(global_position.y,
			-ARENA_HALF_EXTENT.y + ARENA_MARGIN.y, ARENA_HALF_EXTENT.y - ARENA_MARGIN.y)
	if dash_just_ended:
		collision_mask = _dash_saved_mask
		dash_ended.emit(global_position, _dash_start_pos)

	# Nova burst: E / tombol Y Xbox (tekan sekali per cast).
	var nova_held := (
		Input.is_physical_key_pressed(KEY_E)
		or _is_gamepad_button_pressed(JOY_BUTTON_Y)
	)
	if nova_held and not _nova_held_prev:
		skill_manager.try_activate_nova()
	_nova_held_prev = nova_held

	# Spark Volley & Photon Boomerang kini AUTO_COOLDOWN + auto-target
	# (terkunci sampai didapat dari draft Level-Up) — tanpa input manual.
	# Level-up demo/playtest (L): naikkan skill katalog baru dengan level terendah.
	var level_held := Input.is_physical_key_pressed(KEY_L)
	if level_held and not _level_held_prev:
		skill_manager.level_up_lowest_skill()
	_level_held_prev = level_held

	# Beam plasma: TAHAN F / klik kiri / X Xbox untuk charging, LEPAS
	# untuk menembak. Arah beam tepat ke kursor (gamepad: analog kanan);
	# sprite berputar ke sektor 8 arah terdekat dari sudut bidikan itu.
	var held := (
		Input.is_physical_key_pressed(KEY_F)
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		or _is_gamepad_beam_pressed()
	)
	skill_manager.update_beam(held, _aim_angle, AIM_ANGLES[facing_index])
	# Voice charge/fire kini dikelola BeamPlasmaSkill sendiri (pitch mengikuti charge).
	if held or skill_manager.is_beam_active():
		facing_index = _direction_index_from_vector(Vector2.from_angle(_aim_angle))
		if _sprite_material != null: # rim light karakter mengikuti arah beam
			_sprite_material.set_shader_parameter(
				"light_dir", Vector2.from_angle(_aim_angle))
	_update_darkness(delta)

	_play_current_animation(moving)
	sprite.speed_scale = 1.35 if sprinting and moving else 1.0
	_update_bob(delta, moving)
	if skill_manager.is_beam_firing(): # recoil kecil ke belakang saat menembak
		sprite.position -= Vector2.from_angle(_aim_angle) * 2.5
	elif skill_manager.is_beam_charging() and skill_manager.get_beam_charge() > 0.75: # gemetar saat charge penuh
		sprite.position += Vector2(randf_range(-1.2, 1.2), randf_range(-1.2, 1.2))
	_update_hud(moving, sprinting)


func _process(delta: float) -> void:
	# Toggle kebal debug: tombol K (atau tombol HUD di pojok kanan bawah).
	var god_held := Input.is_physical_key_pressed(KEY_K)
	if god_held and not _god_key_prev:
		toggle_god_mode()
	_god_key_prev = god_held
	# Animasi cincin nova kini di NovaBurstSkill._process().
	# Goyangan kamera singkat (nova & respawn).
	if _shake_time_left > 0.0:
		_shake_time_left -= delta
		var amt := 6.0 * maxf(_shake_time_left / 0.25, 0.0)
		camera.offset = Vector2(randf_range(-amt, amt), randf_range(-amt, amt))
		if _shake_time_left <= 0.0:
			camera.offset = Vector2.ZERO
	# Afterimage dash memudar.
	for i in range(_ghosts.size() - 1, -1, -1):
		_ghost_lives[i] -= delta
		if _ghost_lives[i] <= 0.0:
			_ghosts[i].queue_free()
			_ghosts.remove_at(i)
			_ghost_lives.remove_at(i)
		else:
			_ghosts[i].modulate.a = clampf(_ghost_lives[i] / 0.3, 0.0, 1.0) * 0.45
	# Flash merah sesaat setelah kena damage.
	sprite.modulate = Color(1.0, 0.6, 0.6) if _invuln_timer > 0.55 else Color.WHITE


## Petakan vektor gerak ke sektor 8 arah (sudut dibulatkan ke kelipatan 45deg).
func _direction_index_from_vector(v: Vector2) -> int:
	var angle_deg := rad_to_deg(atan2(v.y, v.x))
	var idx := int(round(angle_deg / 45.0)) % 8
	if idx < 0:
		idx += 8
	return idx


## Vektor gerak gamepad (Xbox): d-pad bila ditekan, selain itu analog kiri
## dengan deadzone radial. Panjang vektor hasil = faktor kecepatan analog
## (0..1), arahnya dipakai untuk memilih animasi 8 arah seperti keyboard.
func _get_gamepad_move_vector() -> Vector2:
	var joypads := Input.get_connected_joypads()
	if joypads.is_empty():
		return Vector2.ZERO
	var device: int = joypads[0]

	var dpad := Vector2.ZERO
	if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT):
		dpad.x -= 1.0
	if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT):
		dpad.x += 1.0
	if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP):
		dpad.y -= 1.0
	if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
		dpad.y += 1.0
	if dpad != Vector2.ZERO:
		return dpad.normalized()

	var stick := Vector2(
		Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
	)
	var length := stick.length()
	if length <= JOY_DEADZONE:
		return Vector2.ZERO
	var scaled_length := clampf((length - JOY_DEADZONE) / (1.0 - JOY_DEADZONE), 0.0, 1.0)
	return stick.normalized() * scaled_length


## Lari di gamepad: tombol bahu RB/LB, atau trigger kanan (RT) ditarik > 0.3.
func _is_gamepad_sprint_pressed() -> bool:
	var joypads := Input.get_connected_joypads()
	if joypads.is_empty():
		return false
	var device: int = joypads[0]
	return (
		Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_SHOULDER)
		or Input.is_joy_button_pressed(device, JOY_BUTTON_LEFT_SHOULDER)
		or Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT) > 0.3
	)


## Tembak beam di gamepad: tombol X (kuning di Xbox, sesuai tema beam).
func _is_gamepad_beam_pressed() -> bool:
	var joypads := Input.get_connected_joypads()
	if joypads.is_empty():
		return false
	return Input.is_joy_button_pressed(joypads[0], JOY_BUTTON_X)


func _is_gamepad_button_pressed(button: int) -> bool:
	var joypads := Input.get_connected_joypads()
	if joypads.is_empty():
		return false
	return Input.is_joy_button_pressed(joypads[0], button)


func _spawn_ghost() -> void:
	if sprite.sprite_frames == null:
		return
	var g := Sprite2D.new()
	g.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	g.global_position = sprite.global_position
	g.scale = sprite.scale
	g.flip_h = sprite.flip_h
	g.modulate = Color(1.0, 0.85, 0.4, 0.45)
	g.z_index = -1
	get_parent().add_child(g)
	_ghosts.append(g)
	_ghost_lives.append(0.3)


## Voice dash bergantian acak: pilih acak dari dua clip, tapi jangan
## mengulang clip yang sama dua kali berurutan.
func _play_random_dash_voice() -> void:
	var idx := randi_range(0, 1)
	if idx == _dash_voice_last:
		idx = 1 - idx
	_dash_voice_last = idx
	_play_voice(_voice_dash if idx == 0 else _voice_dash_2)


## Voice hurt bergantian acak seperti dash: acak, tanpa repetisi berurutan.
func _play_random_hurt_voice() -> void:
	var idx := randi_range(0, 1)
	if idx == _hurt_voice_last:
		idx = 1 - idx
	_hurt_voice_last = idx
	_play_voice(_voice_hurt if idx == 0 else _voice_hurt_2)


func _play_voice(p: AudioStreamPlayer) -> void:
	if p == null:
		return
	if p.playing:
		p.stop()
	p.play()


## Feedback player saat skill berhasil di-cast: shake kamera untuk nova
## (dulu di-set langsung di _cast_nova()).
func _on_skill_activated(skill: BaseSkill) -> void:
	if skill.data != null and skill.data.id == "nova_burst":
		_shake_time_left = 0.25


## Sembuhkan HP (dipakai kartu upgrade heal dari ExperienceManager).
func heal(amount: int) -> void:
	if _dead or amount <= 0:
		return
	hp = mini(PLAYER_MAX_HP, hp + amount)


func is_hp_full() -> bool:
	return hp >= PLAYER_MAX_HP


## CanvasLayer HUD scene utama (tempat bar HP/Dash/Nova dan tombol
## KEBAL debug tinggal). Dicari dari root scene, lalu menelusuri
## ancestor player (HUD adalah anak Main, kakek player) supaya tetap
## ketemu saat main.tscn dimuat sebagai instance di scene lain.
func _find_hud_canvas() -> CanvasLayer:
	var scene := get_tree().current_scene
	if scene != null:
		var hud := scene.get_node_or_null("HUD") as CanvasLayer
		if hud != null:
			return hud
	var node: Node = self
	while node != null:
		var found := node.get_node_or_null("HUD") as CanvasLayer
		if found != null:
			return found
		node = node.get_parent()
	return null


## Tombol kebal debug di pojok kanan bawah HUD (klik) / K: saat aktif
## semua damage diabaikan penuh (tanpa knockback & voice hurt) supaya
## testing skill/dash mudah. Indikatornya teks tombol itu sendiri.
func _setup_god_button() -> void:
	var hud := _find_hud_canvas()
	if hud == null:
		return
	_god_button = Button.new()
	_god_button.text = "KEBAL: OFF"
	_god_button.focus_mode = Control.FOCUS_NONE # Space untuk dash tidak memicu tombol
	_god_button.add_theme_font_size_override("font_size", 14)
	_god_button.anchor_left = 1.0
	_god_button.anchor_top = 1.0
	_god_button.anchor_right = 1.0
	_god_button.anchor_bottom = 1.0
	_god_button.offset_left = -170.0
	_god_button.offset_right = -12.0
	_god_button.offset_top = -58.0
	_god_button.offset_bottom = -26.0
	_god_button.pressed.connect(toggle_god_mode)
	hud.add_child(_god_button)


func set_god_mode(enabled: bool) -> void:
	_god_mode = enabled
	if _god_button != null:
		_god_button.text = "KEBAL: ON" if enabled else "KEBAL: OFF"


func toggle_god_mode() -> void:
	set_god_mode(not _god_mode)


## Dipanggil musuh saat menyentuh player. Kebal sesaat setelah kena.
func take_damage(amount: int, from_pos: Vector2) -> void:
	if _dead or _god_mode or _invuln_timer > 0.0 or amount <= 0:
		return
	hp = maxi(hp - amount, 0)
	_invuln_timer = 0.7
	_play_random_hurt_voice()
	var kb := global_position - from_pos
	velocity += (kb.normalized() * 280.0 if kb.length() > 0.01 else Vector2.RIGHT * 280.0)
	if hp <= 0:
		_die()


## HP habis: run selesai di sini. Tidak teleport & tidak refill — Main
## (main.gd) mendengar `died`, membekukan tree, dan membuka Game Over.
func _die() -> void:
	if _dead:
		return
	_dead = true
	skill_manager.stop_beam_voices()
	# ALWAYS supaya voice death tidak terpotong saat Main langsung pause tree.
	_voice_death.process_mode = Node.PROCESS_MODE_ALWAYS
	_play_voice(_voice_death)
	velocity = Vector2.ZERO
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	died.emit()


## Konversi world -> SCREEN_UV yang benar di semua ukuran/resolusi jendela
## (terukur di engine): canvas_transform viewport dibagi ukuran viewport
## logis. Rumus lama (global_transform_with_canvas) meleset ke bawah sebesar
## offset kamera+stretch. Dipakai bersama focus_pos/pool_pos/charge/beam.
## Hasil tidak pernah di-clamp: endpoint beam bebas boleh di luar UV 0..1.
func _world_to_screen_uv(world: Vector2) -> Vector2:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector2(0.5, 0.5)
	return get_viewport().get_canvas_transform() * world / viewport_size


## Tulis tingkat penggelapan map ke shader layar. Naik cepat mengikuti
## charge; turun cepat saat tembakan lepas (malam hanya saat charging,
## beam menyala di map terang lagi dalam ~setengah detik).
func _update_darkness(delta: float) -> void:
	var target := skill_manager.get_darkness_amount()
	var rate := 3.0 if target > _darkness else 1.4
	_darkness = move_toward(_darkness, target, rate * delta)
	if _screen_material != null:
		_screen_material.set_shader_parameter("charge_darkness", _darkness)
		# Titik terang penggelapan mengikuti posisi karakter di layar,
		# supaya badan caster tidak ikut hangus gelap saat charge/fire.
		var focus_world := global_position + Vector2(0.0, -34.0) # titik fokus di dada karakter
		var viewport_size := get_viewport_rect().size
		if viewport_size.x > 0.0:
			_screen_material.set_shader_parameter(
				"focus_pos", _world_to_screen_uv(focus_world))
			# Kolam cahaya: pusat di tengah sprite, supaya lingkarannya
			# membungkus badan Pibi. Konversi canvas sama seperti focus_pos.
			var pool_world := global_position + Vector2(0.0, SPRITE_BASE_Y)
			var pool_uv := _world_to_screen_uv(pool_world)
			_screen_material.set_shader_parameter("pool_pos", pool_uv)
			# Posisi yang sama untuk mask oklusi badan di shader layar:
			# gain gem/prop diredam di dalam radius badan supaya halo
			# sumber di belakang player tidak menembus sprite karakter.
			_screen_material.set_shader_parameter("player_light_pos", pool_uv)
			# Aspect ratio dari ukuran viewport sekarang, supaya pool
			# tetap lingkaran sempurna dalam pixel space di ukuran jendela apa pun.
			if viewport_size.y > 0.0:
				_screen_material.set_shader_parameter(
					"aspect_ratio", viewport_size.x / viewport_size.y)
				# Kolam cahaya bulan menempel di tanah: shader butuh posisi
				# kamera & ukuran viewport dalam piksel dunia.
				if camera != null and camera.zoom.x > 0.0 and camera.zoom.y > 0.0:
					_screen_material.set_shader_parameter(
						"cam_world_pos", camera.global_position)
					_screen_material.set_shader_parameter(
						"viewport_world_size",
						Vector2(viewport_size.x / camera.zoom.x,
							viewport_size.y / camera.zoom.y))
				# bloom_texel + viewport_px dinamis dari ukuran tekstur
				# viewport aktual (sudah termasuk content scale/DPI OS):
				# radius tap blur bloom dan sel grain konstan dalam pixel
				# framebuffer di semua ukuran window (sebelumnya hardcoded
				# 1152x648 sehingga bloom melebar/encer saat fullscreen).
				var vp_tex := get_viewport().get_texture()
				var tex_size := Vector2.ZERO
				if vp_tex != null:
					tex_size = vp_tex.get_size()
				if tex_size.x <= 0.0 or tex_size.y <= 0.0:
					tex_size = Vector2(get_window().size)
				if tex_size.x > 0.0 and tex_size.y > 0.0:
					_screen_material.set_shader_parameter(
						"bloom_texel", Vector2(1.0 / tex_size.x, 1.0 / tex_size.y))
					_screen_material.set_shader_parameter("viewport_px", tex_size)
		_update_beam_light_uniforms()


## Kirim sumber cahaya layar (fake GI: orb charge + segmen beam + impact)
## ke material LightingFX yang sama setiap frame. Posisi mengikuti orb dan
## endpoint apa adanya tanpa smoothing (endpoint beam sudah halus di
## BeamPlasma). Bila segmen/FX tidak valid, semua energy/amount di-0-kan
## agar tidak ada garis cahaya yatim.
func _update_beam_light_uniforms() -> void:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		_screen_material.set_shader_parameter("charge_light_amount", 0.0)
		_screen_material.set_shader_parameter("beam_light_energy", 0.0)
		_screen_material.set_shader_parameter("beam_light_energy_2", 0.0)
		_screen_material.set_shader_parameter("beam_light_energy_3", 0.0)
		_screen_material.set_shader_parameter("impact_light_amount", 0.0)
		_screen_material.set_shader_parameter("meteor_light_amount", 0.0)
		_screen_material.set_shader_parameter("boomerang_light_amount", 0.0)
		_screen_material.set_shader_parameter("dash_light_amount", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount_2", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount_3", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount_4", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount_5", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount_6", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount_7", 0.0)
		_screen_material.set_shader_parameter("gem_light_amount_8", 0.0)
		_screen_material.set_shader_parameter("prop_light_amount", 0.0)
		_screen_material.set_shader_parameter("prop_light_amount_2", 0.0)
		_screen_material.set_shader_parameter("prop_light_amount_3", 0.0)
		_screen_material.set_shader_parameter("prop_light_amount_4", 0.0)
		_screen_material.set_shader_parameter("prop_light_amount_5", 0.0)
		_screen_material.set_shader_parameter("prop_light_amount_6", 0.0)
		_screen_material.set_shader_parameter("player_light_pos", Vector2(-10.0, -10.0))
		return
	var orb_uv := _world_to_screen_uv(skill_manager.get_light_orb_global())
	# Spill per lajur beam (utama + echo paralel): tiap lajur berhenti di
	# titik tabraknya sendiri. beam_to tidak di-clamp ke layar: beam bebas
	# boleh off-screen, matematika point-to-segment di shader tetap benar.
	var lanes := skill_manager.get_light_beam_lanes()
	var lane_suffixes: Array[String] = ["", "_2", "_3"]
	for lane_index in lane_suffixes.size():
		var suffix: String = lane_suffixes[lane_index]
		var from_uv := orb_uv
		var to_uv := orb_uv
		var energy := 0.0
		if lane_index < lanes.size():
			var lane: Dictionary = lanes[lane_index]
			from_uv = _world_to_screen_uv(lane["from"] as Vector2)
			to_uv = _world_to_screen_uv(lane["to"] as Vector2)
			energy = float(lane["amount"])
		_screen_material.set_shader_parameter("beam_light_from" + suffix, from_uv)
		_screen_material.set_shader_parameter("beam_light_to" + suffix, to_uv)
		_screen_material.set_shader_parameter("beam_light_energy" + suffix, energy)
	var impact_amount := skill_manager.get_light_impact_amount()
	_screen_material.set_shader_parameter("beam_impact_pos",
		_world_to_screen_uv(skill_manager.get_light_impact_pos_global()))
	_screen_material.set_shader_parameter("charge_light_pos", orb_uv)
	_screen_material.set_shader_parameter(
		"charge_light_amount", skill_manager.get_light_charge_amount())
	# Tint spill mengikuti warna kartu beam yang terpasang (baca tiap frame
	# supaya ganti warna langsung terlihat di cahaya sekitarnya).
	_screen_material.set_shader_parameter(
		"charge_light_tint", skill_manager.get_light_charge_tint())
	_screen_material.set_shader_parameter(
		"beam_light_core_halfwidth", skill_manager.get_light_beam_core_halfwidth())
	_screen_material.set_shader_parameter(
		"beam_light_tint", skill_manager.get_light_beam_tint())
	_screen_material.set_shader_parameter("impact_light_amount", impact_amount)
	# Cahaya meteor post-grade (mekanisme sama seperti beam di atas):
	# kepala meteor saat jatuh, kilatan titik impact sesudahnya.
	_screen_material.set_shader_parameter("meteor_light_pos",
		_world_to_screen_uv(skill_manager.get_meteor_light_pos_global()))
	_screen_material.set_shader_parameter("meteor_light_amount",
		skill_manager.get_meteor_light_amount())
	# Cahaya post-grade Boomerang & Dash (mekanisme sama seperti beam/
	# meteor): posisinya mengikuti cakram / titik ledakan ring, gain
	# warna diterapkan shader SETELAH tint malam sehingga bloom-nya
	# tidak ikut teredam grade biru.
	_screen_material.set_shader_parameter("boomerang_light_pos",
		_world_to_screen_uv(skill_manager.get_boomerang_light_pos_global()))
	_screen_material.set_shader_parameter("boomerang_light_amount",
		skill_manager.get_boomerang_light_amount())
	_screen_material.set_shader_parameter("dash_light_pos",
		_world_to_screen_uv(skill_manager.get_dash_light_pos_global()))
	_screen_material.set_shader_parameter("dash_light_amount",
		skill_manager.get_dash_light_amount())
	# Cahaya post-grade Kristal EXP (mekanisme sama seperti beam/boomerang):
	# maks 8 gem terdekat dari registry ExpGem; gain diterapkan shader
	# SETELAH tint malam sehingga pendaran cyan gem tetap terlihat di
	# tengah map yang gelap. Lajur kosong amount-nya 0 (shader melewatkannya).
	var gem_suffixes: Array[String] = ["", "_2", "_3", "_4", "_5", "_6", "_7", "_8"]
	var gems := ExpGem.nearest_gems(global_position, gem_suffixes.size())
	for gem_index in gem_suffixes.size():
		var gem_suffix: String = gem_suffixes[gem_index]
		var gem_pos := orb_uv
		var gem_amount := 0.0
		if gem_index < gems.size():
			var gem := gems[gem_index]
			if is_instance_valid(gem):
				gem_pos = _world_to_screen_uv(gem.global_position)
				gem_amount = gem.light_amount()
		_screen_material.set_shader_parameter("gem_light_pos" + gem_suffix, gem_pos)
		_screen_material.set_shader_parameter(
			"gem_light_amount" + gem_suffix, gem_amount)
	# Cahaya post-grade props menyala Fase 2 (GlowProp): maks 6 sumber
	# terdekat dari registry-nya, tiap slot tint+radius sendiri mengikuti
	# glow_color prop tersebut. Mekanisme sama seperti gem di atas.
	var prop_suffixes: Array[String] = ["", "_2", "_3", "_4", "_5", "_6"]
	# Urutan slot: api unggun selalu dapat slot pertama (kolam cahayanya
	# harus tetap menyala walau player jauh), sisanya props yang pusat
	# cahayanya terlihat di layar atau dekat tepinya, terurut terdekat.
	# Sebelumnya murni 4 terdekat dari player sehingga kolam api unggun
	# hilang dari layar saat player berada di sisi map berlawanan.
	var all_props := GlowProp.nearest_sources(global_position, 999)
	var props: Array[GlowProp] = []
	for cand in all_props:
		if cand.kind == GlowProp.Kind.CAMPFIRE:
			props.append(cand)
	for cand in all_props:
		if props.size() >= prop_suffixes.size():
			break
		if cand in props:
			continue
		var cand_uv := _world_to_screen_uv(cand.light_global_position())
		if cand_uv.x >= -0.25 and cand_uv.x <= 1.25 \
				and cand_uv.y >= -0.25 and cand_uv.y <= 1.25:
			props.append(cand)
	for prop_index in prop_suffixes.size():
		var prop_suffix: String = prop_suffixes[prop_index]
		var prop_pos := orb_uv
		var prop_amount := 0.0
		var prop_tint := Vector3(0.85, 1.65, 2.05)
		var prop_radius := 0.035
		if prop_index < props.size():
			var prop := props[prop_index]
			if is_instance_valid(prop):
				prop_pos = _world_to_screen_uv(prop.light_global_position())
				prop_amount = prop.get_light_amount()
				prop_tint = Vector3(
					prop.glow_color.r, prop.glow_color.g, prop.glow_color.b)
				prop_radius = prop.light_radius
		_screen_material.set_shader_parameter("prop_light_pos" + prop_suffix, prop_pos)
		_screen_material.set_shader_parameter(
			"prop_light_amount" + prop_suffix, prop_amount)
		_screen_material.set_shader_parameter("prop_light_tint" + prop_suffix, prop_tint)
		_screen_material.set_shader_parameter(
			"prop_light_radius" + prop_suffix, prop_radius)


## Arah bidikan gamepad: analog kanan (deadzone 0.35). Kosong bila tak dipakai.
func _get_gamepad_aim_vector() -> Vector2:
	var joypads := Input.get_connected_joypads()
	if joypads.is_empty():
		return Vector2.ZERO
	var device: int = joypads[0]
	var stick := Vector2(
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
	)
	return stick.normalized() if stick.length() > 0.35 else Vector2.ZERO


func _play_current_animation(moving: bool) -> void:
	var dir := DIR_ORDER[facing_index]
	var anim := "idle_" + dir
	if moving and dir in WALK_DIRS:
		anim = "walk_" + dir
	if sprite.animation != anim:
		sprite.play(anim)


## Arah tanpa walk (tidak ada saat ini, semua 8 arah sudah punya) diberi
## bobbing kecil mengikuti langkah sebagai cadangan,
## supaya tidak terlihat diam membeku saat berjalan. Arah lain: bob = 0.
func _update_bob(delta: float, moving: bool) -> void:
	var dir := DIR_ORDER[facing_index]
	var bob := 0.0
	if moving and not (dir in WALK_DIRS):
		_bob_time += delta * 11.0
		bob = -absf(sin(_bob_time)) * BOB_AMOUNT
	sprite.position = Vector2(0.0, SPRITE_BASE_Y + bob)


func _update_hud(_moving: bool, _sprinting: bool) -> void:
	# Bar HUD mengisi dari data yang sama: HP asli + fraksi kesiapan
	# Dash/Nova (1 = siap dipakai). (Label status arah/skill yang dulu
	# ditampilkan di panel demo sudah dihapus dari HUD.)
	var nova_cd_left := skill_manager.get_nova_cooldown_left()
	if _hp_bar != null:
		_hp_bar.value = hp
	if _dash_bar != null:
		_dash_bar.value = clampf(1.0 - _dash_cd_left / DASH_COOLDOWN, 0.0, 1.0)
	if _nova_bar != null:
		var nova_max := 1.0
		if skill_manager != null and skill_manager.nova_burst != null:
			nova_max = maxf(skill_manager.nova_burst.get_final_stat(&"cooldown"), 0.001)
		_nova_bar.value = clampf(1.0 - nova_cd_left / nova_max, 0.0, 1.0)


## Daftarkan aksi WASD + panah di InputMap saat game mulai. Sengaja runtime,
## bukan di Project Settings: editor Godot menghapus definisi InputMap
## tulisan tangan dari project.godot saat project disimpan, jadi cara ini
## yang membuat kontrol keyboard tetap jalan. Gamepad tidak lewat InputMap,
## dibaca langsung lewat API joypad (_get_gamepad_move_vector).
func _ensure_input_actions() -> void:
	var bindings := {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
	}
	for action in bindings:
		if InputMap.has_action(action):
			continue # sudah terdaftar (mis. dari project.godot), jangan dobel
		InputMap.add_action(action)
		for keycode in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action, ev)

# Demo Top-Down 3/4 — 8 Arah

Demo gerakan + animasi karakter top-down 8 arah. Buka project ini di Godot 4.4,
lalu tekan **F5** (main scene sudah diset ke `scenes/main.tscn`).

## Kontrol

| Aksi | Tombol |
|---|---|
| Gerak 8 arah | **W A S D** / **Tombol Panah** / gamepad Xbox **analog kiri** atau **D-Pad** |
| Lari | **Shift** (tahan) / Xbox **RB/LB** atau trigger kanan **RT** (tahan) |
| Beam plasma | **tahan F / klik kiri / Xbox X** untuk charge, **lepas** untuk menembak; arah tepat ke kursor (gamepad: analog kanan) |
| Dash | **Space / klik kanan / Xbox B** — meluncur cepat ke arah gerak/bidikan, cooldown 1,1 dtk |
| Nova burst | **E / Xbox Y** — gelombang cincin di sekitar Pibi, damage + knockback, cooldown 3,5 dtk |
| Spark Volley (otomatis) | Terbuka dari draft Level-Up — menembak sendiri ke musuh terdekat |
| Photon Boomerang (otomatis) | Terbuka dari draft Level-Up — cakram otomatis ke musuh terdekat |
| Level-up (demo) | **L** — naikkan level skill katalog terendah (Lv maks 5) |

Gamepad: analog kiri bersifat analog — miring sedikit jalannya pelan,
dorong penuh jalannya penuh (deadzone 0.2, bisa diubah di `player.gd`).
Keyboard selalu didahulukan; gamepad dipakai saat keyboard diam.
Colokkan/pair controller Xbox **sebelum** menjalankan game (atau tunggu
terdeteksi — Godot membaca joypad yang terhubung kapan pun).

HUD di kiri atas menampilkan arah & status animasi yang sedang dipakai.

Beam plasma adalah scene terpisah `scenes/beam.tscn` (shader
`shaders/plasma_beam.gdshader` + `glow_orb.gdshader` +
`charge_ring.gdshader` + partikel) yang di-instance di player, dengan
dua tahap ala anime:

1. **Charging** (tahan tombol): orb energi membesar dan berdenyut di
   tangan, dikelilingi **cincin energi berputar** dengan percikan
   beterbangan (tanpa precursor beam panjang), dan **map digelapkan
   bertahap** lewat uniform `charge_darkness` di shader layar — pixel
   terang/warm dilindungi supaya tetap kontras menyala. Charge penuh
   dalam 0,9 detik.
2. **Firing** (lepas tombol): beam utama menyala sesuai charge (lepas
   cepat = kecil/pendek sebentar, penuh = besar, panjang maks 900px,
   menyala 1,7 detik), map tetap gelap sehingga beam terlihat kontras,
   lalu cahaya kembali normal pelan setelahnya. Ujung beam mengerucut
   lancip, panjang dipotong
   raycast di dinding/crate/pohon, dan di titik tabrak muncul splat
   impact (`impact_splat.gdshader`: blob putih-kuning tidak beraturan,
   tetesan energi, semburan balik) plus partikel percikan yang
   memantul balik, dan recoil kecil pada sprite.

Arah beam tepat mengikuti kursor (bebas 360°; gamepad: analog kanan),
sedangkan sprite karakter berputar ke sektor 8 arah terdekat. Beam
bisa dibelokkan mengikuti kursor selama firing juga.

## Yang sudah jadi

- **Gerak 8 arah penuh** — vektor WASD/panah/gamepad dibulatkan ke sektor 45°
  (`scripts/player.gd`), diagonal tidak lebih cepat dari lurus.
- **Idle 8 arah lengkap** — semua arah punya gambar idle sendiri.
- **Walk 8 arah lengkap** — 7 arah dari sheet asli, NE dari cerminan
  horizontal per-frame NW (4 frame, 8 fps).
- **Kamera follow** (smoothing) dengan batas arena, **Y-sort** supaya crate
  menutupi player saat player berdiri di belakangnya.
- **Collision** — dinding arena + crate/pohon lama + prop besar asset-map
  (house, windmill, castle, tower, tenda, well); player tidak bisa keluar
  arena dan bisa bersembunyi di belakang prop (Y-sort).
- Arena sekarang **2304×1792 dari asset-map**: grid 9×7 ground tiles
  256px yang disusun dengan pencocokan tepi (grass/dirt menyambung mulus
  membentuk jalur tanah organik), dihias prop pack (house, windmill,
  castle, menara, tenda, pohon, batu, chest, banner, pagar, dll) plus
  dekorasi prosedural di atasnya (`scripts/ground.gd`: patch, rumbai,
  bunga, semak). Folder `asset-map/__MACOSX/` berisi file sampah macOS
  (`._*.png`) yang bikin error import — aman dihapus.

## Skill tambahan & musuh

- **Dash** (`scripts/player.gd`): meluncur 620px/s selama 0,16 dtk ke
  arah gerak/analog kanan/kursor, dengan afterimage hantu kuning yang
  memudar. Cooldown 1,1 detik.
- **Nova burst**: cincin energi (`nova_ring.gdshader`, di-spawn per
  dentuman) membesar dari Pibi, partikel meledak keluar, kamera
  bergoyang kecil, musuh dalam radius 175px kena 3 damage + knockback.
  Cooldown 3,5 detik. Logika beam & nova kini di `SkillManager`
  (`scripts/skills/beam_plasma.gd`, `scripts/skills/nova_burst.gd`,
  data di `resources/skills/*.tres`); `player.gd` hanya mengurus
  gerak/HP/input/dash.
- **Spark Volley, Photon Boomerang, Chibi Drone, Static Aura, Dash
  Shockwave, Sky Smite** (otomatis/pasif, mulai terkunci Lv0 di HUD —
  hanya bisa didapat Lv1 dan dinaikkan Lv2–5 lewat kartu draft
  Level-Up; dari awal hanya Beam Plasma, Dash, Nova Burst):
  turunan `BaseSkill` di `scripts/skills/`, data statis di
  `resources/skills/*.tres`. Semua punya level 1–5 dengan scaling stat
  per level (lihat `get_modified_stat()` di tiap script skill);
  tekan **L** untuk menaikkan level skill terendah sebagai
  demo/playtest sampai sistem XP/draft dibuat. Level tiap skill
  tampil di HUD.
- **Musuh spawn random** (`scripts/enemy_spawner.gd` + `scenes/enemy.tscn`):
  tiga varian blob chibi — slime hijau, brute ungu besar berduri (HP
  tinggi), imp merah muda kecil-cepat — spawn di posisi acak
  jauh dari player, makin lama makin sering (interval 2,2 → 0,9 dtk,
  maks 6 → 18 musuh). Beam plasma memberi damage per detik saat tembakan
  mengenainya, nova memberi damage instan. Musuh yang menyentuh Pibi
  memberi damage (HP di HUD, kebal 0,7 dtk setelah kena) dan Pibi
  respawn di titik awal dengan HP penuh bila HP habis.

## Wave, musuh baru, EXP & Level-Up

- **WaveManager** (`scripts/wave_manager.gd`, anak `World` di main.tscn)
  menggantikan EnemySpawner lama. 10 `WaveEntry` (`resources/waves/*.tres`)
  selama 180 detik pertama — setelah itu timeline **di-loop otomatis**
  (endless; matikan via `loop_waves` di Inspector WaveManager),
  spawn 650–800px dari player (di luar layar),
  maks 150 musuh aktif, musuh >1100px di-wrap ke depan arah gerak player:
  RING 0–60s, CLUSTER Swarmer 25–90s, RING 50–130s, ENCIRCLE 95s,
  Charger mulai 60s, Shooter mulai 100s, finale RING/CLUSTER/Charger/
  Shooter 120–180s.
- **Performa**: separation musuh memakai cache daftar per physics frame
  (bukan `get_nodes_in_group` per musuh) + jarak kuadrat; titik-titik
  `_draw` musuh (blob/kaki/perut/tunas) dihitung sekali di `_ready`;
  ExpGem dianimasikan lewat rotasi node tanpa redraw per frame.
- **EnemySwarmer** — kecil HP2 speed96, untuk disapu Beam.
  **EnemyCharger** — dalam 250px berhenti 0,7 dtk berkedip merah dengan
  garis arah terkunci, lalu menerjang 460px/s. **EnemyShooter** — menjaga
  jarak ~320px, menembak peluru lambat tiap 2,5 dtk. Ketiganya turunan
  `EnemyPawn` (`scripts/enemy_*.gd`, scene `scenes/enemy_*.tscn` mewarisi
  `enemy.tscn`) dan menjatuhkan ExpGem seperti musuh lama.
- **EXP**: musuh mati menjatuhkan ExpGem (slime/imp 1, charger/shooter 2,
  brute 3). Gem bermagnet 120px ke player. Kurva level 5/9/13/17...
  (+4 per level) di `ExperienceManager` (anak Player); bar EXP + label
  LV ada di HUD atas.
- **Level-Up Draft**: saat EXP penuh game pause dan 3 kartu acak
  ditampilkan (`LevelUpUI`, process_mode WHEN_PAUSED). Pilih dengan
  klik, **1/2/3**, panah + Enter, atau gamepad (D-Pad + A).
  Pool 8 kartu di `resources/upgrades/*.tres` (damage/cooldown/charge
  beam, magnet EXP, damage spark/nova, radius field, heal). Pilih 1,
  efek diterapkan lewat modifier stat skill, game lanjut.
- **Fase 1 — Beam Paralel, warna beam, Nova Bergema**: kartu Beam Paralel
  (maks 2 stack; total 3 beam simetris ±28px, echo 60% damage dan audio
  dimute), 4 kartu warna beam eksklusif 1x per run (grup `beam_color`,
  +10% damage, mewarnai semua lapisan shader/echo), Nova Bergema
  (maks 2 stack; dentuman susulan 70% damage/50% knockback jeda 0,25 dtk
  yang ikut pause), Radius Nova ×1,25 (maks 2), Dentuman Nova ×1,3
  knockback (maks 2). Tanpa kartu, Beam & Nova tetap pada nilai dasarnya.

- **Voice Pibi** (`assets/audio/voice/`): clip khusus per event —
  `charge-beam.mp3` jadi loop charging menyambung (pitch naik selama
  charge), `saat lepas-charge.mp3` jadi loop teriakan sustained selama
  beam menyala, `saat-skill-nova.mp3` untuk nova, dan dash/hurt/death
  dipotong dari `audio [vocals].mp3`. Semua dinormalisasi + fade.
  Volume bisa diatur per node `Voice*` di `player.tscn`.
- **SFX** (`assets/audio/sfx/`, pack Kenney Sci-fi Sounds = CC0): dengung
  charge (`engineCircular`), blast laser (`laserLarge`), hum beam
  loop (`spaceEngineLow`), impact (`explosionCrunch`), dash whoosh
  (`forceField`), nova boom (`lowFrequency_explosion`), death slime
  (`slime`). Lisensi ada di `assets/audio/sfx/KENNEY_LICENSE.txt`.

## Status animasi per arah

Semua 8 arah sudah punya idle **dan** walk:

| Arah | Idle (`assets/spritesheets/…`) | Walk (`assets/spritesheets/animation/…`) |
|---|---|---|
| S | `1_S.png` ✅ | `walk-front-Sheet.png` ✅ |
| SW | `2_SW.png` ✅ | `kiri-bawah-Sheet.png` ✅ |
| W | `3_W.png` ✅ | `kiri-Sheet.png` ✅ |
| NW | `4_NW.png` ✅ | `kiri-atas-Sheet.png` ✅ |
| N | `5_N.png` ✅ | `back-walk-Sheet.png` ✅ |
| NE | `6_NE.png` ✅ | cerminan horizontal `kiri-atas-Sheet.png` ✅ |
| E | `7_E.png` ✅ | `kanan-Sheet.png` ✅ |
| SE | `8_SE.png` ✅ | `kanan-bawah-Sheet.png` ✅ |

Catatan: NE tidak punya sheet sendiri — walk-nya cerminan horizontal
per-frame dari NW (NE memang cerminan NW, dan idle `6_NE`/`4_NW` juga
berpasangan cermin). Kalau nanti kamu export sheet kanan-atas asli,
tinggal ganti sumbernya di `tools/normalize_sprites.py`.

## Shader pencahayaan

Ada enam shader di folder `shaders/`:

- `screen_lighting.gdshader` — efek layar penuh pada node `LightingQuad`
  (CanvasLayer `LightingFX`, di bawah HUD): saturasi & soft contrast,
  grading hangat di atas dan dingin di bawah, AO gradient dasar layar,
  berkas sinar matahari diagonal yang bergerak pelan, **bloom**
  (bright-pass blur cahaya menyebar), **chromatic aberration** tipis di
  tepi, vignette kurva halus, dan grain halus anti-banding.
- `character_lighting.gdshader` — pada AnimatedSprite2D player: gradasi
  atas hangat / bawah dingin, band cel-shading halus, dan **rim light**
  hangat di tepi sprite yang menghadap arah beam (uniform `light_dir`
  digerakkan `player.gd`).
- `plasma_beam.gdshader` — pada beam.tscn: inti putih + filament kedua
  yang berliku, pulse energi berjalan ke ujung, badan kuning, glow
  oranye bertongue api, percikan listrik, dan flare di kedua ujung.
- `glow_orb.gdshader` — orb energi di tangan selama charging.
- `charge_ring.gdshader` — cincin energi berputar mengelilingi orb saat charging.
- `impact_splat.gdshader` — ledakan splat di titik tabrak beam.

Atur kekuatannya lewat parameter ShaderMaterial di Inspector
(node `LightingQuad` di `main.tscn`, node `AnimatedSprite2D` di
`player.tscn`): `vignette_strength`, `saturation`, `vibrance_strength`,
`contrast_amount`, `bloom_strength`/`bloom_threshold`,
`sun_ray_strength` untuk layar; `top_brightness`, `bottom_shade` untuk
karakter. Untuk mematikan efek layar, set nilai-nilainya ke netral
(vignette 0, saturation 1, contrast 0, sun_ray 0) atau hapus materialnya.

## Kenapa ada folder `processed/`?

Asset asli tidak diubah. `tools/normalize_sprites.py` membuat salinan
ternormalisasi di `assets/spritesheets/processed/`, karena:

1. Idle asli 1024×1024, frame walk asli 416×416 (E/W: 832×832) — kalau
   dipakai langsung, karakter akan berubah ukuran saat berganti idle ↔ walk.
2. Posisi karakter antar-frame walk tidak persis di tengah sel (jitter).

Hasil normalisasi: setiap frame jadi sel 256×256, tinggi karakter 240px,
kaki di baseline sama (y=250), tengah horizontal di tengah sel.

Jalankan ulang setiap menambah/mengganti sheet sumber:

```bash
python tools/normalize_sprites.py
```

## Mengganti sheet walk (mis. NE dari cerminan menjadi sheet asli)

1. Export sheet baru 4 frame horizontal (4 frame sama besar sejajar;
   catat ukuran selnya, mis. 416 atau 832) ke
   `assets/spritesheets/animation/`, mis. `kanan-atas-Sheet.png`.
2. Di `tools/normalize_sprites.py`: tambahkan mappingnya ke `WALK_MAP`
   (`"kanan-atas-Sheet.png": "ne"`), hapus entri `"nw": "ne"` dari
   `MIRRORED_WALK`, dan bila ukuran sel bukan 416 tambahkan ke
   `WALK_CELL_OVERRIDES`. Jalankan scriptnya — hasilnya menimpa
   `processed/walk_ne.png`.
3. Animasi `walk_ne` sudah ada di `scenes/player.tscn`, jadi tidak perlu
   diubah apa-apa lagi. Tekan F5.

## Struktur file demo

```
scenes/main.tscn          arena, crate, dinding, HUD, player
scenes/player.tscn        sprite + 16 animasi, collision kaki, kamera, shadow
scripts/player.gd         gerak 8 arah, dash, HP, HUD, input dasar
scripts/skills/skill_manager.gd  host skill aktif (Player/SkillManager)
scripts/skills/base_skill.gd     basis skill: activate/upgrade/get_modified_stat
scripts/skills/skill_data.gd     data statis skill (Resource)
scripts/skills/beam_plasma.gd    Beam Plasma (root scenes/beam.tscn)
scripts/skills/nova_burst.gd     Nova Burst
scripts/skills/spark_volley.gd / photon_boomerang.gd / chibi_drone.gd /
scripts/skills/static_field.gd / dash_shockwave.gd / sky_smite.gd (+ sky_smite_strike.gd)
  6 skill draft terkunci (Lv1-5, hanya dari kartu Level-Up)
scripts/skills/energy_projectile.gd / photon_boomerang_projectile.gd
resources/skills/*.tres   data semua skill di atas
scripts/ground.gd         dekorasi di atas tiles (patch, bunga, semak)
scripts/enemy.gd          musuh blob 3 varian (kejar, kena hit, mati) + hook turunan
scripts/enemy_swarmer.gd / enemy_charger.gd / enemy_shooter.gd  3 tipe musuh baru
scripts/enemy_projectile.gd  peluru EnemyShooter
scripts/enemy_spawner.gd  spawner lama (tidak lagi terpasang di scene)
scripts/wave_manager.gd / wave_entry.gd  wave spawn berdasarkan waktu (0-180s)
scripts/exp_gem.gd        permata EXP magnetik dari musuh yang mati
scripts/experience_manager.gd / upgrade_data.gd / level_up_ui.gd  EXP, level & draft kartu
resources/waves/*.tres / resources/upgrades/*.tres  konfigurasi wave & kartu upgrade
scenes/enemy.tscn         badan musuh + collision + partikel spawn/mati
scenes/enemy_swarmer.tscn / enemy_charger.tscn / enemy_shooter.tscn  mewarisi enemy.tscn
scenes/exp_gem.tscn / level_up_ui.tscn  permata EXP & layar draft
asset-map/PNG/            ground tiles + props pack Top-Down Simple Summer
shaders/screen_lighting.gdshader   grading layar + vignette + sinar matahari
shaders/character_lighting.gdshader cahaya atas-bawah pada sprite player
shaders/plasma_beam.gdshader  beam plasma prosedural (inti, glow, arc, flare)
tools/normalize_sprites.py normalisasi asset -> processed/
assets/spritesheets/processed/  hasil normalisasi (16 file)
```

## Tweaking cepat

- Kecepatan jalan/lari: `WALK_SPEED` / `RUN_SPEED` di `scripts/player.gd`.
- Gamepad Xbox: deadzone analog di `JOY_DEADZONE`, tombol lari (RB/LB/RT) di
  `_is_gamepad_sprint_pressed()`. Aksi keyboard WASD/panah didaftarkan runtime
  oleh `_ensure_input_actions()` (editor menghapus InputMap tulisan tangan
  dari `project.godot`, jadi memang dipakai cara runtime ini).
- Kecepatan animasi walk: `speed` animasi `walk_*` di `scenes/player.tscn`
  (saat ini 8 frame/detik; mode lari otomatis ×1.35 lewat `speed_scale`).
- Beam plasma: ketebalan inti `core_width` & kekuatan glow `glow_strength`
  pada material di `scenes/beam.tscn`; panjang maksimum `MAX_LENGTH` (900),
  durasi semburan penuh 1,7 detik di `_begin_fire()`,
  waktu charge `CHARGE_TIME` (0,9 dtk), dan kekuatan penggelapan map di
  `scripts/skills/beam_plasma.gd` (`darkness_amount()`, diteruskan
  `SkillManager.get_darkness_amount()`) + uniform `charge_darkness` di
  `shaders/screen_lighting.gdshader`.
- Ukuran karakter di layar: `scale` pada node AnimatedSprite2D di
  `player.tscn` — kalau diganti, sesuaikan `SPRITE_BASE_Y` di `player.gd`
  supaya kaki tetap di origin (rumus: `-(250 - 128) × scale`).

# Pibi Cubi — Moonlight Survivors

A cute top-down survivors-like in Godot 4 — charge a plasma beam under shifting moonlight, collect EXP gems, and stack skill cards as waves close in.

Pibi Cubi adalah game arena *survivors-like* top-down 2D yang dibangun dengan **Godot 4.8** (renderer Compatibility, GDScript). Bertarunglah di malam hari saat gelombang musuh menutup dari segala arah: tahan tembakan untuk mengisi beam plasma, kumpulkan permata EXP yang berjatuhan, dan setiap naik level susun kartu upgrade untuk membangun gaya bertarungmu sendiri.

## Fitur utama

**Gameplay**

- Beam plasma yang di-charge — makin penuh charge-nya, makin kuat dan makin putih tembakannya; kartu warna bisa mengubah hue beam beserta spill cahayanya di layar
- Draft kartu saat naik level: Spark Volley, Chibi Drone, Photon Boomerang, Static Field, Dash Shockwave, Sky Smite, plus belasan peningkatan stat untuk beam/dash/nova
- Gelombang musuh endless dengan pola ring, cluster, dan encircle — musuh yang terlalu jauh di-wrap kembali ke depan arah gerak player
- Permata EXP magnetik yang meluncur ke player, dash dengan afterimage, dan kamera yang mengikuti arena

**Visual & shading malam**

- Grade malam biru bulan di shader layar penuh, dengan **kolam cahaya bulan dinamis** yang menempel di tanah dan bergeser pelan seperti awan yang lewat di depan bulan
- **God rays** diagonal dari atas-kiri dengan debu beterbangan di dalamnya
- **Rim light bulan** pada karakter dan props (pohon, semak, banner, barel, peti), terpisah rapi dari fake-GI post-grade beam/meteor/boomerang/dash yang tidak ikut teredam tint malam
- Props bioluminescent prosedural (jamur, kristal, bunga menyala, api unggun berlidah api animasi) + kunang-kunang, semuanya menyala menembus grade malam lewat HDR glow dan slot cahaya post-grade
- Bloom dua lapis (Environment glow + bright-pass layar) yang radiusnya konstan di semua ukuran window

## Kontrol

| Aksi | Input |
|---|---|
| Gerak | WASD / panah |
| Lari | Shift |
| Beam: tahan untuk charge, lepas untuk menembak | F / klik kiri (arah = kursor) |
| Dash | Space / klik kanan / B |
| Nova | E |
| Pause | Esc |
| Mode tanpa musuh (debug/showcase) | N |
| Mode kebal debug | K atau tombol HUD pojok kanan bawah |

Gamepad juga didukung untuk gerak, bidikan analog kanan, dan tombol-tombolnya.

## Cara menjalankan

1. Pasang **Godot 4.8** (build Compatibility).
2. Clone repo ini, lalu buka `project.godot` dari Godot.
3. Tekan **F5** (run main scene — game mulai dari main menu) atau **F6** untuk langsung ke `scenes/main.tscn`.
4. Pertama kali dibuka, Godot akan mengimpor seluruh aset (PNG/spritesheet/audio); tunggu sampai impor selesai sebelum bermain.

## Mode tanpa musuh & tuning manual

Untuk melihat-lihat efek malam tanpa gangguan musuh, tekan **N** saat bermain (musuh aktif dibersihkan, timeline wave berhenti; tekan lagi untuk melanjutkan). Bisa juga dari Inspector node `WaveManager` (**Spawning Enabled**), atau tambahkan argumen launch `--no-enemies`.

Beberapa parameter visual sengaja bisa diutak-atik dari Inspector tanpa menyentuh kode:

- Material `LightingQuad` di `main.tscn` — klik tombol resource materialnya, lalu cari `Night Ray Strength` (god rays) dan `Moonbreak Amount` (kolam cahaya bulan)
- Node `CampfireGlow` — `Flame Offset` menggeser posisi lidah api unggun dalam piksel dunia; bisa disetel hidup-hidup saat game berjalan dari editor
- Material rim bersama `ShaderMaterial_rim` — `Rim Strength` untuk semua props yang memakai rim bulan

## Struktur project

```
scenes/      main_menu, main (gameplay), player, musuh, UI draft/pause/game-over
scripts/     player, wave_manager, experience_manager, skills/ (8 skill + proyektilnya)
shaders/     screen_lighting (grade malam + fake GI), character_lighting (rim),
             glow_prop + rim_prop (props malam), xp_gem, beam & efek lainnya
resources/   data skill, kartu upgrade, dan definisi gelombang (25+ file .tres)
assets/      spritesheet karakter, audio SFX/musik, UI
asset-map/   asset pack Top-Down Simple Summer (tiles & props)
addons/      maneki-vfx (sistem efek beam plasma spec-driven)
vfx/         spesifikasi efek maneki untuk beam plasma per tier & tint kartu
```

Catatan pengembangan ada di [`README_DEMO.md`](README_DEMO.md).

## Kredit aset

- **Top-Down Simple Summer** oleh CraftPix — tiles & props; lihat `asset-map/license.txt`
- **Sci-Fi Sounds** oleh Kenney — sebagian SFX; lihat `assets/audio/sfx/KENNEY_LICENSE.txt`
- **maneki-vfx addon** oleh Pluh Inc. — lisensi MIT, lihat `addons/maneki_vfx/LICENSE`

Belum ada file `LICENSE` untuk kode gamenya sendiri; aset mengikuti lisensi masing-masing seperti di atas.

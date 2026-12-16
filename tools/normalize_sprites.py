# -*- coding: utf-8 -*-
"""
Normalisasi spritesheet karakter menjadi sel seragam untuk demo Godot.

Sumber (tidak diubah):
    assets/spritesheets/1_S.png .. 8_SE.png          (idle, 1 frame, 1024x1024)
    assets/spritesheets/animation/*-Sheet.png        (walk, 4 frame @416x416)

Hasil:
    assets/spritesheets/processed/idle_<arah>.png    (256x256, 1 frame)
    assets/spritesheets/processed/walk_<arah>.png    (1024x256, 4 frame @256)

Setiap frame di-crop ke bounding-box alpha, di-resize (premultiplied-alpha
agar RGB sampah di pixel transparan tidak bocor jadi halo) ke tinggi
karakter tetap, lalu ditempel dengan kaki di baseline yang sama dan
tengah horizontal di tengah sel. Tujuannya: idle <-> walk tidak
"lompat" ukuran/posisi, dan jitter antar-frame walk hilang.

Jalankan ulang setelah menambah/mengganti sheet sumber:
    python tools/normalize_sprites.py
"""

import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_IDLE = os.path.join(ROOT, "assets", "spritesheets")
SRC_WALK = os.path.join(SRC_IDLE, "animation")
OUT = os.path.join(SRC_IDLE, "processed")

CELL = 256          # ukuran sel output (px)
CHAR_H = 240        # tinggi karakter di dalam sel (px)
FEET_Y = 250        # baseline kaki di dalam sel (px)
CENTER_X = CELL // 2

# nama file sumber -> label arah (S=bawah/depan di layar, dst.)
IDLE_MAP = {
    "1_S.png": "s",
    "2_SW.png": "sw",
    "3_W.png": "w",
    "4_NW.png": "nw",
    "5_N.png": "n",
    "6_NE.png": "ne",
    "7_E.png": "e",
    "8_SE.png": "se",
}

# sheet walk yang tersedia -> label arah.
WALK_MAP = {
    "walk-front-Sheet.png": "s",
    "back-walk-Sheet.png": "n",
    "kiri-bawah-Sheet.png": "sw",
    "kanan-bawah-Sheet.png": "se",
    "kiri-atas-Sheet.png": "nw",
    "kanan-Sheet.png": "e",
    "kiri-Sheet.png": "w",
}

# Ukuran sel sumber per sheet bila berbeda dari default 416: sheet E/W
# diexport pada resolusi 2x, yaitu sel 832x832 (total 3328x832).
WALK_CELL_OVERRIDES = {
    "kanan-Sheet.png": 832,
    "kiri-Sheet.png": 832,
}

# Arah hasil cerminan horizontal per-frame dari sheet lain (label tujuan
# adalah label sumber): NE adalah cerminan NW (vektor x dibalik), dan
# idle 6_NE memang cerminan dari 4_NW. Frame dicerminkan satu-satu supaya
# urutan langkah animasi tidak terbalik.
MIRRORED_WALK = {
    "nw": "ne",
}

WALK_COLS = 4
WALK_CELL_SRC = 416


def resize_premultiplied(img: Image.Image, new_w: int, new_h: int) -> Image.Image:
    """Resize RGBA dengan premultiplied alpha (anti halo dari RGB transparan)."""
    arr = np.asarray(img.convert("RGBA")).astype(np.float32) / 255.0
    alpha = arr[..., 3]
    premult = arr[..., :3] * alpha[..., None]

    channels = []
    for c in range(3):
        ch = Image.fromarray(premult[..., c].astype(np.float32), mode="F")
        channels.append(ch.resize((new_w, new_h), Image.LANCZOS))
    ach = Image.fromarray(alpha.astype(np.float32), mode="F").resize(
        (new_w, new_h), Image.LANCZOS
    )

    out = np.zeros((new_h, new_w, 4), dtype=np.float32)
    a = np.clip(np.asarray(ach), 0.0, 1.0)
    out[..., 3] = a
    safe = np.where(a > 0.003, a, 1.0)
    for c in range(3):
        out[..., c] = np.clip(np.asarray(channels[c]) / safe, 0.0, 1.0)
    out[..., :3] = np.where((a > 0.003)[..., None], out[..., :3], 0.0)
    return Image.fromarray((out * 255.0 + 0.5).clip(0, 255).astype(np.uint8), "RGBA")


def place_frame(frame: Image.Image) -> Image.Image:
    """Crop ke bbox alpha -> resize tinggi CHAR_H -> tempel bottom-center di sel."""
    bbox = frame.convert("RGBA").getchannel("A").getbbox()
    if bbox is None:
        raise ValueError("frame kosong (tidak ada pixel opaque)")
    cropped = frame.convert("RGBA").crop(bbox)
    scale = CHAR_H / cropped.height
    new_w = max(1, round(cropped.width * scale))
    resized = resize_premultiplied(cropped, new_w, CHAR_H)

    cell = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    x = CENTER_X - new_w // 2
    y = FEET_Y - CHAR_H
    cell.alpha_composite(resized, (x, y))
    return cell


def main() -> None:
    os.makedirs(OUT, exist_ok=True)

    for src_name, label in IDLE_MAP.items():
        src = os.path.join(SRC_IDLE, src_name)
        cell = place_frame(Image.open(src))
        dst = os.path.join(OUT, f"idle_{label}.png")
        cell.save(dst)
        print(f"idle_{label}.png  <- {src_name}")

    walk_sheets = {}
    for src_name, label in WALK_MAP.items():
        src = os.path.join(SRC_WALK, src_name)
        sheet_src = Image.open(src).convert("RGBA")
        cell_src = WALK_CELL_OVERRIDES.get(src_name, WALK_CELL_SRC)
        if sheet_src.size != (cell_src * WALK_COLS, cell_src):
            raise ValueError(
                f"{src_name}: ukuran {sheet_src.size} tidak sesuai 4 frame @{cell_src}px"
            )
        sheet = Image.new("RGBA", (CELL * WALK_COLS, CELL), (0, 0, 0, 0))
        for i in range(WALK_COLS):
            frame = sheet_src.crop(
                (i * cell_src, 0, (i + 1) * cell_src, cell_src)
            )
            sheet.alpha_composite(place_frame(frame), (i * CELL, 0))
        walk_sheets[label] = sheet
        dst = os.path.join(OUT, f"walk_{label}.png")
        sheet.save(dst)
        print(f"walk_{label}.png  <- {src_name} (4 frame)")

    for src_label, dst_label in MIRRORED_WALK.items():
        src_sheet = walk_sheets[src_label]
        mirrored = Image.new("RGBA", (CELL * WALK_COLS, CELL), (0, 0, 0, 0))
        for i in range(WALK_COLS):
            frame = src_sheet.crop(
                (i * CELL, 0, (i + 1) * CELL, CELL)
            ).transpose(Image.FLIP_LEFT_RIGHT)
            mirrored.alpha_composite(frame, (i * CELL, 0))
        dst = os.path.join(OUT, f"walk_{dst_label}.png")
        mirrored.save(dst)
        print(f"walk_{dst_label}.png  <- cermin horizontal per-frame dari walk_{src_label}.png")

    print(f"Selesai. Output di: {OUT}")


if __name__ == "__main__":
    main()

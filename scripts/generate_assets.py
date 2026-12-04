#!/usr/bin/env python3
"""Generates PulseBar macOS .icns app icon and README hero banner."""
import os
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
ASSETS.mkdir(exist_ok=True)


def draw_icon(size: int) -> Image.Image:
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Rounded macOS squircle background with deep slate-blue gradient
    pad = int(size * 0.08)
    r = int(size * 0.22)
    for y in range(pad, size - pad):
        t = (y - pad) / max(1, (size - 2 * pad))
        c = (
            int(15 + 14 * t),
            int(23 + 28 * t),
            int(42 + 46 * t),
            255,
        )
        d.line([(pad, y), (size - pad, y)], fill=c)

    # Mask into rounded rectangle
    mask = Image.new("L", (size, size), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([pad, pad, size - pad, size - pad], radius=r, fill=255)
    img.putalpha(mask)

    d = ImageDraw.Draw(img)
    # Subtle inner border
    d.rounded_rectangle(
        [pad + 2, pad + 2, size - pad - 2, size - pad - 2],
        radius=max(1, r - 2),
        outline=(56, 189, 248, 90),
        width=max(2, size // 128),
    )

    # Crisp ECG / pulse waveform in cyan-emerald
    pts = [
        (0.18, 0.54),
        (0.32, 0.54),
        (0.39, 0.36),
        (0.47, 0.72),
        (0.56, 0.24),
        (0.65, 0.64),
        (0.71, 0.54),
        (0.82, 0.54),
    ]
    scaled = [(int(x * size), int(y * size)) for x, y in pts]
    lw = max(3, int(size * 0.055))
    d.line(scaled, fill=(56, 189, 248, 255), width=lw, joint="curve")

    # Glowing peak dot
    px, py = scaled[4]
    dot_r = max(3, int(size * 0.042))
    d.ellipse([px - dot_r, py - dot_r, px + dot_r, py + dot_r], fill=(52, 211, 153, 255))
    return img


def build_icns():
    iconset = ASSETS / "PulseBar.iconset"
    iconset.mkdir(exist_ok=True)
    for sz in [16, 32, 64, 128, 256, 512]:
        draw_icon(sz).save(iconset / f"icon_{sz}x{sz}.png")
        draw_icon(sz * 2).save(iconset / f"icon_{sz}x{sz}@2x.png")
    subprocess.run(
        ["iconutil", "-c", "icns", str(iconset), "-o", str(ASSETS / "PulseBar.icns")],
        check=True,
    )
    subprocess.run(["rm", "-rf", str(iconset)], check=True)


def build_hero():
    W, H = 1280, 640
    img = Image.new("RGB", (W, H), (11, 15, 25))
    d = ImageDraw.Draw(img)

    # Subtle background gradient
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=(int(11 + 8 * t), int(15 + 12 * t), int(25 + 22 * t)))

    def load_font(size, bold=False):
        candidates = [
            "/System/Library/Fonts/SFNS.ttf",
            "/System/Library/Fonts/Supplemental/Arial Bold.ttf" if bold else "/System/Library/Fonts/Supplemental/Arial.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
        for p in candidates:
            if os.path.exists(p):
                try:
                    return ImageFont.truetype(p, size)
                except Exception:
                    pass
        return ImageFont.load_default()

    f_title = load_font(62, bold=True)
    f_sub = load_font(24)
    f_pill = load_font(18, bold=True)
    f_card = load_font(20, bold=True)
    f_small = load_font(16)

    # Left side: icon + title + pitch
    icon = draw_icon(96)
    img.paste(icon, (80, 120), icon)
    d.text((196, 128), "PulseBar", fill=(248, 250, 252), font=f_title)
    d.text((84, 240), "Ultra-lightweight macOS menu bar cockpit for developers.", fill=(148, 163, 184), font=f_sub)
    d.text((84, 276), "System vitals · Keep Awake · Dev Port Killer · Host Probe", fill=(56, 189, 248), font=f_sub)

    pills = ["Native Swift", "Zero Dependencies", "< 20 MB RAM", "0.0% Idle CPU", "TR / EN"]
    px = 84
    for p in pills:
        tw = int(d.textlength(p, font=f_pill))
        d.rounded_rectangle([px, 345, px + tw + 28, 385], radius=18, fill=(24, 34, 54), outline=(56, 189, 248), width=1)
        d.text((px + 14, 355), p, fill=(224, 242, 254), font=f_pill)
        px += tw + 40

    # Right side: stylized popover preview card
    cx, cy, cw, ch = 820, 75, 380, 490
    d.rounded_rectangle([cx, cy, cx + cw, cy + ch], radius=22, fill=(20, 27, 45), outline=(51, 65, 85), width=2)
    d.text((cx + 24, cy + 20), "PulseBar   ● Cool", fill=(241, 245, 249), font=f_card)

    # 2x2 Bento boxes
    boxes = [
        ("CPU", "12%", (56, 189, 248), 0.24),
        ("RAM", "8.4G", (168, 85, 247), 0.52),
        ("Battery", "94%", (52, 211, 153), 0.94),
        ("Disk Free", "218G", (45, 212, 191), 0.56),
    ]
    for i, (label, val, col, prog) in enumerate(boxes):
        bx = cx + 22 + (i % 2) * 172
        by = cy + 72 + (i // 2) * 102
        d.rounded_rectangle([bx, by, bx + 160, by + 88], radius=14, fill=(30, 41, 59))
        d.text((bx + 14, by + 12), label, fill=(148, 163, 184), font=f_small)
        d.text((bx + 14, by + 34), val, fill=(248, 250, 252), font=f_card)
        d.rounded_rectangle([bx + 14, by + 68, bx + 146, by + 76], radius=4, fill=(51, 65, 85))
        d.rounded_rectangle([bx + 14, by + 68, bx + 14 + int(132 * prog), by + 76], radius=4, fill=col)

    # Keep Awake box
    ay = cy + 286
    d.rounded_rectangle([cx + 22, ay, cx + cw - 22, ay + 74], radius=14, fill=(30, 41, 59))
    d.text((cx + 38, ay + 14), "⚡ Keep Awake · Active (1h)", fill=(251, 146, 60), font=f_small)
    d.text((cx + 38, ay + 42), "∞    30m    [1h]    2h    4h", fill=(203, 213, 225), font=f_small)

    # Ports box
    py_box = cy + 374
    d.rounded_rectangle([cx + 22, py_box, cx + cw - 22, py_box + 96], radius=14, fill=(30, 41, 59))
    d.text((cx + 38, py_box + 12), ":3000   node (Next.js)          ✕", fill=(56, 189, 248), font=f_small)
    d.text((cx + 38, py_box + 40), ":5173   vite (Frontend)         ✕", fill=(56, 189, 248), font=f_small)
    d.text((cx + 38, py_box + 68), ":8080   go (API Server)         ✕", fill=(56, 189, 248), font=f_small)

    img.save(ASSETS / "hero.png")


if __name__ == "__main__":
    build_icns()
    build_hero()
    print("Generated PulseBar.icns and hero.png")

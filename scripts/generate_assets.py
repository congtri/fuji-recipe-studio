#!/usr/bin/env python3
"""Generates the asset catalog, app icon, sample landscape images and bundled
library seed for Fuji Recipe Studio. Everything is created from scratch so the
project ships no third-party images or fonts."""
from pathlib import Path
import json
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "FujiRecipeStudio" / "Resources"
ASSETS = RES / "Assets.xcassets"
SAMPLES = RES / "SampleImages"

for d in (ASSETS, SAMPLES):
    d.mkdir(parents=True, exist_ok=True)


def write_json(path: Path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


# ---------------------------------------------------------------------------
# Colors
# ---------------------------------------------------------------------------
COLORS = {
    "bg.app": "F3F4F6",
    "bg.panel": "FFFFFF",
    "bg.panelFooter": "FAFBFC",
    "bg.sidebar": "202329",
    "bg.sidebarSelected": "343941",
    "bg.sidebarHover": "2A2E35",
    "line": "E5E7EB",
    "line.soft": "F0F1F3",
    "text.primary": "20242B",
    "text.secondary": "7B8492",
    "text.tertiary": "A0A6AF",
    "accent": "C65B3E",
    "accent.soft": "F9ECE7",
    "accent.border": "E8B5A5",
    "success": "25845D",
    "success.bg": "F0FAF5",
    "success.border": "CDE9DC",
    "dot.connected": "40BD83",
    "control.bg": "FBFCFD",
    "dark.button": "272C33",
    "wb.frame": "171B21",
    "wb.frameBorder": "D9DDE3",
    "sidebar.text": "E8EAF0",
    "sidebar.secondary": "9DA4B0",
    "sidebar.section": "858D9A",
    "sidebar.iconSelected": "F08A6D",
    "sidebar.note": "6F7786",
    "selected.ring": "F8E5DE",
    "underline": "C3C9D2",
    "button.bordered.text": "3B414A",
    "danger": "D14343",
    "warning": "B7791F",
}

write_json(ASSETS / "Contents.json", {"info": {"author": "xcode", "version": 1}})

for name, hex_color in COLORS.items():
    r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4))
    color_dir = ASSETS / f"{name}.colorset"
    color_dir.mkdir(exist_ok=True)
    comps = {
        "alpha": "1.000",
        "red": f"{r:.3f}",
        "green": f"{g:.3f}",
        "blue": f"{b:.3f}",
    }
    contents = {
        "colors": [
            {
                "idiom": "universal",
                "color": {"color-space": "srgb", "components": comps},
            }
        ],
        "info": {"author": "xcode", "version": 1},
    }
    write_json(color_dir / "Contents.json", contents)


# ---------------------------------------------------------------------------
# App icon
# ---------------------------------------------------------------------------
def make_icon_master() -> Image.Image:
    S = 1024
    scale = 4
    W = S * scale
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    # macOS-style inset rounded square.
    margin = 88 * scale
    rect = (margin, margin, W - margin, W - margin)
    radius = 200 * scale

    # Soft drop shadow.
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((rect[0], rect[1] + 18 * scale, rect[2], rect[3] + 18 * scale), radius=radius, fill=(20, 12, 8, 105))
    shadow = shadow.filter(ImageFilter.GaussianBlur(22 * scale))
    canvas.alpha_composite(shadow)

    # Accent gradient body.
    body = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    bd = ImageDraw.Draw(body)
    bd.rounded_rectangle(rect, radius=radius, fill=(198, 91, 62, 255))
    top = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    td = ImageDraw.Draw(top)
    td.rounded_rectangle(rect, radius=radius, fill=(230, 126, 92, 255))
    mask = Image.new("L", (W, W), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle(rect, radius=radius, fill=255)
    grad = Image.new("L", (W, W), 0)
    gd = ImageDraw.Draw(grad)
    for y in range(W):
        v = int(120 * (1 - y / W) ** 1.6)
        gd.line([(0, y), (W, y)], fill=v)
    body = Image.composite(top, body, Image.composite(grad, Image.new("L", (W, W), 0), mask))
    bd = ImageDraw.Draw(body)
    # Re-apply rounded alpha boundary.
    body.putalpha(mask)

    # Inner highlight edge.
    hl = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hl)
    hd.rounded_rectangle((rect[0] + 3 * scale, rect[1] + 3 * scale, rect[2] - 3 * scale, rect[3] - 3 * scale),
                         radius=radius - 3 * scale, outline=(255, 255, 255, 38), width=5 * scale)
    body.alpha_composite(hl)
    canvas.alpha_composite(body)

    # Simple white line camera mark: rounded body, top viewfinder hump,
    # circular lens and a small flash dot.
    def sc(v):
        return v * scale

    camera_mask = Image.new("L", (W, W), 0)
    md = ImageDraw.Draw(camera_mask)
    line_width = int(sc(38))

    # Body and top hump outlines.
    md.rounded_rectangle(
        (sc(236), sc(354), sc(788), sc(730)),
        radius=int(sc(62)),
        outline=255,
        width=line_width,
    )
    md.rounded_rectangle(
        (sc(346), sc(272), sc(550), sc(430)),
        radius=int(sc(30)),
        outline=255,
        width=line_width,
    )
    # Open the hump into the body: remove the body top edge and hump bottom
    # edge between the hump side walls.
    md.rectangle(
        (sc(384), sc(354), sc(512), sc(430)),
        fill=0,
    )

    # Lens ring and small flash dot.
    md.ellipse(
        (sc(404), sc(432), sc(620), sc(648)),
        outline=255,
        width=line_width,
    )
    md.ellipse(
        (sc(686), sc(412), sc(722), sc(448)),
        fill=255,
    )

    # Subtle shadow under the line work, then the warm white stroke.
    shadow_mask = Image.new("L", (W, W), 0)
    shadow_mask.paste(camera_mask, (0, int(sc(12))))
    shadow_mask = shadow_mask.filter(ImageFilter.GaussianBlur(sc(10)))
    shadow_layer = Image.new("RGBA", (W, W), (40, 15, 8, 0))
    shadow_layer.putalpha(shadow_mask.point(lambda a: int(a * 0.26)))
    canvas.alpha_composite(shadow_layer)

    line_layer = Image.new("RGBA", (W, W), (255, 250, 246, 0))
    line_layer.putalpha(camera_mask)
    canvas.alpha_composite(line_layer)

    return canvas.resize((S, S), Image.LANCZOS)


icon_dir = ASSETS / "AppIcon.appiconset"
icon_dir.mkdir(exist_ok=True)
master = make_icon_master()

icon_specs = [
    (16, "icon_16.png", "16x16", "1x"),
    (32, "icon_32.png", "16x16", "2x"),
    (32, "icon_32.png", "32x32", "1x"),
    (64, "icon_64.png", "32x32", "2x"),
    (128, "icon_128.png", "128x128", "1x"),
    (256, "icon_256.png", "128x128", "2x"),
    (256, "icon_256.png", "256x256", "1x"),
    (512, "icon_512.png", "256x256", "2x"),
    (512, "icon_512.png", "512x512", "1x"),
    (1024, "icon_1024.png", "512x512", "2x"),
]
rendered = {}
for px, filename, size, scale in icon_specs:
    if filename not in rendered:
        rendered[filename] = master.resize((px, px), Image.LANCZOS)
        rendered[filename].save(icon_dir / filename)
images = []
for px, filename, size, scale in icon_specs:
    images.append({"filename": filename, "idiom": "mac", "scale": scale, "size": size})
write_json(icon_dir / "Contents.json", {"images": images, "info": {"author": "xcode", "version": 1}})


# ---------------------------------------------------------------------------
# Sample landscape images (generated, license-free)
# ---------------------------------------------------------------------------
W, H = 1600, 1000
rng = np.random.default_rng(20261227)


def hex_rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float64)


def smooth_noise_1d(n, seed, octaves=5, base_freq=1.5):
    r = np.random.default_rng(seed)
    x = np.linspace(0, 1, n)
    out = np.zeros(n)
    amp = 1.0
    freq = base_freq
    total = 0.0
    for _ in range(octaves):
        phase = r.uniform(0, math.tau)
        out += amp * np.sin(x * math.tau * freq + phase)
        total += amp
        amp *= 0.52
        freq *= 2.05
    return out / total


def blurred_strings(draw_fn, blur=30):
    return draw_fn


def save_image(arr, name, grain=2.0):
    arr = np.clip(arr, 0, 255)
    img = Image.fromarray(arr.astype(np.uint8), "RGB")
    if grain > 0:
        noise = rng.normal(0, grain, (H, W, 1))
        arr2 = np.clip(np.asarray(img, dtype=np.float64) + noise, 0, 255).astype(np.uint8)
        img = Image.fromarray(arr2, "RGB")
    img.save(SAMPLES / name, quality=90, subsampling=1, optimize=True)


def vgradient(stops):
    """stops: list of (pos, hexcolor) sorted by pos; returns HxWx3 array."""
    ys = np.linspace(0, 1, H)
    out = np.zeros((H, 3))
    for i in range(len(stops) - 1):
        p0, c0 = stops[i]
        p1, c1 = stops[i + 1]
        c0 = hex_rgb(c0) if isinstance(c0, str) else np.array(c0)
        c1 = hex_rgb(c1) if isinstance(c1, str) else np.array(c1)
        m = (ys >= p0) & (ys <= p1)
        t = ((ys[m] - p0) / max(1e-6, p1 - p0))[:, None]
        out[m] = c0[None, :] * (1 - t) + c1[None, :] * t
    out[ys < stops[0][0]] = hex_rgb(stops[0][1]) if isinstance(stops[0][1], str) else stops[0][1]
    out[ys > stops[-1][0]] = hex_rgb(stops[-1][1]) if isinstance(stops[-1][1], str) else stops[-1][1]
    return np.repeat(out[:, None, :], W, axis=1)


def blend_layer(base, layer_rgb, alpha_mask):
    a = alpha_mask[..., None]
    return base * (1 - a) + layer_rgb * a


def ridge_mask(ridge_y_px, softness=1.5):
    """1 below the ridge line, 0 above; ridge_y_px is array of length W."""
    yy = np.arange(H)[:, None]
    return np.clip((yy - ridge_y_px[None, :]) / softness + 0.5, 0, 1)


def add_sun(img, cx, cy, radius, color, strength=1.0):
    yy, xx = np.mgrid[0:H, 0:W]
    d2 = ((xx - cx * W) ** 2 + (yy - cy * H) ** 2) / (radius * W) ** 2
    glow = np.exp(-d2 * 2.6) * strength
    c = hex_rgb(color)
    return img + glow[..., None] * c[None, None, :]


def add_pine(draw, x, base_y, height, color, width_ratio=0.34):
    w = height * width_ratio
    tiers = 6
    for i in range(tiers):
        t0 = i / tiers
        t1 = (i + 1.3) / tiers
        y_top = base_y - height * (1 - t0 * 0.86)
        y_bot = base_y - height * (1 - t1 * 0.86)
        half = (w / 2) * (0.28 + 0.72 * (i + 1) / tiers)
        draw.polygon([(x, y_top), (x - half, y_bot), (x + half, y_bot)], fill=color)
    draw.rectangle([x - height * 0.025, base_y - height * 0.18, x + height * 0.025, base_y], fill=color)


def image_alpine_dawn():
    base = vgradient([(0.0, "3F586B"), (0.22, "6F8793"), (0.40, "C8B3A4"), (0.52, "F3CDA8"), (0.62, "F7DDB8"), (1.0, "4C6A63")])
    # Sun glow.
    base = add_sun(base, 0.67, 0.42, 0.24, "FFE0AE", 0.75)
    base = add_sun(base, 0.67, 0.42, 0.06, "FFF4DA", 0.9)

    colors = []
    # Far ridge
    for seed, amp, basey, col, haze in [
        (11, 0.060, 0.43, "7B8C94", 0.55),
        (23, 0.085, 0.47, "5C7275", 0.32),
        (37, 0.075, 0.51, "405A55", 0.12),
        (53, 0.060, 0.56, "2D4741", 0.0),
    ]:
        n = smooth_noise_1d(W, seed, octaves=5, base_freq=1.3)
        ridge = (basey + amp * n) * H
        mask = ridge_mask(ridge, softness=1.6)
        c = hex_rgb(col)
        layer = np.ones((H, W, 3)) * c[None, None, :]
        # soften edges + atmospheric gradient
        img_layer = Image.fromarray(np.uint8(np.clip(layer, 0, 255)))
        img_layer = img_layer.filter(ImageFilter.GaussianBlur(0.7))
        layer = np.asarray(img_layer, dtype=np.float64)
        # subtle vertical light on ridge
        yy = np.linspace(0, 1, H)[:, None, None]
        layer = layer * (0.94 + 0.10 * (1 - yy))
        base = blend_layer(base, layer, mask)
        # warm rim light on the ridge crest facing the sun
        rim = np.clip(1 - np.abs(np.arange(H)[:, None] - ridge[None, :]) / 3.0, 0, 1)
        rim[:, :] *= np.clip((np.arange(W)[None, :] / W - 0.25) / 0.55, 0.15, 1.0)
        base += rim[..., None] * hex_rgb("F6D2A2")[None, None, :] * (0.20 + 0.18 * haze)

    horizon = int(0.605 * H)
    # Lake: reflect sky.
    lake_h = H - horizon
    sky_rows = base[max(0, horizon - lake_h):horizon][::-1].copy()
    if sky_rows.shape[0] < lake_h:
        pad = np.repeat(sky_rows[-1:], lake_h - sky_rows.shape[0], axis=0)
        sky_rows = np.concatenate([pad, sky_rows], axis=0)
    lake = np.ones((H, W, 3)) * hex_rgb("4C6A63")[None, None, :]
    lake[horizon:] = sky_rows[:lake_h] * np.array([0.82, 0.92, 0.96])[None, None, :]
    # darken edges of lake, add ripples
    yy = np.arange(H)[:, None]
    xx = np.arange(W)[None, :]
    ripple = (np.sin(yy * 0.20 + np.sin(xx * 0.012) * 2.0) * 0.5 + 0.5) * 10
    lake = lake + (ripple - 5)[..., None] * np.array([0.5, 0.7, 0.8])[None, None, :]
    # Sun reflection path.
    sun_x = 0.67 * W
    path = np.exp(-((xx - sun_x - np.sin(yy * 0.06) * 14) ** 2) / (2 * (60 + (yy - horizon) * 0.35) ** 2))
    path *= (yy >= horizon) * np.exp(-(yy - horizon) / 260.0)
    lake += path[..., None] * hex_rgb("FFD9A6")[None, None, :] * 0.45
    lake_mask = (yy >= horizon).astype(np.float64) * np.ones((1, W))
    # Blend lake with a soft shoreline
    shore = np.clip((yy - horizon) / 3.0, 0, 1) * np.ones((1, W))
    base = blend_layer(base, lake, shore)

    # Foreground bank with pine silhouettes.
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(fg)
    n = smooth_noise_1d(W, 91, octaves=4, base_freq=1.1)
    bank = (0.885 + 0.035 * n) * H
    pts = [(0, H)] + [(x, float(bank[x])) for x in range(0, W, 8)] + [(W, H)]
    d.polygon(pts, fill=(27, 42, 38, 255))
    for (fx, fh, fw) in [(0.06, 0.24, 0.075), (0.12, 0.33, 0.08), (0.185, 0.22, 0.06), (0.88, 0.27, 0.075), (0.94, 0.35, 0.085), (0.985, 0.22, 0.06)]:
        add_pine(d, fx * W, bank[int(fx * (W - 1))] + 12, fh * H, (22, 36, 33, 255), width_ratio=fw * 4)
    fg = fg.filter(ImageFilter.GaussianBlur(0.8))
    fg_arr = np.asarray(fg, dtype=np.float64)
    a = fg_arr[..., 3:4] / 255.0
    base = base * (1 - a) + fg_arr[..., :3] * a

    # Soft vignette
    yy, xx = np.mgrid[0:H, 0:W]
    v = 1 - 0.18 * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    base *= v[..., None]
    save_image(base, "sample_01.jpg", grain=1.8)


def image_coastal_cliffs():
    base = vgradient([(0.0, "4F6F82"), (0.22, "7E9AA8"), (0.42, "D8B8A3"), (0.53, "F5D3AE"), (0.56, "EBC49F"), (0.60, "3F6B76"), (0.82, "2D5360"), (1.0, "1E3A44")])
    base = add_sun(base, 0.32, 0.40, 0.20, "FFE2B7", 0.55)
    base = add_sun(base, 0.32, 0.40, 0.045, "FFF6E2", 0.85)

    yy, xx = np.mgrid[0:H, 0:W]
    sea_top = 0.555 * H

    # Soft cloud bands.
    cloud = np.zeros((H, W))
    for cy, cx, sy, sx, amp in [(0.17, 0.2, 0.025, 0.18, 0.7), (0.24, 0.72, 0.03, 0.22, 0.6), (0.34, 0.5, 0.02, 0.25, 0.5), (0.12, 0.85, 0.025, 0.15, 0.5)]:
        cloud += amp * np.exp(-(((yy / H - cy) / sy) ** 2) - (((xx / W - cx) / sx) ** 2))
    base = base + cloud[..., None] * hex_rgb("FFE7D1")[None, None, :] * 0.20

    # Sea shading and shimmer.
    sea_depth = np.clip((yy - sea_top) / (H - sea_top), 0, 1)
    shimmer = np.zeros((H, W))
    for _ in range(70):
        cy = sea_top + rng.uniform(0.02, 0.40) * H
        cx = rng.uniform(0, 1) * W
        lx = rng.uniform(30, 180)
        ly = rng.uniform(1.0, 3.0)
        shimmer += np.exp(-(((yy - cy) / ly) ** 2) - (((xx - cx) / lx) ** 2)) * rng.uniform(0.15, 0.5)
    base += shimmer[..., None] * hex_rgb("F7E3C8")[None, None, :] * 0.22
    # sun reflection column
    col = np.exp(-((xx - 0.32 * W) ** 2) / (2 * (50 + sea_depth * 180) ** 2)) * (yy >= sea_top) * np.exp(-sea_depth * 2.2)
    base += col[..., None] * hex_rgb("FFE4C0")[None, None, :] * 0.38

    # Distant headlands on the right.
    for seed, basey, amp, col in [(7, 0.545, 0.02, "7C8F99"), (13, 0.565, 0.03, "526C76")]:
        n = smooth_noise_1d(W, seed, octaves=4, base_freq=1.0)
        ridge = (basey + amp * n) * H
        # only on right 45%
        mask = ridge_mask(ridge, 1.4)
        mask *= np.clip((np.arange(W)[None, :] / W - 0.52) / 0.15, 0, 1)
        layer = np.ones((H, W, 3)) * hex_rgb(col)[None, None, :]
        base = blend_layer(base, layer, mask)

    # Main cliff from the left.
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(fg)
    n = smooth_noise_1d(W, 29, octaves=5, base_freq=1.4)
    cliff_top = []
    for x in range(W):
        t = x / W
        if t < 0.52:
            y = 0.36 + 0.02 * n[x] + t * 0.50 + 0.05 * math.sin(t * 14)
        else:
            y = 1.2
        cliff_top.append(y)
    # Left cliff polygon.
    left_pts = [(0, 0)]
    for x in range(0, int(0.55 * W), 6):
        left_pts.append((x, cliff_top[x] * H))
    left_pts += [(int(0.55 * W), H), (0, H)]
    d.polygon(left_pts, fill=(52, 66, 60, 255))
    # Lit top edge.
    for x in range(0, int(0.52 * W), 4):
        y = cliff_top[x] * H
        if y < H:
            d.ellipse((x - 6, y - 5, x + 8, y + 9), fill=(146, 142, 104, 255))
    # Green patches.
    for _ in range(55):
        gx = rng.uniform(0.0, 0.46) * W
        gy = cliff_top[int(gx)] * H + rng.uniform(20, 260)
        if gy < H:
            rx = rng.uniform(25, 100)
            ry = rng.uniform(10, 35)
            col = (int(rng.integers(54, 84)), int(rng.integers(78, 102)), int(rng.integers(64, 80)), 130)
            d.ellipse((gx - rx, gy - ry, gx + rx, gy + ry), fill=col)
    fg = fg.filter(ImageFilter.GaussianBlur(1.2))
    arr = np.asarray(fg, dtype=np.float64)
    a = arr[..., 3:4] / 255.0
    base = base * (1 - a) + arr[..., :3] * a

    # Foam lines at cliff base.
    foam = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fd = ImageDraw.Draw(foam)
    for k in range(4):
        pts = []
        for x in range(int(0.05 * W), int(0.56 * W), 12):
            y = (0.73 + k * 0.035) * H + 14 * math.sin(x * 0.02 + k * 1.7) + rng.uniform(-2, 2)
            pts.append((x + k * 25, y))
        fd.line(pts, fill=(240, 240, 230, 150 - k * 22), width=5 - k)
    foam = foam.filter(ImageFilter.GaussianBlur(2.0))
    arr = np.asarray(foam, dtype=np.float64)
    a = arr[..., 3:4] / 255.0
    base = base * (1 - a) + arr[..., :3] * a

    # A few birds.
    bird = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bird)
    for bx, by, s in [(0.60, 0.28, 9), (0.65, 0.24, 7), (0.70, 0.30, 6), (0.55, 0.20, 5)]:
        x, y = bx * W, by * H
        bd.arc((x - s, y - s * 0.5, x, y + s * 0.5), 200, 340, fill=(45, 52, 56, 180), width=2)
        bd.arc((x, y - s * 0.5, x + s, y + s * 0.5), 200, 340, fill=(45, 52, 56, 180), width=2)
    arr = np.asarray(bird, dtype=np.float64)
    a = arr[..., 3:4] / 255.0
    base = base * (1 - a) + arr[..., :3] * a

    # Vignette.
    v = 1 - 0.16 * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    base *= v[..., None]
    save_image(base, "sample_02.jpg", grain=1.8)


def image_misty_pines():
    base = vgradient([(0.0, "CED7C9"), (0.18, "E7DCC0"), (0.34, "F2E3C4"), (0.55, "BCC9B9"), (1.0, "3A5750")])
    base = add_sun(base, 0.73, 0.22, 0.22, "FFE9BD", 0.65)
    base = add_sun(base, 0.73, 0.22, 0.05, "FFF7E1", 0.75)

    yy, xx = np.mgrid[0:H, 0:W]

    # Light rays from upper right.
    rays = np.zeros((H, W))
    sx, sy = 0.73 * W, 0.22 * H
    dx = xx - sx
    dy = yy - sy
    ang = np.arctan2(dy, dx)
    for a0, width, strength in [(1.95, 0.035, 0.55), (2.10, 0.025, 0.45), (2.26, 0.045, 0.5), (2.45, 0.03, 0.35)]:
        rays += strength * np.exp(-((ang - a0) / width) ** 2)
    rays *= np.exp(-np.sqrt(dx ** 2 + dy ** 2) / (0.95 * W)) * (yy > sy)
    base += rays[..., None] * hex_rgb("FFEBC8")[None, None, :] * 0.28

    layers = [
        (101, 0.41, 0.035, "8FA79B", 0.50),
        (103, 0.50, 0.045, "6F8E82", 0.36),
        (107, 0.60, 0.050, "4F7167", 0.26),
        (109, 0.72, 0.060, "33554C", 0.14),
    ]
    for idx, (seed, basey, amp, col, mist) in enumerate(layers):
        n = smooth_noise_1d(W, seed, octaves=5, base_freq=1.1)
        ridge = (basey + amp * n) * H
        mask = ridge_mask(ridge, softness=1.4)

        # Pine tree line on the ridge: draw small triangles along the ridge.
        layer_img = Image.new("RGB", (W, H), tuple(int(v) for v in hex_rgb(col)))
        layer_img = layer_img.filter(ImageFilter.GaussianBlur(0.4 + idx * 0.25))
        layer_arr = np.asarray(layer_img, dtype=np.float64)

        # Mist band just above/below ridge.
        mist_mask = np.exp(-((yy - ridge[None, :] - 70) / 85.0) ** 2) * (0.34 - idx * 0.06)
        base = base * (1 - mist_mask[..., None]) + hex_rgb("E9E7D8")[None, None, :] * mist_mask[..., None]
        base = blend_layer(base, layer_arr, mask)

        # Tree silhouettes sitting on the ridge.
        trees = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        td = ImageDraw.Draw(trees)
        step = 16 + idx * 5
        for x in range(0, W + step, step):
            xi = min(W - 1, x)
            jitter = rng.uniform(-8, 8)
            hgt = (rng.uniform(36, 78) + idx * 14)
            by = float(ridge[xi]) + 4
            tx = xi + jitter
            col_tree = tuple(int(v) for v in hex_rgb(col) * (0.86 + 0.05 * idx))
            td.polygon([(tx, by - hgt), (tx - hgt * 0.28, by), (tx + hgt * 0.28, by)], fill=col_tree + (255,))
        blur = 0.6 + idx * 0.6
        trees = trees.filter(ImageFilter.GaussianBlur(blur))
        arr = np.asarray(trees, dtype=np.float64)
        a = arr[..., 3:4] / 255.0
        base = base * (1 - a) + arr[..., :3] * a

    # Foreground ferns / grass silhouettes.
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(fg)
    n = smooth_noise_1d(W, 311, octaves=4, base_freq=1.6)
    ground = (0.90 + 0.03 * n) * H
    pts = [(0, H)] + [(x, float(ground[x])) for x in range(0, W, 8)] + [(W, H)]
    d.polygon(pts, fill=(24, 42, 38, 255))
    for _ in range(110):
        gx = rng.uniform(0, 1) * W
        gh = rng.uniform(30, 120)
        basey = float(ground[int(gx)]) + 4
        lean = rng.uniform(-18, 18)
        d.line([(gx, basey), (gx + lean * 0.4, basey - gh * 0.6), (gx + lean, basey - gh)],
               fill=(30, 52, 45, 235), width=int(rng.integers(2, 4)))
    fg = fg.filter(ImageFilter.GaussianBlur(0.8))
    arr = np.asarray(fg, dtype=np.float64)
    a = arr[..., 3:4] / 255.0
    base = base * (1 - a) + arr[..., :3] * a

    v = 1 - 0.17 * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    base *= v[..., None]
    save_image(base, "sample_03.jpg", grain=1.8)


image_alpine_dawn()
image_coastal_cliffs()
image_misty_pines()


# ---------------------------------------------------------------------------
# Bundled library seed (mirrors SeedData.library())
# ---------------------------------------------------------------------------
def params(**overrides):
    p = {
        "whiteBalance": "Daylight",
        "wbShiftR": 3,
        "wbShiftB": -4,
        "dynamicRange": "DR400",
        "dRangePriority": "Off",
        "areaOptimalDRange": "On",
        "highlight": 1,
        "shadow": 0,
        "color": 2,
        "sharpness": -1,
        "clarity": -2,
        "highISONR": -4,
        "monochromaticWC": 0,
        "monochromaticMG": 0,
        "colorChromeEffect": "Strong",
        "colorChromeFXBlue": "Weak",
        "grainRoughness": "Weak",
        "grainSize": "Small",
        "smoothSkin": "Off",
    }
    p.update(overrides)
    return p


library = [
    {
        "id": "C1000000-0000-4000-8000-000000000001",
        "name": "Kodachrome Skies",
        "filmSimulation": "Classic Chrome",
        "compatibleModels": ["xt4", "xt5", "x100vi"],
        "parameters": params(**{
            "whiteBalance": "Daylight", "wbShiftR": 3, "wbShiftB": -4,
            "dynamicRange": "DR400", "dRangePriority": "Off",
            "highlight": 0, "shadow": 1, "color": 3, "sharpness": 0,
            "clarity": 1, "highISONR": -4,
            "colorChromeEffect": "Strong", "colorChromeFXBlue": "Weak",
            "grainRoughness": "Weak", "grainSize": "Small", "smoothSkin": "Off",
        }),
    },
    {
        "id": "C1000000-0000-4000-8000-000000000002",
        "name": "Nostalgic Summer",
        "filmSimulation": "Nostalgic Neg.",
        "compatibleModels": ["xt5", "xh2", "x100vi"],
        "parameters": params(**{
            "whiteBalance": "Auto", "wbShiftR": 2, "wbShiftB": -2,
            "dynamicRange": "DR400", "dRangePriority": "Auto",
            "highlight": -1, "shadow": 2, "color": 2, "sharpness": -1,
            "clarity": -1, "highISONR": -3,
            "colorChromeEffect": "Strong", "colorChromeFXBlue": "Strong",
            "grainRoughness": "Weak", "grainSize": "Large", "smoothSkin": "Off",
        }),
    },
    {
        "id": "C1000000-0000-4000-8000-000000000003",
        "name": "Neon Night",
        "filmSimulation": "Classic Neg.",
        "compatibleModels": ["xt4", "x100v", "xs10"],
        "parameters": params(**{
            "whiteBalance": "Auto", "wbShiftR": 4, "wbShiftB": -5,
            "dynamicRange": "DR200", "dRangePriority": "Off",
            "highlight": -2, "shadow": 2, "color": 2, "sharpness": -1,
            "clarity": 1, "highISONR": -4,
            "colorChromeEffect": "Strong", "colorChromeFXBlue": "Strong",
            "grainRoughness": "Strong", "grainSize": "Large", "smoothSkin": "Off",
        }),
    },
    {
        "id": "C1000000-0000-4000-8000-000000000004",
        "name": "Emerald Forest",
        "filmSimulation": "Velvia / Vivid",
        "compatibleModels": ["xt4", "xt30ii", "xs10"],
        "parameters": params(**{
            "whiteBalance": "Daylight", "wbShiftR": 1, "wbShiftB": -2,
            "dynamicRange": "DR400", "dRangePriority": "Off",
            "highlight": -1, "shadow": 2, "color": 4, "sharpness": 1,
            "clarity": 1, "highISONR": -4,
            "colorChromeEffect": "Strong", "colorChromeFXBlue": "Weak",
            "grainRoughness": "Off", "grainSize": "Small", "smoothSkin": "Off",
        }),
    },
    {
        "id": "C1000000-0000-4000-8000-000000000005",
        "name": "Silver Grain",
        "filmSimulation": "ACROS",
        "compatibleModels": ["xt4", "xpro3", "xt30ii"],
        "parameters": params(**{
            "whiteBalance": "Daylight", "wbShiftR": 2, "wbShiftB": -1,
            "dynamicRange": "DR400", "dRangePriority": "Off",
            "highlight": 1, "shadow": 2, "color": 0, "sharpness": 1,
            "clarity": 2, "highISONR": -4,
            "monochromaticWC": 3, "monochromaticMG": -2,
            "colorChromeEffect": "Strong", "colorChromeFXBlue": "Weak",
            "grainRoughness": "Strong", "grainSize": "Large", "smoothSkin": "Off",
        }),
    },
    {
        "id": "C1000000-0000-4000-8000-000000000006",
        "name": "REALA Portrait",
        "filmSimulation": "REALA ACE",
        "compatibleModels": ["xt5", "xh2", "x100vi", "xt6"],
        "parameters": params(**{
            "whiteBalance": "Auto", "wbShiftR": 1, "wbShiftB": 1,
            "dynamicRange": "DR400", "dRangePriority": "Auto",
            "highlight": -1, "shadow": 1, "color": 1, "sharpness": -1,
            "clarity": -1, "highISONR": -3,
            "colorChromeEffect": "Strong", "colorChromeFXBlue": "Weak",
            "grainRoughness": "Off", "grainSize": "Small", "smoothSkin": "Weak",
        }),
    },
]
write_json(RES / "library_seed.json", library)
print("Assets generated.")

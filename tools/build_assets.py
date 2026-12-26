#!/usr/bin/env python3
"""Reproducible Civ VI visual asset builder for The Old Ones v0.6.

Generates:
  - Uncompressed 32-bit B8G8R8A8 .dds icon atlases (128-byte DDS header) + PNG previews:
      * ICON_ATLAS_OLDONES_LEADERS (3 slots: Cthulhu, Nyarlathotep, Hastur) at 256,80,64,55,50,45,32
      * ICON_ATLAS_OLDONES_CIV     (1 slot: Old Ones emblem)       at 256,80,64,50,48,45,44,36,32,30,22
      * ICON_ATLAS_OLDONES_UNITS   (7 slots: Lair,DeepOne,Cultist,Spawn,StarSpawn,FacelessHerald,PallidMask) at 256,80,64,50,38,32,22
      * ICON_ATLAS_OLDONES_ACTIONS (6 slots: Whispers,Dread,AbyssalRift,DreamWeave,SanityPurge,Infiltrate) at 256,80,64,50,38,32,22
  - Awakening Banner (1024x576 BGRA .dds + PNG preview)
  - 4 atmospheric 2D screen-edge UI overlays (1280x720 BGRA .dds + PNG previews)
  - Contact sheet preview: docs/ASSET_PREVIEW.png
"""
import math, os, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
ART = os.path.join(REPO, "prototype", "OldOnes", "Art")
SRC_DIR = os.path.join(ART, "Source")
ICONS_DIR = os.path.join(ART, "Icons")
OVERLAYS_DIR = os.path.join(ART, "Overlays")
PREVIEW_DIR = os.path.join(ART, "Previews")

for d in (SRC_DIR, ICONS_DIR, OVERLAYS_DIR, PREVIEW_DIR):
    os.makedirs(d, exist_ok=True)

HERO_SOURCES = {
    "cthulhu_leader.png": "/cursor/stores/user/grok-bot/agents/cf6a0b8d-ce22-4bb4-9612-408ff61d109d/assets/a6206ada0efb6b9a8269d1aa7f94070a46da1bcf1eccdb23ba4517408cb59d38.jpg",
    "oldones_emblem.png": "/cursor/stores/user/grok-bot/agents/cf6a0b8d-ce22-4bb4-9612-408ff61d109d/assets/8e1a6ca1a272d575f2fb3a747cdb7cf731c6e3406395a50fda55313ce8e97b69.jpg",
    "nyarlathotep_leader.png": "/cursor/stores/user/grok-bot/agents/cf6a0b8d-ce22-4bb4-9612-408ff61d109d/assets/7ffd2322563d70e1396c9f0268067c89f4baf658cdaadf2f5959ffcafe027d17.jpg",
    "rlyeh_awakening_banner.png": "/cursor/stores/user/grok-bot/agents/cf6a0b8d-ce22-4bb4-9612-408ff61d109d/assets/304bf4e9741946c6eed26d08e6234d7985c00b4c4d280b9883ecb9ba6d5f40fb.jpg",
    "hastur_leader.png": "/cursor/stores/user/grok-bot/agents/cf6a0b8d-ce22-4bb4-9612-408ff61d109d/assets/b5d1299df479bec82476f88e84883edb1e62df5a732a47acadb1f082f36ea1f8.jpg",
    "carcosa_awakening_banner.png": "/cursor/stores/user/grok-bot/agents/cf6a0b8d-ce22-4bb4-9612-408ff61d109d/assets/13f54fb6f1c031f6c1c701ad211db69c4832d9a9c98298ff007dbb4c233f1c35.jpg",
    "yog_sothoth_leader.png": "/cursor/stores/user/grok-bot/agents/cf6a0b8d-ce22-4bb4-9612-408ff61d109d/assets/9cee2934850348d8124264f239497ab2c7d61bc4a47fa3cad0887fce65a31bb0.jpg",
}

def write_dds_bgra(img: Image.Image, path: str):
    """Write standard uncompressed 32-bit B8G8R8A8 DDS (128-byte header + raw BGRA pixels)."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    arr = np.array(rgba, dtype=np.uint8)
    # RGBA -> BGRA
    bgra = arr[:, :, [2, 1, 0, 3]].tobytes()

    # DDS_HEADER (124 bytes) + 4-byte magic = 128 bytes
    # Flags: CAPS | HEIGHT | WIDTH | PIXELFORMAT | PITCH
    flags = 0x1 | 0x2 | 0x4 | 0x1000 | 0x8
    pitch = w * 4
    pf_flags = 0x40 | 0x1  # DDPF_RGB | DDPF_ALPHAPIXELS
    header = bytearray(128)
    header[0:4] = b"DDS "
    struct.pack_into("<I", header, 4, 124)       # dwSize
    struct.pack_into("<I", header, 8, flags)     # dwFlags
    struct.pack_into("<I", header, 12, h)        # dwHeight
    struct.pack_into("<I", header, 16, w)        # dwWidth
    struct.pack_into("<I", header, 20, pitch)    # dwPitchOrLinearSize
    struct.pack_into("<I", header, 24, 0)        # dwDepth
    struct.pack_into("<I", header, 28, 1)        # dwMipMapCount
    # DDS_PIXELFORMAT at offset 76
    struct.pack_into("<I", header, 76, 32)       # pf.dwSize
    struct.pack_into("<I", header, 80, pf_flags) # pf.dwFlags
    struct.pack_into("<I", header, 84, 0)        # pf.dwFourCC
    struct.pack_into("<I", header, 88, 32)       # pf.dwRGBBitCount
    struct.pack_into("<I", header, 92, 0x00FF0000)  # R mask
    struct.pack_into("<I", header, 96, 0x0000FF00)  # G mask
    struct.pack_into("<I", header, 100, 0x000000FF) # B mask
    struct.pack_into("<I", header, 104, 0xFF000000) # A mask
    # dwCaps at offset 108: DDSCAPS_TEXTURE
    struct.pack_into("<I", header, 108, 0x1000)
    with open(path, "wb") as f:
        f.write(header)
        f.write(bgra)

def copy_hero_sources():
    loaded = {}
    for name, src in HERO_SOURCES.items():
        dst = os.path.join(SRC_DIR, name)
        if os.path.exists(src):
            im = Image.open(src).convert("RGBA")
            im.save(dst, "PNG")
        elif os.path.exists(dst):
            im = Image.open(dst).convert("RGBA")
        else:
            raise FileNotFoundError(f"Missing hero art source: {src}")
        loaded[name] = im
    return loaded

def square_crop(im: Image.Image) -> Image.Image:
    w, h = im.size
    m = min(w, h)
    left = (w - m) // 2
    top = max(0, int((h - m) * 0.35))
    return im.crop((left, top, left + m, top + m))

def circular_icon(im: Image.Image, size: int, rim_color=(188, 162, 104, 235)) -> Image.Image:
    sq = square_crop(im).resize((size, size), Image.Resampling.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    pad = max(1, size // 32)
    d.ellipse((pad, pad, size - 1 - pad, size - 1 - pad), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(sq, (0, 0), mask)
    if size >= 32:
        rd = ImageDraw.Draw(out)
        w_rim = max(1, size // 28)
        rd.ellipse((pad, pad, size - 1 - pad, size - 1 - pad), outline=rim_color, width=w_rim)
    return out

def make_stylized_icon(kind: str, size: int = 256) -> Image.Image:
    """Create crisp, readable, stylized 2D eldritch unit/action icons at high res."""
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = size // 2, size // 2
    r = int(size * 0.45)

    palettes = {
        "lair":      ((22, 46, 54, 255), (178, 152, 96, 255), (236, 224, 190, 255)),
        "deep_one":  ((20, 52, 56, 255), (96, 164, 146, 255), (224, 232, 210, 255)),
        "cultist":   ((42, 30, 48, 255), (164, 134, 176, 255),(234, 222, 208, 255)),
        "spawn":     ((52, 26, 28, 255), (176, 92, 82, 255),  (238, 214, 188, 255)),
        "star_spawn":((28, 34, 52, 255), (198, 164, 92, 255), (244, 232, 192, 255)),
        "herald":    ((34, 28, 22, 255), (206, 170, 94, 255), (246, 234, 196, 255)),
        "pallid_mask": ((36, 30, 18, 255), (212, 168, 62, 255), (246, 232, 178, 255)),
        "dunwich_horror": ((24, 24, 46, 255), (146, 126, 206, 255), (236, 218, 152, 255)),
        "whispers":  ((24, 48, 58, 255), (124, 174, 178, 255),(232, 236, 224, 255)),
        "dread":     ((54, 24, 26, 255), (184, 82, 74, 255),  (242, 216, 192, 255)),
        "rift":      ((18, 42, 58, 255), (92, 156, 176, 255), (226, 234, 224, 255)),
        "dream":     ((44, 30, 54, 255), (158, 128, 178, 255),(236, 224, 212, 255)),
        "purge":     ((48, 42, 26, 255), (204, 174, 102, 255),(246, 238, 208, 255)),
        "infiltrate":((26, 40, 46, 255), (144, 176, 156, 255),(234, 232, 214, 255)),
    }
    bg, mid, hi = palettes[kind]

    # Medallion background + double rim
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=bg, outline=mid, width=max(3, size // 32))
    r2 = int(r * 0.86)
    d.ellipse((cx - r2, cy - r2, cx + r2, cy + r2), outline=(mid[0], mid[1], mid[2], 120), width=max(1, size // 64))

    s = size / 256.0
    if kind == "lair":
        # Sunken cyclopean spires + wave arcs
        pts = [(cx - 58*s, cy + 44*s), (cx - 34*s, cy - 52*s), (cx - 10*s, cy + 44*s)]
        pts2 = [(cx - 18*s, cy + 44*s), (cx + 4*s, cy - 72*s), (cx + 26*s, cy + 44*s)]
        pts3 = [(cx + 12*s, cy + 44*s), (cx + 40*s, cy - 42*s), (cx + 62*s, cy + 44*s)]
        d.polygon(pts, fill=mid); d.polygon(pts2, fill=hi); d.polygon(pts3, fill=mid)
        for dy in (42, 58):
            d.arc((cx - 74*s, cy + dy*s - 14*s, cx + 74*s, cy + dy*s + 14*s), 190, 350, fill=hi, width=max(3, int(5*s)))
    elif kind == "deep_one":
        # Trident / finned silhouette + glowing eyes
        d.polygon([(cx, cy - 72*s), (cx - 42*s, cy + 12*s), (cx, cy + 64*s), (cx + 42*s, cy + 12*s)], fill=mid)
        d.ellipse((cx - 28*s, cy - 16*s, cx - 8*s, cy + 4*s), fill=hi)
        d.ellipse((cx + 8*s, cy - 16*s, cx + 28*s, cy + 4*s), fill=hi)
        for dx in (-46, -24, 24, 46):
            d.line([(cx + dx*s*0.5, cy + 28*s), (cx + dx*s, cy + 70*s)], fill=hi, width=max(3, int(6*s)))
    elif kind == "cultist":
        # Hooded figure + third eye sigil
        d.polygon([(cx, cy - 74*s), (cx - 58*s, cy + 64*s), (cx + 58*s, cy + 64*s)], fill=mid)
        d.ellipse((cx - 26*s, cy - 36*s, cx + 26*s, cy + 14*s), fill=bg)
        d.ellipse((cx - 12*s, cy - 22*s, cx + 12*s, cy - 2*s), fill=hi)
    elif kind == "spawn":
        # Winged tentacled horror crest
        d.polygon([(cx, cy - 66*s), (cx - 70*s, cy - 18*s), (cx - 32*s, cy + 22*s), (cx, cy - 6*s),
                   (cx + 32*s, cy + 22*s), (cx + 70*s, cy - 18*s)], fill=mid)
        for dx in (-38, -16, 0, 16, 38):
            d.line([(cx + dx*s*0.4, cy + 10*s), (cx + dx*s, cy + 72*s)], fill=hi, width=max(4, int(7*s)))
    elif kind == "star_spawn":
        # Eight-pointed eldritch star + abyssal core
        for ang in range(0, 360, 45):
            rad = math.radians(ang)
            ex, ey = cx + math.cos(rad)*72*s, cy + math.sin(rad)*72*s
            d.line([(cx, cy), (ex, ey)], fill=mid, width=max(4, int(10*s)))
        d.ellipse((cx - 26*s, cy - 26*s, cx + 26*s, cy + 26*s), fill=hi, outline=bg, width=max(3, int(6*s)))
    elif kind == "herald":
        # Nyarlathotep Pharaoh Crown / Faceless Mask
        d.polygon([(cx, cy - 76*s), (cx - 56*s, cy - 18*s), (cx - 36*s, cy + 64*s), (cx + 36*s, cy + 64*s), (cx + 56*s, cy - 18*s)], fill=mid)
        d.polygon([(cx, cy - 44*s), (cx - 24*s, cy + 44*s), (cx + 24*s, cy + 44*s)], fill=bg)
        d.ellipse((cx - 10*s, cy - 26*s, cx + 10*s, cy - 6*s), fill=hi)
    elif kind == "pallid_mask":
        # Hastur's Pallid Mask & Tattered Yellow Hood + Yellow Sign crown
        d.polygon([(cx, cy - 78*s), (cx - 60*s, cy - 12*s), (cx - 48*s, cy + 72*s), (cx + 48*s, cy + 72*s), (cx + 60*s, cy - 12*s)], fill=mid)
        d.ellipse((cx - 32*s, cy - 42*s, cx + 32*s, cy + 36*s), fill=hi, outline=bg, width=max(2, int(4*s)))
        d.ellipse((cx - 18*s, cy - 16*s, cx - 5*s, cy - 4*s), fill=bg)
        d.ellipse((cx + 5*s, cy - 16*s, cx + 18*s, cy - 4*s), fill=bg)
        d.arc((cx - 16*s, cy + 4*s, cx + 16*s, cy + 24*s), 15, 165, fill=bg, width=max(2, int(4*s)))
    elif kind == "dunwich_horror":
        # Yog-Sothoth's Dunwich Horror: cosmic astrolabe gate + cluster of glowing spheres
        d.ellipse((cx - 64*s, cy - 64*s, cx + 64*s, cy + 64*s), outline=mid, width=max(3, int(6*s)))
        for ang in range(0, 360, 60):
            rad = math.radians(ang)
            sx, sy = cx + math.cos(rad)*42*s, cy + math.sin(rad)*42*s
            d.ellipse((sx - 16*s, sy - 16*s, sx + 16*s, sy + 16*s), fill=mid, outline=hi, width=max(2, int(3*s)))
        d.ellipse((cx - 22*s, cy - 22*s, cx + 22*s, cy + 22*s), fill=hi, outline=bg, width=max(2, int(4*s)))
    elif kind == "whispers":
        # Concentric acoustic wave ripples
        for rr in (20, 42, 64):
            d.arc((cx - rr*s, cy - rr*s, cx + rr*s, cy + rr*s), 210, 330, fill=hi, width=max(3, int(7*s)))
            d.arc((cx - rr*s, cy - rr*s, cx + rr*s, cy + rr*s), 30, 150, fill=mid, width=max(3, int(7*s)))
        d.ellipse((cx - 10*s, cy - 10*s, cx + 10*s, cy + 10*s), fill=hi)
    elif kind == "dread":
        # Crimson abyssal eye
        d.polygon([(cx - 72*s, cy), (cx, cy - 46*s), (cx + 72*s, cy), (cx, cy + 46*s)], fill=mid)
        d.ellipse((cx - 24*s, cy - 24*s, cx + 24*s, cy + 24*s), fill=hi)
        d.polygon([(cx, cy - 22*s), (cx - 7*s, cy), (cx, cy + 22*s), (cx + 7*s, cy)], fill=bg)
    elif kind == "rift":
        # Jagged abyssal sea fissure + rising waves
        d.polygon([(cx - 16*s, cy - 72*s), (cx + 12*s, cy - 18*s), (cx - 10*s, cy + 14*s),
                   (cx + 18*s, cy + 72*s), (cx - 6*s, cy + 18*s), (cx + 10*s, cy - 12*s)], fill=hi)
        for rr in (48, 68):
            d.arc((cx - rr*s, cy - rr*s, cx + rr*s, cy + rr*s), 0, 180, fill=mid, width=max(3, int(6*s)))
    elif kind == "dream":
        # Crescent + hypnotic spiral
        d.ellipse((cx - 52*s, cy - 52*s, cx + 52*s, cy + 52*s), fill=mid)
        d.ellipse((cx - 24*s, cy - 56*s, cx + 66*s, cy + 34*s), fill=bg)
        for rr in (16, 30):
            d.ellipse((cx - 28*s - rr*s*0.3, cy + 10*s - rr*s*0.3, cx - 28*s + rr*s, cy + 10*s + rr*s), outline=hi, width=max(2, int(4*s)))
    elif kind == "purge":
        # Radiant ward shield
        d.polygon([(cx, cy - 68*s), (cx + 54*s, cy - 36*s), (cx + 42*s, cy + 34*s), (cx, cy + 72*s),
                   (cx - 42*s, cy + 34*s), (cx - 54*s, cy - 36*s)], fill=mid, outline=hi, width=max(3, int(5*s)))
        d.line([(cx, cy - 42*s), (cx, cy + 42*s)], fill=bg, width=max(4, int(9*s)))
        d.line([(cx - 32*s, cy - 6*s), (cx + 32*s, cy - 6*s)], fill=bg, width=max(4, int(9*s)))
    elif kind == "infiltrate":
        # Twin masks / shadowed dagger
        d.polygon([(cx, cy - 68*s), (cx + 22*s, cy + 18*s), (cx, cy + 70*s), (cx - 22*s, cy + 18*s)], fill=hi)
        d.ellipse((cx - 52*s, cy - 22*s, cx - 14*s, cy + 16*s), outline=mid, width=max(3, int(6*s)))
        d.ellipse((cx + 14*s, cy - 22*s, cx + 52*s, cy + 16*s), outline=mid, width=max(3, int(6*s)))
    return im

def save_atlas(icons: list, prefix: str, sizes: list):
    cols = len(icons)
    for sz in sizes:
        sheet = Image.new("RGBA", (sz * cols, sz), (0, 0, 0, 0))
        for idx, ic in enumerate(icons):
            resized = ic.resize((sz, sz), Image.Resampling.LANCZOS)
            sheet.paste(resized, (idx * sz, 0))
        dds_path = os.path.join(ICONS_DIR, f"{prefix}_{sz}.dds")
        write_dds_bgra(sheet, dds_path)
        if sz == max(sizes):
            sheet.save(os.path.join(PREVIEW_DIR, f"{prefix}_{sz}.png"), "PNG")

def make_overlay(tier: int, w: int = 1280, h: int = 720) -> Image.Image:
    """Create translucent 2D screen-edge UI vignette overlays (center stays 100% transparent!)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx / (w - 1)) * 2.0 - 1.0
    ny = (yy / (h - 1)) * 2.0 - 1.0
    # Elliptical edge distance (0 at center, ~1 at edge, ~1.41 at corners)
    dist = np.sqrt((nx * 0.96) ** 2 + (ny * 1.04) ** 2)
    ang = np.arctan2(ny, nx)

    if tier == 1:
        # Subtle deep-sea teal parchment corner vignette
        color = np.array([26, 72, 78], dtype=np.float32)
        wave = 0.04 * np.sin(ang * 4.0 + dist * 4.0)
        alpha = np.clip((dist - 0.78 + wave) / 0.50, 0.0, 1.0) ** 1.8 * 95.0
    elif tier == 2:
        # Tasteful oceanic haze + muted antique-teal tendrils at edges
        color = np.array([24, 84, 78], dtype=np.float32)
        tendrils = 0.08 * np.sin(ang * 9.0 + np.sin(dist * 7.0) * 1.2)
        alpha = np.clip((dist - 0.72 + tendrils) / 0.52, 0.0, 1.0) ** 1.6 * 128.0
    elif tier == 3:
        # Muted plum-and-sea-teal madness vignette (Civ VI parchment-friendly)
        blend = 0.5 + 0.5 * np.sin(ang * 5.0 + dist * 5.0)
        c1 = np.array([76, 44, 88], dtype=np.float32)
        c2 = np.array([26, 78, 76], dtype=np.float32)
        color = None
        rgb = c1[None, None, :] * blend[:, :, None] + c2[None, None, :] * (1.0 - blend[:, :, None])
        tendrils = 0.10 * np.sin(ang * 12.0 + dist * 8.0)
        alpha = np.clip((dist - 0.66 + tendrils) / 0.54, 0.0, 1.0) ** 1.55 * 155.0
    else:
        # Tier 4: Deep oxblood-crimson and charcoal-ink storm vignette
        blend = 0.5 + 0.5 * np.sin(ang * 6.0 - dist * 6.0)
        c1 = np.array([124, 34, 32], dtype=np.float32)
        c2 = np.array([30, 26, 34], dtype=np.float32)
        color = None
        rgb = c1[None, None, :] * blend[:, :, None] + c2[None, None, :] * (1.0 - blend[:, :, None])
        storm = 0.11 * np.sin(ang * 14.0 + np.cos(dist * 9.0) * 1.5)
        alpha = np.clip((dist - 0.60 + storm) / 0.56, 0.0, 1.0) ** 1.5 * 185.0

    arr = np.zeros((h, w, 4), dtype=np.uint8)
    if color is not None:
        arr[:, :, 0] = int(color[0])
        arr[:, :, 1] = int(color[1])
        arr[:, :, 2] = int(color[2])
    else:
        arr[:, :, 0:3] = np.clip(rgb, 0, 255).astype(np.uint8)
    arr[:, :, 3] = np.clip(alpha, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA").filter(ImageFilter.GaussianBlur(radius=2.0))

def build_contact_sheet(heroes, unit_icons, action_icons, overlays):
    W, H = 1640, 1140
    sheet = Image.new("RGBA", (W, H), (14, 18, 24, 255))
    d = ImageDraw.Draw(sheet)
    d.rectangle((0, 0, W, 58), fill=(22, 30, 38, 255))
    d.text((24, 18), "THE OLD ONES v0.6 - CIV VI ASSET PACK PREVIEW (4 ELDER GODS, LOADING/FALLBACK ART, 46 DDS ATLASES & OVERLAYS)", fill=(232, 212, 156, 255))

    # Row 1: 3 Leader portraits + Civ Emblem + 2 Historic Moment Banners
    y1 = 74
    p_cth = circular_icon(heroes["cthulhu_leader.png"], 144)
    p_nya = circular_icon(heroes["nyarlathotep_leader.png"], 144)
    p_has = circular_icon(heroes["hastur_leader.png"], 144)
    p_yog = circular_icon(heroes["yog_sothoth_leader.png"], 144)
    p_emb = circular_icon(heroes["oldones_emblem.png"], 144)
    b_rlyeh = heroes["rlyeh_awakening_banner.png"].resize((355, 144), Image.Resampling.LANCZOS)
    b_carc = heroes["carcosa_awakening_banner.png"].resize((355, 144), Image.Resampling.LANCZOS)

    sheet.paste(p_cth, (20, y1), p_cth); d.text((28, y1 + 150), "Cthulhu (0)", fill=(195, 225, 220, 255))
    sheet.paste(p_nya, (182, y1), p_nya); d.text((182, y1 + 150), "Nyarlathotep (1)", fill=(235, 205, 138, 255))
    sheet.paste(p_has, (344, y1), p_has); d.text((356, y1 + 150), "Hastur (2)", fill=(244, 220, 132, 255))
    sheet.paste(p_yog, (506, y1), p_yog); d.text((506, y1 + 150), "Yog-Sothoth (3)", fill=(205, 195, 245, 255))
    sheet.paste(p_emb, (668, y1), p_emb); d.text((678, y1 + 150), "Civ Emblem", fill=(195, 225, 220, 255))

    sheet.paste(b_rlyeh, (844, y1)); d.rectangle((844, y1, 844 + 355, y1 + 144), outline=(188, 162, 104, 210), width=2)
    d.text((844, y1 + 150), "R'lyeh Rising Banner (1024x576 DDS)", fill=(235, 205, 165, 255))
    sheet.paste(b_carc, (1222, y1)); d.rectangle((1222, y1, 1222 + 355, y1 + 144), outline=(218, 184, 96, 210), width=2)
    d.text((1222, y1 + 150), "Carcosa Rising Banner (1024x576 DDS)", fill=(244, 220, 132, 255))

    # Row 2: 7 Unit icons & 6 Action icons
    y2 = 278
    d.text((24, y2), "UNIT ICON ATLAS (8 SLOTS, 256..22px DDS)", fill=(140, 215, 200, 255))
    u_labels = ["Lair", "Deep One", "Cultist", "Spawn", "Star-Spawn", "Faceless", "Pallid", "Dunwich"]
    for i, (ic, lbl) in enumerate(zip(unit_icons, u_labels)):
        x = 24 + i * 102
        im96 = ic.resize((88, 88), Image.Resampling.LANCZOS)
        sheet.paste(im96, (x, y2 + 24), im96)
        d.text((x + 4, y2 + 126), lbl, fill=(215, 224, 228, 255))

    d.text((868, y2), "ACTION / RESOURCE ICON ATLAS (6 SLOTS, 256..22px DDS)", fill=(140, 215, 200, 255))
    a_labels = ["Whispers", "Dread", "Abyssal Rift", "Dream-Weave", "Sanity Purge", "Infiltrate"]
    for i, (ic, lbl) in enumerate(zip(action_icons, a_labels)):
        x = 868 + i * 124
        im96 = ic.resize((96, 96), Image.Resampling.LANCZOS)
        sheet.paste(im96, (x, y2 + 24), im96)
        d.text((x + 4, y2 + 126), lbl, fill=(215, 224, 228, 255))

    # Row 3: 4 Translucent 2D Screen-Edge Overlays composited over dark map backdrop
    y3 = 468
    d.text((24, y3), "2D SCREEN-EDGE OMEN OVERLAYS (1280x720 BGRA DDS - shown over dark map sample)", fill=(232, 212, 156, 255))
    ov_names = [
        "Tier 1: Whispers (Teal Mist)",
        "Tier 2: Portents (Oceanic Tendrils)",
        "Tier 3: Ruptures (Plum-Teal Madness)",
        "Tier 4: The Rising (Oxblood Storm)",
    ]
    for i, (ov, lbl) in enumerate(zip(overlays, ov_names)):
        col = i % 2
        row = i // 2
        x = 24 + col * 804
        y = y3 + 30 + row * 290
        bg = Image.new("RGBA", (780, 245), (34, 48, 56, 255))
        bd = ImageDraw.Draw(bg)
        for gx in range(0, 780, 40):
            bd.line([(gx, 0), (gx, 245)], fill=(44, 60, 68, 255), width=1)
        for gy in range(0, 245, 40):
            bd.line([(0, gy), (780, gy)], fill=(44, 60, 68, 255), width=1)
        ov_r = ov.resize((780, 245), Image.Resampling.LANCZOS)
        comp = Image.alpha_composite(bg, ov_r)
        sheet.paste(comp, (x, y))
        d.rectangle((x, y, x + 780, y + 245), outline=(110, 130, 140, 200), width=1)
        d.text((x + 10, y + 252), lbl, fill=(220, 228, 232, 255))

    out_path = os.path.join(REPO, "docs", "ASSET_PREVIEW.png")
    sheet.convert("RGB").save(out_path, "PNG")
    print(f"Wrote contact sheet: {out_path}")

def main():
    heroes = copy_hero_sources()

    # 1. Leader & Civ Atlases
    leader_icons = [
        circular_icon(heroes["cthulhu_leader.png"], 256),
        circular_icon(heroes["nyarlathotep_leader.png"], 256),
        circular_icon(heroes["hastur_leader.png"], 256),
        circular_icon(heroes["yog_sothoth_leader.png"], 256),
    ]
    save_atlas(leader_icons, "OldOnes_Leaders", [256, 80, 64, 55, 50, 45, 32])

    civ_icons = [circular_icon(heroes["oldones_emblem.png"], 256)]
    save_atlas(civ_icons, "OldOnes_Civ", [256, 80, 64, 50, 48, 45, 44, 36, 32, 30, 22])

    # 2. Stylized Unit & Action Atlases
    unit_icons = [make_stylized_icon(k, 256) for k in ("lair", "deep_one", "cultist", "spawn", "star_spawn", "herald", "pallid_mask", "dunwich_horror")]
    save_atlas(unit_icons, "OldOnes_Units", [256, 80, 64, 50, 38, 32, 22])

    action_icons = [make_stylized_icon(k, 256) for k in ("whispers", "dread", "rift", "dream", "purge", "infiltrate")]
    save_atlas(action_icons, "OldOnes_Actions", [256, 80, 64, 50, 38, 32, 22])

    # 3. Awakening Banners (1024x576 DDS + PNG): R'lyeh Rising + Carcosa Rising
    banner = heroes["rlyeh_awakening_banner.png"].resize((1024, 576), Image.Resampling.LANCZOS)
    write_dds_bgra(banner, os.path.join(OVERLAYS_DIR, "OldOnes_Awakening_Banner.dds"))
    banner.save(os.path.join(PREVIEW_DIR, "OldOnes_Awakening_Banner.png"), "PNG")
    carcosa = heroes["carcosa_awakening_banner.png"].resize((1024, 576), Image.Resampling.LANCZOS)
    write_dds_bgra(carcosa, os.path.join(OVERLAYS_DIR, "OldOnes_Carcosa_Banner.dds"))
    carcosa.save(os.path.join(PREVIEW_DIR, "OldOnes_Carcosa_Banner.png"), "PNG")

    # 4. 4 Atmospheric 2D Screen-Edge Overlays (1280x720 DDS + PNG)
    ov_files = [
        (1, "OldOnes_Overlay_T1_Whispers"),
        (2, "OldOnes_Overlay_T2_Portents"),
        (3, "OldOnes_Overlay_T3_Ruptures"),
        (4, "OldOnes_Overlay_T4_Rising"),
    ]
    overlays = []
    for tier, name in ov_files:
        ov = make_overlay(tier, 1280, 720)
        overlays.append(ov)
        write_dds_bgra(ov, os.path.join(OVERLAYS_DIR, f"{name}.dds"))
        ov.save(os.path.join(PREVIEW_DIR, f"{name}.png"), "PNG")

    # 4b. Loading Screen Foreground (512x512) & 2D Diplomacy Fallback Leader Art (1024x576) for all 4 leaders
    # Eliminates blank loading screen and Cleopatra 3D fallback in live Civ VI!
    leader_art_specs = [
        ("Cthulhu",      "cthulhu_leader.png",      (16, 36, 42)),
        ("Nyarlathotep", "nyarlathotep_leader.png", (38, 28, 24)),
        ("Hastur",       "hastur_leader.png",       (42, 34, 20)),
        ("YogSothoth",   "yog_sothoth_leader.png",  (22, 22, 44)),
    ]
    for lname, hkey, bg_col in leader_art_specs:
        src_im = heroes[hkey].convert("RGBA")
        # Loading foreground: crisp 512x512 circular-framed bust with subtle antique gold ring
        ld = circular_icon(src_im, 512)
        write_dds_bgra(ld, os.path.join(OVERLAYS_DIR, f"OldOnes_Loading_{lname}.dds"))
        # Diplomacy / 2D Fallback Leader screen (1024x576): atmospheric dark backdrop + centered portrait
        fb = Image.new("RGBA", (1024, 576), (*bg_col, 255))
        # Subtle blurred background aura from the portrait itself
        aura = src_im.resize((1024, 576), Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(radius=22))
        aura_arr = np.array(aura, dtype=np.float32)
        aura_arr[:, :, :3] *= 0.38
        fb = Image.alpha_composite(fb, Image.fromarray(aura_arr.astype(np.uint8), "RGBA"))
        bust = src_im.resize((520, 520), Image.Resampling.LANCZOS)
        # Soft radial edge fade on bust
        fb.paste(bust, (252, 28), bust)
        fd = ImageDraw.Draw(fb)
        fd.rectangle((250, 26, 774, 550), outline=(198, 168, 102, 210), width=3)
        write_dds_bgra(fb, os.path.join(OVERLAYS_DIR, f"OldOnes_Fallback_{lname}.dds"))

    # 5. Contact sheet
    build_contact_sheet(heroes, unit_icons, action_icons, overlays)

    dds_count = sum(1 for dp, _, fs in os.walk(ART) for f in fs if f.endswith(".dds"))
    print(f"Asset build complete: {dds_count} .dds files generated under prototype/OldOnes/Art/")

if __name__ == "__main__":
    main()

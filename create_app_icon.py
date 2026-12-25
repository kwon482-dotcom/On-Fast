import math
import os
from PIL import Image, ImageDraw, ImageFilter


def draw_rounded_shield(draw, cx, cy, w, h, fill, outline=None, outline_width=0):
    """Draw a smooth, crisp shield polygon centered at (cx, cy)."""
    top_y = cy - h * 0.48
    shoulder_y = cy - h * 0.30
    mid_y = cy + h * 0.04
    bottom_y = cy + h * 0.50
    hw = w * 0.50

    pts = [
        (cx, top_y),
        (cx + hw * 0.45, top_y + h * 0.06),
        (cx + hw * 0.92, shoulder_y),
        (cx + hw, shoulder_y + h * 0.14),
        (cx + hw * 0.94, mid_y),
        (cx + hw * 0.72, cy + h * 0.24),
        (cx + hw * 0.38, cy + h * 0.40),
        (cx, bottom_y),
        (cx - hw * 0.38, cy + h * 0.40),
        (cx - hw * 0.72, cy + h * 0.24),
        (cx - hw * 0.94, mid_y),
        (cx - hw, shoulder_y + h * 0.14),
        (cx - hw * 0.92, shoulder_y),
        (cx - hw * 0.45, top_y + h * 0.06),
    ]
    draw.polygon(pts, fill=fill)
    if outline and outline_width > 0:
        draw.line(pts + [pts[0]], fill=outline, width=outline_width, joint="curve")


def create_app_icon(output_size=1024):
    # Supersample at 2x (2048x2048) for ultra-sharp antialiasing
    S = 2048
    canvas = Image.new("RGB", (S, S), (15, 23, 42))

    # 1. Deep midnight-teal gradient (#0F172A -> #0F292E)
    bg_draw = ImageDraw.Draw(canvas)
    for y in range(S):
        t = y / (S - 1)
        r = int(15 * (1 - t) + 12 * t)
        g = int(23 * (1 - t) + 42 * t)
        b = int(42 * (1 - t) + 48 * t)
        bg_draw.line([(0, y), (S, y)], fill=(r, g, b))

    # Ambient radial glow
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    g_draw = ImageDraw.Draw(glow)
    g_draw.ellipse(
        [(int(S * 0.12), int(S * 0.08)), (int(S * 0.88), int(S * 0.84))],
        fill=(16, 185, 129, 55),
    )
    g_draw.ellipse(
        [(int(S * 0.30), int(S * 0.20)), (int(S * 0.96), int(S * 0.86))],
        fill=(6, 182, 212, 50),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(int(S * 0.08)))
    canvas.paste(glow, (0, 0), glow)

    # Subtle rounded inner plate
    margin = int(S * 0.07)
    pw = S - margin * 2
    pr = int(pw * 0.22)
    plate_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(plate_mask).rounded_rectangle(
        [(margin, margin), (margin + pw, margin + pw)],
        radius=pr,
        fill=255,
    )
    plate = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    p_draw = ImageDraw.Draw(plate)
    for y in range(margin, margin + pw):
        t = (y - margin) / pw
        pr_col = int(18 * (1 - t) + 10 * t)
        pg_col = int(34 * (1 - t) + 28 * t)
        pb_col = int(52 * (1 - t) + 38 * t)
        p_draw.line([(margin, y), (margin + pw, y)], fill=(pr_col, pg_col, pb_col, 225))
    p_draw.rounded_rectangle(
        [(margin, margin), (margin + pw, margin + pw)],
        radius=pr,
        outline=(52, 211, 153, 55),
        width=int(S * 0.005),
    )
    canvas.paste(plate, (0, 0), plate_mask)

    cx, cy = S // 2, S // 2

    # 2. Circular milestone progress ring (distinct from on-routine's 3 dots)
    ring_r = int(S * 0.31)
    ring_w = int(S * 0.056)
    bbox = [(cx - ring_r, cy - ring_r), (cx + ring_r, cy + ring_r)]

    # Background track circle
    track_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    t_draw = ImageDraw.Draw(track_layer)
    t_draw.ellipse(bbox, outline=(148, 163, 184, 52), width=ring_w)
    canvas.paste(track_layer, (0, 0), track_layer)

    # Progress arc (~290 degrees clockwise from 12 o'clock)
    start_deg = -90.0
    sweep_deg = 290.0
    end_deg = start_deg + sweep_deg

    # Arc glow
    arc_glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ag_draw = ImageDraw.Draw(arc_glow)
    steps = 160
    for i in range(steps):
        f0 = i / steps
        f1 = (i + 1.5) / steps
        a0 = math.radians(start_deg + sweep_deg * f0)
        a1 = math.radians(start_deg + sweep_deg * min(f1, 1.0))
        x0 = cx + math.cos(a0) * ring_r
        y0 = cy + math.sin(a0) * ring_r
        x1 = cx + math.cos(a1) * ring_r
        y1 = cy + math.sin(a1) * ring_r
        r_c = int(16 * (1 - f0) + 34 * f0)
        g_c = int(185 * (1 - f0) + 211 * f0)
        b_c = int(129 * (1 - f0) + 238 * f0)
        ag_draw.line([(x0, y0), (x1, y1)], fill=(r_c, g_c, b_c, 130), width=int(ring_w * 1.65))
    arc_glow = arc_glow.filter(ImageFilter.GaussianBlur(int(S * 0.025)))
    canvas.paste(arc_glow, (0, 0), arc_glow)

    # Main crisp gradient arc with rounded caps
    arc_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    a_draw = ImageDraw.Draw(arc_layer)
    for i in range(steps):
        f0 = i / steps
        f1 = (i + 1.5) / steps
        a0 = math.radians(start_deg + sweep_deg * f0)
        a1 = math.radians(start_deg + sweep_deg * min(f1, 1.0))
        x0 = cx + math.cos(a0) * ring_r
        y0 = cy + math.sin(a0) * ring_r
        x1 = cx + math.cos(a1) * ring_r
        y1 = cy + math.sin(a1) * ring_r
        r_c = int(16 * (1 - f0) + 34 * f0)
        g_c = int(185 * (1 - f0) + 211 * f0)
        b_c = int(129 * (1 - f0) + 238 * f0)
        a_draw.line([(x0, y0), (x1, y1)], fill=(r_c, g_c, b_c, 255), width=ring_w)

    # Rounded start cap
    sr_rad = math.radians(start_deg)
    sx, sy = cx + math.cos(sr_rad) * ring_r, cy + math.sin(sr_rad) * ring_r
    cap_r = ring_w / 2.0
    a_draw.ellipse([(sx - cap_r, sy - cap_r), (sx + cap_r, sy + cap_r)], fill=(16, 185, 129, 255))

    # Rounded end cap + bright glowing beacon dot
    er_rad = math.radians(end_deg)
    ex, ey = cx + math.cos(er_rad) * ring_r, cy + math.sin(er_rad) * ring_r
    a_draw.ellipse([(ex - cap_r, ey - cap_r), (ex + cap_r, ey + cap_r)], fill=(34, 211, 238, 255))
    canvas.paste(arc_layer, (0, 0), arc_layer)

    # Beacon glow at tip
    tip_glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    tg_draw = ImageDraw.Draw(tip_glow)
    tg_r = int(ring_w * 0.95)
    tg_draw.ellipse([(ex - tg_r, ey - tg_r), (ex + tg_r, ey + tg_r)], fill=(165, 243, 252, 180))
    tip_glow = tip_glow.filter(ImageFilter.GaussianBlur(int(S * 0.018)))
    canvas.paste(tip_glow, (0, 0), tip_glow)

    tip_core = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    tc_draw = ImageDraw.Draw(tip_core)
    core_r = int(ring_w * 0.34)
    tc_draw.ellipse([(ex - core_r, ey - core_r), (ex + core_r, ey + core_r)], fill=(255, 255, 255, 255))
    canvas.paste(tip_core, (0, 0), tip_core)

    # 3. Center Temptation-Defense Shield
    shield_w = int(S * 0.32)
    shield_h = int(S * 0.36)

    # Shield shadow
    sh_shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ss_draw = ImageDraw.Draw(sh_shadow)
    draw_rounded_shield(ss_draw, cx, cy + 20, shield_w, shield_h, fill=(0, 0, 0, 165))
    sh_shadow = sh_shadow.filter(ImageFilter.GaussianBlur(int(S * 0.025)))
    canvas.paste(sh_shadow, (0, 0), sh_shadow)

    # Shield body with gradient mask
    sh_mask = Image.new("L", (S, S), 0)
    draw_rounded_shield(ImageDraw.Draw(sh_mask), cx, cy + 4, shield_w, shield_h, fill=255)
    sh_grad = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sg_draw = ImageDraw.Draw(sh_grad)
    y_top = int(cy - shield_h * 0.5)
    y_bot = int(cy + shield_h * 0.55)
    for y in range(y_top, y_bot):
        t = (y - y_top) / max(1, (y_bot - y_top))
        r_c = int(52 * (1 - t) + 13 * t)
        g_c = int(211 * (1 - t) + 148 * t)
        b_c = int(153 * (1 - t) + 136 * t)
        sg_draw.line([(cx - shield_w, y), (cx + shield_w, y)], fill=(r_c, g_c, b_c, 255))
    canvas.paste(sh_grad, (0, 0), sh_mask)

    # Shield crisp rim highlight
    rim_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw_rounded_shield(
        ImageDraw.Draw(rim_layer),
        cx,
        cy + 4,
        shield_w - int(S * 0.008),
        shield_h - int(S * 0.008),
        fill=(0, 0, 0, 0),
        outline=(236, 253, 245, 200),
        outline_width=int(S * 0.011),
    )
    canvas.paste(rim_layer, (0, 0), rim_layer)

    # Inner crisp diamond spark / self-control emblem inside the shield
    emblem = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    em_draw = ImageDraw.Draw(emblem)
    scy = cy + 6
    sr = int(S * 0.078)
    em_draw.polygon(
        [
            (cx, scy - sr),
            (cx + int(sr * 0.34), scy - int(sr * 0.34)),
            (cx + sr, scy),
            (cx + int(sr * 0.34), scy + int(sr * 0.34)),
            (cx, scy + sr),
            (cx - int(sr * 0.34), scy + int(sr * 0.34)),
            (cx - sr, scy),
            (cx - int(sr * 0.34), scy - int(sr * 0.34)),
        ],
        fill=(255, 255, 255, 250),
    )
    # Small secondary gold sparkle dot at top-right of shield
    sx2, sy2 = cx + int(S * 0.115), cy - int(S * 0.115)
    sp_r2 = int(S * 0.022)
    em_draw.polygon(
        [
            (sx2, sy2 - sp_r2),
            (sx2 + int(sp_r2 * 0.42), sy2),
            (sx2, sy2 + sp_r2),
            (sx2 - int(sp_r2 * 0.42), sy2),
        ],
        fill=(251, 191, 36, 245),
    )
    em_draw.polygon(
        [
            (sx2 - sp_r2, sy2),
            (sx2, sy2 + int(sp_r2 * 0.42)),
            (sx2 + sp_r2, sy2),
            (sx2, sy2 - int(sp_r2 * 0.42)),
        ],
        fill=(251, 191, 36, 245),
    )
    canvas.paste(emblem, (0, 0), emblem)

    return canvas.resize((output_size, output_size), Image.Resampling.LANCZOS)


if __name__ == "__main__":
    os.makedirs(r"c:\src\On-Fast\assets\icon", exist_ok=True)
    os.makedirs(r"c:\src\On-Fast\imgs", exist_ok=True)

    icon_1024 = create_app_icon(1024)
    icon_512 = icon_1024.resize((512, 512), Image.Resampling.LANCZOS)

    out_1024 = r"c:\src\On-Fast\assets\icon\app_icon.png"
    out_512 = r"c:\src\On-Fast\imgs\app_icon_512.png"
    icon_1024.save(out_1024, "PNG", optimize=True)
    icon_512.save(out_512, "PNG", optimize=True)
    print(f"Generated: {out_1024} (1024x1024) and {out_512} (512x512)")

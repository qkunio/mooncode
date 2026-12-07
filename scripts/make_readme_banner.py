#!/usr/bin/env python3
"""生成 GitHub README 头图（中/英 × 浅/深色，2400×840）。

用法：python3 scripts/make_readme_banner.py [输出目录]
默认输出到 assets/banner-en-{light,dark}.png 与 assets/banner-{light,dark}.png。

依赖仓库内已有的 App Store 成品图（marketing/appstore/iphone-1.png 与 duo-inner-1.png）
中提取纯屏幕内容，并复用 App 内统一的 KimiFace 几何与 SF Pro / PingFang 排版。
"""
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_screenshots import find_pingfang  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SF = "/System/Library/Fonts/SFNS.ttf"
PF_MEDIUM = 7  # PingFang SC Medium

W, H = 2400, 840
CARD_RADIUS = 44

# 从 marketing/appstore/ 中对应成品图精准裁出屏幕区域（无蓝色背景渗边）
IPHONE_SRC = ROOT / "marketing/appstore/iphone-1.png"
IPHONE_CROP = (150, 466, 1134, 2604)  # 984×2138
IPHONE_CORNER = 104

DUO_SRC = ROOT / "marketing/appstore/duo-inner-1.png"
DUO_CROP = (376, 395, 2476, 1872)  # 2100×1477
DUO_CORNER = 100


def sf(size, weight=760):
    f = ImageFont.truetype(SF, size)
    f.set_variation_by_axes([100, 96, 400, weight])
    return f


def pingfang(size, index=PF_MEDIUM):
    return ImageFont.truetype(find_pingfang(), size, index=index)


def lerp(a, b, t):
    return a + (b - a) * t


def diagonal_gradient(size, top_left, mid, bottom_right):
    """低分辨率生成平滑三段对角渐变再高质量放大。"""
    sw, sh = 240, 84
    img = Image.new("RGB", (sw, sh))
    px = img.load()
    for y in range(sh):
        ty = y / (sh - 1)
        for x in range(sw):
            tx = x / (sw - 1)
            t = 0.65 * tx + 0.35 * ty
            if t < 0.5:
                u = t / 0.5
                c = tuple(round(lerp(a, b, u)) for a, b in zip(top_left, mid))
            else:
                u = (t - 0.5) / 0.5
                c = tuple(round(lerp(a, b, u)) for a, b in zip(mid, bottom_right))
            px[x, y] = c
    return img.resize(size, Image.BICUBIC).convert("RGBA")


def radial_glow(size, center, rx, ry, color, max_alpha):
    """柔和椭圆径向光晕（按 1/4 分辨率绘制并放大，平滑无色带）。"""
    scale = 4
    sw, sh = size[0] // scale, size[1] // scale
    cx, cy = center[0] / scale, center[1] / scale
    srx, sry = rx / scale, ry / scale
    layer = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
    px = layer.load()
    r, g, b = color
    for y in range(sh):
        dy = (y - cy) / sry
        dy2 = dy * dy
        if dy2 >= 1.0:
            continue
        for x in range(sw):
            dx = (x - cx) / srx
            d2 = dx * dx + dy2
            if d2 < 1.0:
                falloff = (1.0 - d2) ** 2.4
                a = round(max_alpha * falloff)
                if a > 0:
                    px[x, y] = (r, g, b, a)
    return layer.resize(size, Image.BICUBIC)


def draw_dot_grid(canvas, color, max_alpha):
    """极淡的径向渐隐点阵，仅作为浅色底的细微纹理。"""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    step = 40
    cx, cy = W * 0.45, H * 0.5
    for y in range(step, H, step):
        for x in range(step, W, step):
            nx = (x - cx) / (W * 0.52)
            ny = (y - cy) / (H * 0.62)
            dist = math.hypot(nx, ny)
            if dist >= 1.0:
                continue
            a = round(max_alpha * ((1.0 - dist) ** 1.6))
            if a > 1:
                d.ellipse((x - 2, y - 2, x + 2, y + 2), fill=color + (a,))
    canvas.alpha_composite(layer)


def draw_stars(canvas):
    """深色底上的克制星空微粒（参考 make_promo_video.py）。"""
    rng = random.Random(202612)
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(44):
        x = rng.uniform(50, W - 50)
        y = rng.uniform(40, H - 40)
        # 避开左侧文字核心区
        if 100 < x < 1020 and 160 < y < 700:
            continue
        r = rng.choice([1.4, 1.8, 2.2, 2.8])
        alpha = rng.randint(45, 165)
        tint = rng.choice([(255, 255, 255), (186, 224, 255), (210, 232, 255)])
        d.ellipse((x - r, y - r, x + r, y + r), fill=tint + (alpha,))
    canvas.alpha_composite(layer)


def make_kimiface(unit, face_color, eye_color):
    """App 内 KimiFace 统一几何：24×16、圆角 2.3、眼睛 3×4.5、间距 6、偏移 (2.7, -2.8)。"""
    ss = 4
    u = unit * ss
    w, h = round(24 * u), round(16 * u)
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, w - 1, h - 1), round(2.3 * u), fill=face_color + (255,))
    cx, cy = w / 2 + 2.7 * u, h / 2 - 2.8 * u
    for side in (-1, 1):
        ex = cx + 4.5 * u * side
        d.rectangle(
            (ex - 1.5 * u, cy - 2.25 * u, ex + 1.5 * u, cy + 2.25 * u),
            fill=eye_color + (255,),
        )
    return img.resize((round(24 * unit), round(16 * unit)), Image.LANCZOS)


def make_device(src_path, crop_box, src_corner, screen_w, bezel, rim_color):
    """提取干净屏幕并套上超采样精致深色金属边框。"""
    raw = Image.open(src_path).convert("RGB").crop(crop_box)
    scale = screen_w / raw.width
    screen_h = round(raw.height * scale)
    screen = raw.resize((screen_w, screen_h), Image.LANCZOS)

    inner_r = round(src_corner * scale)
    outer_r = inner_r + bezel
    fw, fh = screen_w + bezel * 2, screen_h + bezel * 2

    # 2x 超采样绘制边框与圆角蒙版，边缘顺滑无锯齿
    ss = 2
    frame_hi = Image.new("RGBA", (fw * ss, fh * ss), (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame_hi)
    fd.rounded_rectangle((0, 0, fw * ss - 1, fh * ss - 1), outer_r * ss, fill=(18, 18, 22, 255))
    fd.rounded_rectangle(
        (2, 2, fw * ss - 3, fh * ss - 3),
        max(1, outer_r * ss - 2),
        outline=rim_color,
        width=3,
    )
    frame = frame_hi.resize((fw, fh), Image.LANCZOS)

    mask_hi = Image.new("L", (screen_w * ss, screen_h * ss), 0)
    ImageDraw.Draw(mask_hi).rounded_rectangle(
        (0, 0, screen_w * ss - 1, screen_h * ss - 1), inner_r * ss, fill=255
    )
    mask = mask_hi.resize((screen_w, screen_h), Image.LANCZOS)

    frame.paste(screen, (bezel, bezel), mask)
    return frame, outer_r


def composite_shadow(canvas, x, y, w, h, radius, dy, blur, color):
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(
        (x, y + dy, x + w, y + h + dy), radius, fill=color
    )
    canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)))


def draw_rounded_rect_aa(size, box, radius, fill=None, outline=None, width=2):
    ss = 2
    layer = Image.new("RGBA", (size[0] * ss, size[1] * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    sb = tuple(v * ss for v in box)
    d.rounded_rectangle(sb, radius * ss, fill=fill, outline=outline, width=width * ss)
    return layer.resize(size, Image.LANCZOS)


def render_banner(dark: bool, lang: str = "zh") -> Image.Image:
    if dark:
        canvas = diagonal_gradient((W, H), (11, 16, 32), (14, 22, 43), (9, 14, 26))
        canvas.alpha_composite(radial_glow((W, H), (1760, 440), 760, 520, (26, 136, 255), 58))
        canvas.alpha_composite(radial_glow((W, H), (2180, 740), 540, 380, (139, 92, 246), 34))
        canvas.alpha_composite(radial_glow((W, H), (260, 220), 460, 320, (26, 136, 255), 32))
        draw_stars(canvas)
        kimi = (43, 146, 255)
        face_blue = (26, 136, 255)
        code_color = (255, 255, 255)
        sub_color = (203, 213, 225)
        rim_back = (118, 126, 146, 165)
        rim_front = (138, 146, 168, 210)
        shadow_back = (0, 0, 0, 150)
        shadow_front = (0, 0, 0, 185)
        card_border = (255, 255, 255, 28)
    else:
        canvas = diagonal_gradient((W, H), (249, 252, 255), (242, 248, 255), (233, 243, 255))
        canvas.alpha_composite(radial_glow((W, H), (1760, 450), 780, 520, (23, 131, 255), 34))
        canvas.alpha_composite(radial_glow((W, H), (260, 230), 460, 320, (56, 160, 255), 22))
        draw_dot_grid(canvas, (23, 131, 255), 24)
        kimi = (23, 131, 255)
        face_blue = (23, 131, 255)
        code_color = (15, 23, 42)
        sub_color = (71, 85, 105)
        rim_back = (100, 106, 118, 200)
        rim_front = (116, 122, 134, 230)
        shadow_back = (12, 42, 96, 52)
        shadow_front = (10, 36, 88, 76)
        card_border = (23, 131, 255, 34)

    # ── 右侧真实设备预览：后景 iPhone Duo 双栏 + 前景完整 iPhone 对话 ──
    duo, duo_r = make_device(DUO_SRC, DUO_CROP, DUO_CORNER, screen_w=876, bezel=15, rim_color=rim_back)
    duo_x, duo_y = 1182, 108
    composite_shadow(canvas, duo_x, duo_y, duo.width, duo.height, duo_r, dy=22, blur=40, color=shadow_back)
    canvas.alpha_composite(duo, (duo_x, duo_y))

    # 完整展示 iPhone（含底部 Liquid Glass 输入栏），干净遮住后景 Duo 右侧多余留白与半露按钮
    phone, phone_r = make_device(IPHONE_SRC, IPHONE_CROP, IPHONE_CORNER, screen_w=342, bezel=11, rim_color=rim_front)
    phone_x, phone_y = 1874, 36
    composite_shadow(canvas, phone_x, phone_y, phone.width, phone.height, phone_r, dy=22, blur=42, color=shadow_front)
    canvas.alpha_composite(phone, (phone_x, phone_y))

    # ── 左侧品牌排版区 ──
    left = 148
    mark = make_kimiface(unit=5.8, face_color=face_blue, eye_color=(255, 255, 255))
    word_font = sf(144, 780)
    if lang == "en":
        subtitle = "Native iOS Remote Control for Kimi Code"
        sub_font = sf(40, 500)
    else:
        subtitle = "Kimi Code 原生 iOS 远程控制客户端"
        sub_font = pingfang(42, PF_MEDIUM)

    gap1, gap2 = 48, 30
    wb = word_font.getbbox("Moon Code", anchor="ls")
    word_h = wb[3] - wb[1]
    sb = sub_font.getbbox(subtitle, anchor="lt")
    sub_h = sb[3] - sb[1]

    total_h = mark.height + gap1 + word_h + gap2 + sub_h
    y = round((H - total_h) / 2)

    # 1) KimiFace 标志 + 柔和蓝影
    composite_shadow(
        canvas,
        left,
        y,
        mark.width,
        mark.height,
        round(2.3 * 5.8),
        dy=12,
        blur=24,
        color=(23, 131, 255, 95 if dark else 68),
    )
    canvas.alpha_composite(mark, (left, y))
    y += mark.height + gap1 - wb[1]

    # 2) Moon Code 字标（带空格，与 App 内一致）
    draw = ImageDraw.Draw(canvas)
    moon_w = word_font.getlength("Moon")
    draw.text((left - 4, y), "Moon", font=word_font, fill=kimi, anchor="ls")
    draw.text((left - 4 + moon_w, y), " Code", font=word_font, fill=code_color, anchor="ls")
    y += wb[3] + gap2

    # 3) 一句话定位
    draw.text((left, y), subtitle, font=sub_font, fill=sub_color, anchor="lt")

    # ── 整体圆角裁剪 + 细微内描边 ──
    ss = 2
    mask_hi = Image.new("L", (W * ss, H * ss), 0)
    ImageDraw.Draw(mask_hi).rounded_rectangle(
        (0, 0, W * ss - 1, H * ss - 1), CARD_RADIUS * ss, fill=255
    )
    card_mask = mask_hi.resize((W, H), Image.LANCZOS)

    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.paste(canvas, (0, 0), card_mask)

    border_layer = draw_rounded_rect_aa(
        (W, H), (1, 1, W - 2, H - 2), CARD_RADIUS - 1, fill=None, outline=card_border, width=2
    )
    out.alpha_composite(border_layer)
    return out


def main():
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "assets"
    out_dir.mkdir(parents=True, exist_ok=True)
    variants = [
        ("banner-en-light.png", False, "en"),
        ("banner-en-dark.png", True, "en"),
        ("banner-light.png", False, "zh"),
        ("banner-dark.png", True, "zh"),
    ]
    for name, dark, lang in variants:
        path = out_dir / name
        render_banner(dark, lang).save(path, optimize=True)
        print("wrote", path, f"({path.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()

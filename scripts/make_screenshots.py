#!/usr/bin/env python3
"""App Store 宣传图：把模拟器原始截图套上设备边框，配蓝底大标题。

用法：python3 scripts/make_screenshots.py <原始截图目录> <输出目录>
原始截图用体验模式在模拟器里拍（xcrun simctl io <udid> screenshot xxx.png），文件名见下方 SHOTS。
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

def find_pingfang():
    candidates = sorted(
        Path("/System/Library/AssetsV2").glob(
            "com_apple_MobileAsset_Font*/*.asset/AssetData/PingFang.ttc"
        ),
        reverse=True,
    )
    if candidates:
        return str(candidates[0])
    raise FileNotFoundError("PingFang.ttc not found under /System/Library/AssetsV2")


def __getattr__(name):
    """兼容其他营销脚本 `from make_screenshots import PINGFANG`，按需懒解析字体路径。"""
    if name == "PINGFANG":
        value = find_pingfang()
        globals()["PINGFANG"] = value
        return value
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")


SC_SEMIBOLD = 11

# 纯色蓝底：App 的 AccentColor 浅色值 (23, 131, 255) 掺 15% 白，稍淡一些；白字标题
KIMI = (58, 150, 255)
TITLE = (255, 255, 255)

# (原始截图文件名, 标题)
SHOTS = {
    "iphone": [
        ("chat.png", "随时随地 指挥 Agent"),
        ("devices.png", "多台电脑 一手掌握"),
        ("model.png", "多款模型 随心切换"),
        ("thinking.png", "思考强度 一拉到顶"),
        ("usage.png", "上下文与用量 一目了然"),
        ("files.png", "项目文件 随手翻看"),
        ("welcome.png", "桌面端、CLI 都能接入"),
    ],
}
SHOTS["ipad"] = SHOTS["iphone"]
SHOTS["duo-outer"] = SHOTS["iphone"]
SHOTS["duo-inner"] = SHOTS["iphone"]

# 输出名 → 用哪组原始截图、画布尺寸（App Store Connect 要求）、设备屏幕在画布里的宽度、
# 屏幕圆角（按原始截图像素；支持单值或 (左上, 右上, 右下, 左下)）、标题字号
DEVICES = {
    # iPhone 6.5 英寸栏
    "iphone": dict(raw="iphone", canvas=(1284, 2778), screen_w=984, corner=168, bezel=26, title=107),
    # iPhone 6.1 / 6.3 英寸栏（只收 1206×2622 或 1179×2556）
    "iphone-6.3": dict(raw="iphone", canvas=(1206, 2622), screen_w=924, corner=168, bezel=24, title=100),
    # iPhone Duo 外屏（1398×2034，左侧为铰链边，左右圆角不对称）
    "duo-outer": dict(raw="duo-outer", canvas=(1398, 2034), screen_w=1040, corner=(24, 177, 177, 24), bezel=26, title=96),
    # iPhone Duo 内屏（App Store Connect 支持竖屏 2007×2853 或横屏 2853×2007；
    # DeviceHub 默认 Open 态为横屏 2853×2007，compose 会按原图方向自动选用对应规格）
    "duo-inner": dict(
        raw="duo-inner",
        canvas=(2007, 2853),
        screen_w=1540,
        corner=165,
        bezel=38,
        title=132,
        landscape=dict(canvas=(2853, 2007), screen_w=2100, corner=165, bezel=34, title=120),
    ),
    # iPad 13 英寸栏
    "ipad": dict(raw="ipad", canvas=(2064, 2752), screen_w=1584, corner=72, bezel=40, title=132),
}


def font(size, index):
    return ImageFont.truetype(find_pingfang(), size, index=index)


def background(size):
    return Image.new("RGB", size, KIMI)


def normalize_corners(corner, scale, extra=0):
    if isinstance(corner, tuple):
        return tuple(round(c * scale) + extra for c in corner)
    r = round(corner * scale) + extra
    return (r, r, r, r)


def draw_rounded_box(image, box, radii, *, fill=None, outline=None, width=1):
    tl, tr, br, bl = radii
    if tl == tr == br == bl:
        ImageDraw.Draw(image).rounded_rectangle(box, tl, fill=fill, outline=outline, width=width)
        return
    # Pillow rounded_rectangle 仅支持统一半径；左右各自按对应圆角整框绘制后从中线拼接成独立图层再叠加。
    x0, y0, x1, y1 = box
    mid = (x0 + x1) // 2
    blank = 0 if image.mode == "L" else (0, 0, 0, 0)
    left_img = Image.new(image.mode, image.size, blank)
    right_img = Image.new(image.mode, image.size, blank)
    ImageDraw.Draw(left_img).rounded_rectangle(box, max(tl, bl), fill=fill, outline=outline, width=width)
    ImageDraw.Draw(right_img).rounded_rectangle(box, max(tr, br), fill=fill, outline=outline, width=width)
    combined = Image.new(image.mode, image.size, blank)
    combined.paste(left_img.crop((0, 0, mid, image.height)), (0, 0))
    combined.paste(right_img.crop((mid, 0, image.width, image.height)), (mid, 0))
    if image.mode == "RGBA":
        image.alpha_composite(combined)
    else:
        image.paste(combined)


def rounded_mask(size, radii):
    mask = Image.new("L", size, 0)
    draw_rounded_box(mask, (0, 0, size[0] - 1, size[1] - 1), radii, fill=255)
    return mask


def hide_resize_grip(shot):
    """iPadOS 26 模拟器截图右下角带窗口缩放把手，用旁边的底色盖掉。"""
    shot = shot.convert("RGB")
    w, h = shot.size
    # 逐行取把手左边的底色往右延，保留输入框阴影的渐变，不留方块
    draw = ImageDraw.Draw(shot)
    for y in range(h - 58, h):
        draw.line((w - 66, y, w, y), fill=shot.getpixel((w - 70, y)))
    return shot


def framed(shot, screen_w, corner, bezel):
    scale = screen_w / shot.width
    screen = shot.convert("RGB").resize((screen_w, round(shot.height * scale)), Image.LANCZOS)
    inner_radii = normalize_corners(corner, scale)
    outer_radii = normalize_corners(corner, scale, extra=bezel)
    w, h = screen.width + bezel * 2, screen.height + bezel * 2
    frame = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw_rounded_box(frame, (0, 0, w - 1, h - 1), outer_radii, fill=(18, 18, 20, 255))
    # 边框外沿一圈细高光，像金属中框
    draw_rounded_box(
        frame,
        (1, 1, w - 2, h - 2),
        tuple(max(0, r - 1) for r in outer_radii),
        outline=(90, 90, 96, 255),
        width=3,
    )
    frame.paste(screen, (bezel, bezel), rounded_mask(screen.size, inner_radii))
    return frame


def resolve_spec(spec, shot):
    if shot.width > shot.height and "landscape" in spec:
        return {**spec, **spec["landscape"]}
    return spec


def compose(kind, raw_dir, out_dir):
    base_spec = DEVICES[kind]
    for i, (name, title) in enumerate(SHOTS[base_spec["raw"]], 1):
        shot = Image.open(raw_dir / name)
        spec = resolve_spec(base_spec, shot)
        cw, ch = spec["canvas"]
        title_font = font(spec["title"], SC_SEMIBOLD)
        canvas = background((cw, ch)).convert("RGBA")
        draw = ImageDraw.Draw(canvas)
        title_y = round(ch * 0.075)
        # 苹方最粗就是 Semibold；别用描边假加粗，笔画端头会变圆、发糊
        draw.text((cw / 2, title_y), title, font=title_font, fill=TITLE, anchor="mt")

        if spec["raw"] == "ipad":
            shot = hide_resize_grip(shot)
        device = framed(shot, spec["screen_w"], spec["corner"], spec["bezel"])
        x = (cw - device.width) // 2
        y = title_y + title_font.size + round(ch * 0.045)
        # 阴影
        shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle(
            (x, y + 30, x + device.width, y + device.height + 30), 180, fill=(0, 30, 90, 110)
        )
        canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(50)))
        canvas.alpha_composite(device, (x, y))

        out = out_dir / f"{kind}-{i}.png"
        canvas.convert("RGB").save(out)
        print(out, canvas.size, "device bottom", y + device.height)


def main():
    raw_dir, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)
    for kind, spec in DEVICES.items():
        if (raw_dir / spec["raw"]).is_dir():
            compose(kind, raw_dir / spec["raw"], out_dir)


if __name__ == "__main__":
    main()

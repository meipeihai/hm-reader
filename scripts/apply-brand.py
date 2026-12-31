#!/usr/bin/env python3
"""Bake a custom launcher icon and app name into the HarmonyOS project.

HarmonyOS does not allow a normal (side-loaded) app to replace its launcher icon or
label at runtime, so this script writes the new artwork and strings into AppScope and
entry resources. After running it, rebuild and reinstall the HAP.

Usage:
    python3 scripts/apply-brand.py --icon path/to/icon.png --name "我的阅读"
Requires: Python 3 + Pillow (pip install pillow).
"""
import argparse
import io
import json
import os
import sys

try:
    from PIL import Image, ImageDraw, ImageEnhance, ImageFilter
except ImportError:
    print("缺少 Pillow，请先执行 pip install pillow", file=sys.stderr)
    sys.exit(1)

SIZE = 1024
FOREGROUND_SIZE = 704
FOREGROUND_OFFSET = (SIZE - FOREGROUND_SIZE) // 2
MAX_NAME_LENGTH = 12
APP_ID = "com.duskglow.reader"


def parse_args():
    parser = argparse.ArgumentParser(description="将自定义桌面图标与应用名称写入 HarmonyOS 工程资源")
    parser.add_argument("--icon", help="图标图片路径（PNG/JPG，建议正方形）")
    parser.add_argument("--name", help=f"桌面显示名称（1-{MAX_NAME_LENGTH} 个字符）")
    parser.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                        help="工程根目录（默认脚本所在目录的上一级）")
    return parser.parse_args()


def clean_name(value):
    if value is None:
        return None
    cleaned = "".join(ch for ch in value if ord(ch) >= 32).strip()
    if not cleaned:
        raise ValueError("应用名称不能为空")
    if len(cleaned) > MAX_NAME_LENGTH:
        raise ValueError(f"应用名称最多 {MAX_NAME_LENGTH} 个字符")
    return cleaned


def square_crop(image):
    width, height = image.size
    side = min(width, height)
    left = (width - side) // 2
    top = (height - side) // 2
    return image.crop((left, top, left + side, top + side))


def average_color(image):
    """Average only visible pixels so transparent logos do not darken the background."""
    small = image.convert("RGBA").resize((64, 64), Image.LANCZOS)
    red = green = blue = count = 0
    for r, g, b, a in small.getdata():
        if a > 32:
            red += r
            green += g
            blue += b
            count += 1
    if count == 0:
        return 120, 120, 128
    return red // count, green // count, blue // count


def build_foreground(image):
    """Returns a 1024px transparent foreground with a padded, rounded 704px icon."""
    alpha = image.getchannel("A")
    transparent_logo = alpha.getextrema()[0] < 250
    if transparent_logo:
        mask = alpha.point(lambda value: 255 if value > 8 else 0)
        box = mask.getbbox()
        content = image.crop(box) if box else image
        side = max(content.size)
        square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        square.paste(content, ((side - content.width) // 2, (side - content.height) // 2), content)
    else:
        square = square_crop(image)
    icon = square.resize((FOREGROUND_SIZE, FOREGROUND_SIZE), Image.LANCZOS)
    mask = Image.new("L", (FOREGROUND_SIZE, FOREGROUND_SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, FOREGROUND_SIZE - 1, FOREGROUND_SIZE - 1], radius=164, fill=255)
    foreground = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    foreground.paste(icon, (FOREGROUND_OFFSET, FOREGROUND_OFFSET), mask)
    return foreground, transparent_logo


def build_layers(image):
    foreground, transparent_logo = build_foreground(image)
    if transparent_logo:
        color = average_color(image.convert("RGB"))
        background = Image.new("RGB", (SIZE, SIZE), color)
    else:
        blurred = square_crop(image.convert("RGB")).resize((SIZE, SIZE), Image.LANCZOS)
        blurred = blurred.filter(ImageFilter.GaussianBlur(44))
        background = ImageEnhance.Brightness(blurred).enhance(0.78)
    preview = background.convert("RGBA")
    preview.alpha_composite(foreground)
    return background.convert("RGB"), foreground, preview.convert("RGB")


def write_png(path, image):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    buffer = io.BytesIO()
    image.save(buffer, format="PNG", optimize=True)
    with open(path, "wb") as handle:
        handle.write(buffer.getvalue())


def update_strings(path, replacements):
    if not os.path.exists(path):
        return
    with open(path, "r", encoding="utf-8") as handle:
        data = json.load(handle)
    changed = False
    for item in data.get("string", []):
        if item.get("name") in replacements:
            item["value"] = replacements[item["name"]]
            changed = True
    if changed:
        with open(path, "w", encoding="utf-8") as handle:
            json.dump(data, handle, ensure_ascii=False, indent=2)
            handle.write("\n")


def main():
    args = parse_args()
    root = os.path.abspath(args.root)
    if not os.path.isdir(os.path.join(root, "AppScope")):
        print(f"未找到 HarmonyOS 工程：{root}", file=sys.stderr)
        return 1
    try:
        name = clean_name(args.name)
    except ValueError as error:
        print(str(error), file=sys.stderr)
        return 1
    if not args.icon and not name:
        print("至少提供 --icon 或 --name 之一", file=sys.stderr)
        return 1

    if args.icon:
        icon_path = os.path.abspath(args.icon)
        if not os.path.isfile(icon_path):
            print(f"找不到图标图片：{icon_path}", file=sys.stderr)
            return 1
        try:
            with Image.open(icon_path) as source:
                source.load()
                image = source.convert("RGBA")
        except Exception as error:  # noqa: BLE001 - report a readable message to the user
            print(f"无法读取图片：{error}", file=sys.stderr)
            return 1
        if image.width < 64 or image.height < 64:
            print("图片尺寸过小，请使用至少 64×64 的图片", file=sys.stderr)
            return 1
        background, foreground, preview = build_layers(image)
        media = os.path.join(root, "AppScope", "resources", "base", "media")
        write_png(os.path.join(media, "background.png"), background)
        write_png(os.path.join(media, "foreground.png"), foreground)
        write_png(os.path.join(media, "app_icon.png"), preview)
        print(f"已写入桌面图标与启动图标：{media}")

    if name:
        update_strings(os.path.join(root, "AppScope", "resources", "base", "element", "string.json"),
                       {"app_name": name})
        for locale in ("base", "zh_CN", "en_US"):
            update_strings(
                os.path.join(root, "entry", "src", "main", "resources", locale, "element", "string.json"),
                {"EntryAbility_label": name})
        print(f"已写入应用名称：{name}")

    print("下一步：重新构建并覆盖安装，例如：")
    print("  hvigorw assembleHap --no-daemon -p buildMode=release")
    return 0


if __name__ == "__main__":
    sys.exit(main())

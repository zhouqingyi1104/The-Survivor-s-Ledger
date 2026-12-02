"""印两张供废墟书册共用的内页。上半张为簿页，下半张为回春堂方笺。"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[2]
FONT = ROOT / "assets/fonts/LXGWWenKai-Regular.ttf"
OUTPUT = ROOT / "assets/materials/field_folios.png"
WIDTH, HEIGHT = 640, 384


def spread(columns, seal):
    page = Image.new("RGB", (WIDTH, HEIGHT))
    draw = ImageDraw.Draw(page)
    for x in range(WIDTH):
        margin = min(1, min(x, WIDTH - 1 - x) / 30)
        fold = max(0, 1 - abs(x - WIDTH / 2) / 24)
        shade = round(8 * (1 - margin) + 17 * fold)
        draw.line((x, 0, x, HEIGHT), fill=(222 - shade, 207 - shade, 174 - shade))
    title = ImageFont.truetype(str(FONT), 32)
    regular = ImageFont.truetype(str(FONT), 24)
    for left in (22, 342):
        draw.rectangle((left, 22, left + 273, 354), outline="#aa826d", width=2)
        for x in range(left + 45, left + 273, 45):
            draw.line((x, 22, x, 354), fill="#bf9e83", width=1)
    for x, y, line, heading in columns:
        for char in line:
            draw.text((x, y), char, font=title if heading else regular, fill="#53473c")
            y += 36 if heading else 27
    draw.rectangle((64, 248, 107, 291), outline="#a44e39", width=3)
    draw.text((68, 249), seal, font=title, fill="#9e493b")
    return page


def main():
    ledger = spread([(563, 42, "收存簿", True), (485, 51, "留底", False),
                     (438, 53, "交来", False), (250, 43, "复核", False),
                     (207, 57, "经手", False), (117, 67, "年月日", False)], "记")
    prescription = spread([(563, 42, "回春堂", True), (485, 54, "方笺留底", False),
                           (395, 78, "初诊", False), (250, 52, "复诊", False),
                           (160, 70, "另纸附记", False)], "存")
    atlas = Image.new("RGB", (WIDTH, HEIGHT * 2))
    atlas.paste(ledger, (0, 0))
    atlas.paste(prescription, (0, HEIGHT))
    atlas.save(OUTPUT, optimize=True)


if __name__ == "__main__":
    main()

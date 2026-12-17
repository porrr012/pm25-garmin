"""Make the vivoactive 5's number fonts from Roboto Regular.

The Forerunner 170 draws its number fonts in Roboto Regular; the vivoactive 5
has no Roboto, so the app bundles the digits 0-9 for it, at the same pixel
sizes as the Forerunner's numberMedium and numberMild.

Writes BMFont text files (.fnt) and one .png page each into
resources-vivoactive5/fonts/. Run from the repository root:

    python3 tools/make_number_fonts.py /path/to/Roboto-Regular.ttf

Roboto is licensed under the Apache License 2.0 (see NOTICE).
"""
import os
import sys

from PIL import Image, ImageFont

# Font id, Roboto pixel size. 91/68 px give the same digit widths and line
# heights as the Forerunner 170's numberMedium/numberMild (51/38 px for "0").
SIZES = [("NumMedium", 91), ("NumMild", 68)]
CHARS = "0123456789"
OUT = os.path.join("resources-vivoactive5", "fonts")


def make(ttf, name, size):
    font = ImageFont.truetype(ttf, size)
    ascent, descent = font.getmetrics()
    glyphs = []
    for ch in CHARS:
        # Draw on a roomy canvas with the baseline at a known row, then crop to ink.
        canvas = Image.new("L", (size * 2, ascent + descent + 20), 0)
        from PIL import ImageDraw
        ImageDraw.Draw(canvas).text((size // 2, 10 + ascent), ch, font=font, fill=255, anchor="ls")
        box = canvas.getbbox()
        ink = canvas.crop(box)
        glyphs.append({
            "ch": ch,
            "img": ink,
            "xoffset": box[0] - size // 2,
            "yoffset": box[1] - 10,          # from the top of the line
            "xadvance": round(font.getlength(ch)),
        })

    pad = 2
    width = sum(g["img"].width + pad for g in glyphs) + pad
    height = max(g["img"].height for g in glyphs) + pad * 2
    page = Image.new("RGBA", (width, height), (255, 255, 255, 0))
    x = pad
    for g in glyphs:
        white = Image.new("RGBA", g["img"].size, (255, 255, 255, 255))
        white.putalpha(g["img"])
        page.paste(white, (x, pad))
        g["x"], g["y"] = x, pad
        x += g["img"].width + pad

    png = name.lower() + ".png"
    page.save(os.path.join(OUT, png))
    lines = [
        'info face="Roboto" size=%d bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=0,0' % size,
        "common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0" % (ascent + descent, ascent, width, height),
        'page id=0 file="%s"' % png,
        "chars count=%d" % len(glyphs),
    ]
    for g in glyphs:
        lines.append("char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15" % (
            ord(g["ch"]), g["x"], g["y"], g["img"].width, g["img"].height, g["xoffset"], g["yoffset"], g["xadvance"]))
    with open(os.path.join(OUT, name.lower() + ".fnt"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("%s: %d px, line height %d, page %dx%d" % (name, size, ascent + descent, width, height))


def main():
    ttf = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    for name, size in SIZES:
        make(ttf, name, size)


if __name__ == "__main__":
    main()

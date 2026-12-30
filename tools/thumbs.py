"""Draws Hailstone/Art/ThumbUp.tga and ThumbDown.tga (our own art: the game has no thumb)."""
import os
from PIL import Image, ImageDraw, ImageFilter
S = 1024
m = Image.new('L', (S, S), 0); d = ImageDraw.Draw(m)
def bar(x0, y0, x1, y1, r): d.rounded_rectangle([x0, y0, x1, y1], r, fill=255)
d.polygon([(330, 470), (470, 330), (500, 130), (560, 90), (640, 130), (670, 230), (640, 400), (640, 860), (330, 860)], fill=255)  # thumb and palm
d.ellipse([500, 84, 672, 290], fill=255)
for i, right in enumerate((900, 910, 890, 840)): bar(560, 400 + i * 118, right, 505 + i * 118, 52)  # fingers
d.rectangle([330, 470, 640, 860], fill=255)
bar(120, 450, 285, 890, 36)  # cuff
m = m.filter(ImageFilter.GaussianBlur(10)).point(lambda v: 255 if v > 127 else 0)
lines = Image.new('L', (S, S), 0); l = ImageDraw.Draw(lines)
for i in range(3): l.line([(640, 512 + i * 118), (900, 512 + i * 118)], fill=255, width=16)
edge = m.filter(ImageFilter.MaxFilter(61))
im = Image.new('RGBA', (S, S), (0, 0, 0, 0)); im.paste((24, 12, 4, 255), (0, 0), edge)
face = Image.new('RGBA', (S, S))
for y in range(S): t = y / S; ImageDraw.Draw(face).line([(0, y), (S, y)], fill=(255, int(226 - 70 * t), int(96 - 80 * t), 255))
im.paste(face, (0, 0), m); im.paste((110, 62, 6, 255), (0, 0), Image.composite(lines, Image.new('L', (S, S), 0), m))
im = im.resize((64, 64), Image.LANCZOS); out = os.path.join(os.path.dirname(__file__), '..', 'Hailstone', 'Art')
im.save(os.path.join(out, 'ThumbUp.tga')); im.transpose(Image.FLIP_TOP_BOTTOM).save(os.path.join(out, 'ThumbDown.tga'))

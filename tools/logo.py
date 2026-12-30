# tools/logo.py: docs/logo.png -> Hailstone/Art/Logo.tga (64 x 64, the black round the stone cut away, a little lighter for dark windows)
import os
from PIL import Image, ImageDraw, ImageFilter
here = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
im = Image.open(os.path.join(here, 'docs', 'logo.png')).convert('RGB').resize((1600, 1600), Image.LANCZOS)
lum = im.convert('L').point(lambda v: 255 if v > 18 else 0)
ImageDraw.floodfill(lum, (0, 0), 128)
a = lum.point(lambda v: 0 if v == 128 else 255).filter(ImageFilter.MinFilter(5)) # what the black outside does not reach
im = im.point(lambda v: min(255, round(255 * (v / 255) ** .78)))
im.putalpha(a)
x0, y0, x1, y1 = a.getbbox(); side = round(max(x1 - x0, y1 - y0) / .94); cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
out = Image.new('RGBA', (side, side), (40, 38, 52, 0)); out.paste(im, (side // 2 - cx, side // 2 - cy))
r, g, b, a = out.split(); body = Image.composite(out.convert('RGB'), Image.new('RGB', out.size, (56, 54, 72)), a)
out = body.resize((64, 64), Image.LANCZOS); out.putalpha(a.resize((64, 64), Image.LANCZOS))
out.save(os.path.join(here, 'Hailstone', 'Art', 'Logo.tga'))

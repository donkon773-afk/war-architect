"""09.12.2026: contact sheet of overview maps. Usage: contact-sheet.py out.jpg id1 id2 ..."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw
Image.MAX_IMAGE_PIXELS = 400_000_000
root = Path(__file__).resolve().parents[2] / 'control-center' / 'data' / 'map-tiles'
ids = sys.argv[2:]; cell = 420; cols = 6; rows = (len(ids) + cols - 1) // cols
sheet = Image.new('RGB', (cols * cell, rows * (cell + 24)), (20, 24, 30)); d = ImageDraw.Draw(sheet)
for i, m in enumerate(ids):
    f = root / m / 'overview8k.jpg'
    if not f.exists(): continue
    im = Image.open(f); im.draft('RGB', (cell * 2, cell * 2)); im = im.convert('RGB'); im.thumbnail((cell, cell))
    x, y = (i % cols) * cell, (i // cols) * (cell + 24)
    sheet.paste(im, (x, y + 24)); d.text((x + 6, y + 5), m, fill=(230, 230, 230))
sheet.save(sys.argv[1], quality=85); print(sheet.size)

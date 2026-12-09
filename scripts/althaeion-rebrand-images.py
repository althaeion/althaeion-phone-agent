# Althaeion fork of Poki — replace Poki's brand assets (BRAND.md: the bear, the app icon) with Althaeion artwork.
# The Althaeion mark is the four-point star (same path as the desktop app: M12 0 Q13.1 10.9 24 12 Q13.1 13.1 12 24 Q10.9 13.1 0 12 Q10.9 10.9 12 0 Z).
#   python scripts/althaeion-rebrand-images.py
import glob
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOND = (29, 28, 26, 255)     # the desktop icon's near-black
ETOILE = (238, 235, 227, 255)  # its cream


def quad(p0, p1, p2, n=40):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]) for t in [i / n for i in range(n + 1)]]


def star_points(cx, cy, size):
    s = size / 24.0
    P = lambda x, y: (cx + (x - 12) * s, cy + (y - 12) * s)
    pts = []
    pts += quad(P(12, 0), P(13.1, 10.9), P(24, 12))
    pts += quad(P(24, 12), P(13.1, 13.1), P(12, 24))
    pts += quad(P(12, 24), P(10.9, 13.1), P(0, 12))
    pts += quad(P(0, 12), P(10.9, 10.9), P(12, 0))
    return pts


def render(w, h, fond, ratio):
    k = 4  # supersampling for smooth edges
    im = Image.new('RGBA', (w * k, h * k), fond)
    d = ImageDraw.Draw(im)
    size = min(w, h) * k * ratio
    d.polygon(star_points(w * k / 2, h * k / 2, size), fill=ETOILE)
    return im.resize((w, h), Image.LANCZOS)


def main():
    # 1. the app icon (scripts/make-assets.sh reads it), and the small icon
    for name in ['poki-app-icon.png', 'poki-icon.png']:
        p = os.path.join(ROOT, 'docs', 'images', name)
        if os.path.exists(p):
            w, h = Image.open(p).size
            render(w, h, FOND, 0.90).save(p)
            print('icone', name, w, h)
    # 2. every 2D picture of the bear: same size, transparent, the star
    motifs = ['native/ios-app/Poki/ActivityBears/*.png', 'native/ios-app/Poki/Bear/OutfitArt/*.png',
              'native/ios-app/Poki/Bear/Model/*.png', 'native/ios-app/Poki/Bear/Model/Outfits/*.png', 'native/ios-app/Poki/Bear/*.png']
    n = 0
    for m in motifs:
        for p in glob.glob(os.path.join(ROOT, m)):
            w, h = Image.open(p).size
            render(w, h, (0, 0, 0, 0), 0.72).save(p)
            n += 1
    print('images de l ours remplacees :', n)


if __name__ == '__main__':
    main()

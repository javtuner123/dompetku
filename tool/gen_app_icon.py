"""Buat semua ikon aplikasi Dompetku dari satu definisi logo ("Dompet bento").

Hasil:
  assets/brand/dompetku_logo.svg          sumber logo (vektor, untuk desain/promosi)
  assets/brand/dompetku_logo_512.png      ikon Play Store (512x512)
  android/.../drawable/ic_launcher_foreground.xml   ikon adaptif (Android 8+)
  android/.../drawable/ic_launcher_monochrome.xml   ikon bertema (Android 13+)
  android/.../mipmap-anydpi-v26/ic_launcher.xml
  android/.../mipmap-*/ic_launcher.png    ikon Android 7 ke bawah

Butuh Pillow:  pip install pillow
Jalankan dari folder project:  python tool/gen_app_icon.py
"""
import math
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES = ROOT / 'android/app/src/main/res'
BRAND = ROOT / 'assets/brand'

# ---- Definisi logo (ruang 512x512) ----
BG = '#0A0A0E'
LIME, LAVENDER, CORAL, MINT = '#D4FF3A', '#B9A6FF', '#FF7A6B', '#6BF0C3'
BG_RADIUS = 116
# (x, y, w, h, radius, warna, rotasi derajat searah jarum jam, pivot)
CARD_BACK = (170, 112, 200, 140, 26, CORAL, 11, (270, 182))
CARD_FRONT = (140, 128, 210, 146, 26, LAVENDER, -13, (245, 201))
WALLET = (104, 214, 304, 196, 58, LIME)
CLASP = (300, 276, 108, 72, 36, BG)
DOT = (342, 312, 14, MINT)

SS = 4  # supersampling


def rr_path(x, y, w, h, r):
    """Path rounded-rect (SVG & Android VectorDrawable)."""
    return (f'M{x + r},{y} H{x + w - r} A{r},{r} 0 0 1 {x + w},{y + r} '
            f'V{y + h - r} A{r},{r} 0 0 1 {x + w - r},{y + h} H{x + r} '
            f'A{r},{r} 0 0 1 {x},{y + h - r} V{y + r} A{r},{r} 0 0 1 {x + r},{y} Z')


def circle_path(cx, cy, r):
    return f'M{cx - r},{cy} A{r},{r} 0 1 0 {cx + r},{cy} A{r},{r} 0 1 0 {cx - r},{cy} Z'


# ---------- Raster ----------
def draw_art(size, scale, offset):
    """Gambar logo tanpa latar ke kanvas transparan [size] px.
    [scale] & [offset] memetakan ruang 512 -> piksel (sebelum supersampling)."""
    S = size * SS
    k = scale * SS
    ox, oy = offset[0] * SS, offset[1] * SS
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))

    def P(x, y):
        return ox + x * k, oy + y * k

    def rect(layer, spec):
        x, y, w, h, r, col = spec[:6]
        d = ImageDraw.Draw(layer)
        x0, y0 = P(x, y)
        x1, y1 = P(x + w, y + h)
        d.rounded_rectangle([x0, y0, x1, y1], radius=r * k, fill=col)

    for card in (CARD_BACK, CARD_FRONT):
        layer = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        rect(layer, card)
        px, py = P(*card[7])
        # PIL berputar berlawanan jarum jam -> negatifkan
        layer = layer.rotate(-card[6], resample=Image.BICUBIC, center=(px, py))
        img.alpha_composite(layer)
    rect(img, WALLET)
    rect(img, CLASP)
    d = ImageDraw.Draw(img)
    cx, cy = P(DOT[0], DOT[1])
    r = DOT[2] * k
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=DOT[3])
    return img


def art_bounds():
    """Pusat & jari-jari terjauh logo (ruang 512) untuk menempatkan di zona aman."""
    img = draw_art(512, 1, (0, 0)).resize((512, 512), Image.LANCZOS)
    a = img.getchannel('A')
    x0, y0, x1, y1 = a.getbbox()
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    px = a.load()
    far = 0.0
    for y in range(y0, y1):
        for x in range(x0, x1):
            if px[x, y] > 40:
                far = max(far, math.hypot(x - cx, y - cy))
    return cx, cy, far


def render(size, art_frac, rounded):
    """Ikon lengkap: latar + logo. art_frac = jari-jari logo / lebar ikon."""
    cx, cy, far = art_bounds()
    scale = art_frac * size / far
    offset = (size / 2 - cx * scale, size / 2 - cy * scale)
    S = size * SS
    base = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(base)
    if rounded:
        m = S * 2 / 48  # margin ikon legacy
        d.rounded_rectangle([m, m, S - m, S - m], radius=(S - 2 * m) * BG_RADIUS / 512, fill=BG)
    else:
        d.rectangle([0, 0, S, S], fill=BG)
    base.alpha_composite(draw_art(size, scale, offset))
    return base.resize((size, size), Image.LANCZOS)


# ---------- Vektor ----------
def svg():
    def rect_el(spec):
        x, y, w, h, r, col = spec[:6]
        t = f' transform="rotate({spec[6]} {spec[7][0]} {spec[7][1]})"' if len(spec) > 6 else ''
        return f'  <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{col}"{t}/>'
    return '\n'.join([
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">',
        f'  <rect width="512" height="512" rx="{BG_RADIUS}" fill="{BG}"/>',
        rect_el(CARD_BACK), rect_el(CARD_FRONT), rect_el(WALLET), rect_el(CLASP),
        f'  <circle cx="{DOT[0]}" cy="{DOT[1]}" r="{DOT[2]}" fill="{DOT[3]}"/>',
        '</svg>', ''])


def vector(mono):
    """VectorDrawable 108dp; logo diskalakan ke zona aman (lingkaran 66dp)."""
    cx, cy, far = art_bounds()
    scale = (0.30 * 512) / far  # sedikit di dalam batas aman 0.305
    def col(c, alpha=1.0):
        if mono:
            return f'android:fillColor="#FFFFFFFF" android:fillAlpha="{alpha}"'
        return f'android:fillColor="#FF{c[1:]}"'
    def card(spec, alpha):
        x, y, w, h, r, c, rot, (px, py) = spec
        return (f'        <group android:rotation="{rot}" android:pivotX="{px}" android:pivotY="{py}">\n'
                f'            <path {col(c, alpha)} android:pathData="{rr_path(x, y, w, h, r)}"/>\n'
                f'        </group>')
    x, y, w, h, r, c = WALLET
    if mono:
        # dompet berlubang di gesper (evenOdd) agar terbaca sebagai siluet
        wallet = (f'        <path {col(c)} android:fillType="evenOdd" android:pathData="'
                  f'{rr_path(x, y, w, h, r)} {rr_path(*CLASP[:5])}"/>')
    else:
        wallet = (f'        <path {col(c)} android:pathData="{rr_path(x, y, w, h, r)}"/>\n'
                  f'        <path {col(CLASP[5])} android:pathData="{rr_path(*CLASP[:5])}"/>')
    dot = f'        <path {col(DOT[3])} android:pathData="{circle_path(*DOT[:3])}"/>'
    return f'''<?xml version="1.0" encoding="utf-8"?>
<!-- DIBUAT OTOMATIS oleh tool/gen_app_icon.py -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="512"
    android:viewportHeight="512">
    <group
        android:pivotX="{cx:.1f}"
        android:pivotY="{cy:.1f}"
        android:scaleX="{scale:.4f}"
        android:scaleY="{scale:.4f}"
        android:translateX="{256 - cx:.1f}"
        android:translateY="{256 - cy:.1f}">
{card(CARD_BACK, 0.45)}
{card(CARD_FRONT, 0.75)}
{wallet}
{dot}
    </group>
</vector>
'''


ADAPTIVE = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
'''

COLORS = f'''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{BG}</color>
</resources>
'''

LEGACY = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}


def main():
    BRAND.mkdir(parents=True, exist_ok=True)
    (BRAND / 'dompetku_logo.svg').write_text(svg(), encoding='utf-8')
    render(512, 0.36, rounded=False).convert('RGB').save(BRAND / 'dompetku_logo_512.png')
    (RES / 'drawable/ic_launcher_foreground.xml').write_text(vector(False), encoding='utf-8')
    (RES / 'drawable/ic_launcher_monochrome.xml').write_text(vector(True), encoding='utf-8')
    (RES / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
    (RES / 'mipmap-anydpi-v26/ic_launcher.xml').write_text(ADAPTIVE, encoding='utf-8')
    (RES / 'values/ic_launcher_colors.xml').write_text(COLORS, encoding='utf-8')
    for dpi, px in LEGACY.items():
        render(px, 0.33, rounded=True).save(RES / f'mipmap-{dpi}/ic_launcher.png')
    print('OK: ikon adaptif, bertema, legacy, dan Play Store dibuat.')


if __name__ == '__main__':
    main()

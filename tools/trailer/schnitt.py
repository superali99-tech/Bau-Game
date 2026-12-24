"""Schneidet den Trailer: Einzelbilder aus tests/trailer.gd, Titel, Farbe, Geraeusche und Musik.

Aufruf: python schnitt.py BILDERORDNER ZIEL.mp4 [--bilder 0,40,95 VORSCHAU.jpg]
Alle Zeiten in Bildern (30 je Sekunde); die Musik (tools/audiogen/music.py trailer) hat Takte zu 90 Bildern.
"""
import glob, math, os, subprocess, sys, tempfile
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
W, H, FPS, N = 1920, 1080, 30, 750
SR = 48000
# Einstellung, erstes Bild im Film, Laenge, (Belichtung, Kontrast, Saettigung, Randabdunklung)
CUT = [
	("hafen", 0, 90, (1.04, 1.10, 1.10, .22)),
	("bauen", 90, 68, (1.02, 1.03, 1.04, 0)),
	("wachsen", 158, 67, (1.00, 1.10, 1.08, .16)),
	("kolosseum", 225, 67, (1.08, 1.12, 1.10, .20)),
	("strasse", 292, 45, (1.00, 1.08, 1.06, .16)),
	("land", 337, 45, (1.03, 1.08, 1.08, .16)),
	("handel", 382, 45, (1.06, 1.02, 1.04, 0)),
	("forschung", 427, 23, (1.06, 1.02, 1.04, 0)),
	("schlacht", 450, 90, (1.02, 1.06, 1.06, 0)),
	("see", 540, 45, (1.02, 1.10, 1.10, .20)),
	("winter", 585, 22, (0.93, 1.12, 1.08, .18)),
	("nacht", 607, 23, (1.38, 1.04, 1.12, .20)),
	("logo", 630, 120, (0.62, 1.06, 1.05, .55)),
]
# Text, erstes und letztes Bild, Schriftgrad, Mitte in Prozent der Hoehe
TITLES = [
	("117 n. Chr.", 14, 87, 132, 73),
	("Rom ernennt dich zum Statthalter", 28, 87, 56, 84),
	("Vom kleinen Dorf", 95, 154, 92, 22),
	("zur Metropole", 178, 223, 132, 80),
	("Jeder Einwohner lebt seinen Tag", 294, 336, 72, 84),
	("66 Waren, echte Produktionsketten", 339, 381, 72, 84),
	("Führe deine Legionen", 497, 539, 100, 84),
	("zu Land und zur See", 542, 584, 100, 84),
]
SHAKE = {180: 9.0, 450: 8.0, 630: 10.0}     # Paukenschlaege: Bild -> Ausschlag in Punkten
FLASH = {180: .10, 450: .30, 630: .85}

FONT = os.path.join(ROOT, "assets/fonts/Cinzel-Bold.ttf")
GOLD = [(0.0, (255, 243, 204)), (0.42, (244, 208, 128)), (0.56, (214, 164, 76)), (1.0, (150, 98, 36))]
PALE = [(0.0, (255, 253, 244)), (0.45, (255, 240, 200)), (0.60, (247, 214, 142)), (1.0, (226, 176, 92))]     # Untertitel auf unruhigem Grund

def ease(x):
	x = min(max(x, 0.0), 1.0)
	return x * x * (3 - 2 * x)

# ------------------------------------------------------------------ Schrift

def lettering(text, size, track=0.045, plain=False, pale=False):
	"""Goldene Kapitalschrift mit Schatten als RGBA; rundum Platz fuer den weichen Schatten."""
	f = ImageFont.truetype(FONT, size)
	text = text.upper()
	pad = int(size * 0.7) + 16
	xs, x = [], 0.0
	for i, c in enumerate(text):
		xs.append(x)
		nxt = text[i:i + 2]
		x += f.getlength(nxt) - (f.getlength(nxt[1]) if len(nxt) > 1 else 0) + size * track
	w = int(x - size * track) + 2 * pad
	asc, desc = f.getmetrics()
	h = asc + desc + 2 * pad
	m = Image.new("L", (w, h), 0)
	d = ImageDraw.Draw(m)
	for c, q in zip(text, xs):
		d.text((pad + q, pad), c, font=f, fill=255)
	a = np.asarray(m, np.float32) / 255
	rows = np.where(a.max(1) > .5)[0]
	t = np.clip((np.arange(h) - rows[0]) / max(rows[-1] - rows[0], 1), 0, 1)
	tone = PALE if pale else GOLD
	ramp = np.stack([np.interp(t, [g[0] for g in tone], [g[1][k] for g in tone]) for k in range(3)], 1)
	col = np.repeat(ramp[:, None], w, 1)
	if plain:
		col[:] = (242, 226, 190)
	# Lichtkante oben, Schattenkante unten
	soft = np.asarray(m.filter(ImageFilter.GaussianBlur(max(size / 70, .8))), np.float32) / 255
	edge = (np.roll(soft, 2, 0) - np.roll(soft, -2, 0))
	col = np.clip(col - edge[..., None] * (45 if pale else 90), 0, 255)
	line = np.asarray(m.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.0)), np.float32) / 255
	glow = np.asarray(m.filter(ImageFilter.GaussianBlur(size * .16 + 5)), np.float32) / 255
	near = np.asarray(m.filter(ImageFilter.GaussianBlur(size * .045 + 2)), np.float32) / 255
	dark = np.clip(glow * 1.25, 0, .62) * .8 + np.clip(near * .8, 0, .7) * .6
	dark = np.clip(np.maximum(dark, line * .85), 0, .92)
	al = a + dark * (1 - a)
	rgb = (col * a[..., None] + np.array([16, 9, 4]) * (dark * (1 - a))[..., None]) / np.maximum(al, 1e-4)[..., None]
	return Image.fromarray(np.dstack([rgb, al * 255]).clip(0, 255).astype(np.uint8), "RGBA")

def stamp(img, spr, cx, cy, alpha=1.0, zoom=1.0, shine=None):
	"""Schriftzug mit Zwischenpunkt-Genauigkeit einsetzen."""
	if alpha <= .003:
		return
	w, h = int(spr.width * zoom) + 4, int(spr.height * zoom) + 4
	x0, y0 = int(math.floor(cx - w / 2)), int(math.floor(cy - h / 2))
	fx, fy = cx - w / 2 - x0, cy - h / 2 - y0
	k = 1 / zoom
	s = spr if zoom == 1.0 and fx == 0 and fy == 0 else spr.transform((w, h), Image.AFFINE, (k, 0, (-2 - fx) * k + 0, 0, k, (-2 - fy) * k), Image.BICUBIC)
	b = np.asarray(s, np.float32)
	a = b[..., 3:4] / 255 * alpha
	c = b[..., :3]
	if shine is not None:
		yy, xx = np.mgrid[0:b.shape[0], 0:b.shape[1]]
		band = np.exp(-(((xx + yy * .5) / b.shape[1] - shine) / .05) ** 2)[..., None]
		c = c + (255 - c) * band * .85 * (c.mean(2, keepdims=True) > 70)
	xa, ya = max(x0, 0), max(y0, 0)
	xb, yb = min(x0 + b.shape[1], W), min(y0 + b.shape[0], H)
	if xa >= xb or ya >= yb:
		return
	sl = (slice(ya - y0, yb - y0), slice(xa - x0, xb - x0))
	img[ya:yb, xa:xb] = img[ya:yb, xa:xb] * (1 - a[sl]) + c[sl] * a[sl]

# ------------------------------------------------------------------ Bilder

_cache = {}
def sprite(*k):
	if k not in _cache:
		_cache[k] = lettering(*k)
	return _cache[k]

def picture(src, i):
	for name, a, n, g in CUT:
		if a <= i < a + n:
			l = _cache.setdefault("dir " + name, sorted(glob.glob(os.path.join(src, name + "_*.png"))))
			if not l:
				return np.zeros((H, W, 3), np.float32), g, name, i - a, n
			# fehlende Bilder (Vorschau) durch das naechste vorhandene ersetzen
			want = os.path.join(src, "%s_%03d.png" % (name, i - a))
			p = want if os.path.exists(want) else min(l, key=lambda q: abs(int(q[-7:-4]) - (i - a)))
			im = Image.open(p).convert("RGB")
			if name == "logo":
				im = im.filter(ImageFilter.GaussianBlur(im.width / 420))
			if im.size != (W, H):
				im = im.resize((W, H), Image.BICUBIC)
			return np.asarray(im, np.float32), g, name, i - a, n

def grade(x, g):
	exp, con, sat, vig = g
	x = np.clip(x / 255 * exp, 0, None)
	x = x / (1 + np.maximum(x - .82, 0) * .9)              # Lichter weich auslaufen lassen
	x = np.clip((x - .46) * con + .46, 0, 1)
	l = (x @ np.array([.299, .587, .114], np.float32))[..., None]
	x = l + (x - l) * sat
	# Schatten eine Spur kuehler, Lichter waermer
	x = x + (l - .45) * np.array([.030, .008, -.030], np.float32)
	if vig:
		if "vig" not in _cache:
			yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
			_cache["vig"] = (np.clip(np.hypot((xx - W / 2) / (W * .62), (yy - H / 2) / (H * .66)) - .45, 0, 1) ** 1.6)[..., None]
		x = x * (1 - _cache["vig"] * vig * 1.6)
	return np.clip(x, 0, 1) * 255

def frame(src, i):
	x, g, name, k, n = picture(src, i)
	x = grade(x, g)
	for t0, amp in SHAKE.items():
		if t0 <= i < t0 + 14 and name != "logo":
			q = amp * math.exp(-(i - t0) / 4.0)
			dx, dy = round(q * math.sin(i * 2.4)), round(q * math.cos(i * 3.1))
			x = np.roll(x, (dy, dx), (0, 1))
			if dy > 0: x[:dy] = x[dy]
			if dy < 0: x[dy:] = x[dy - 1]
			if dx > 0: x[:, :dx] = x[:, dx:dx + 1]
			if dx < 0: x[:, dx:] = x[:, dx - 1:dx]
	for text, a, b, size, y in TITLES:
		if a <= i <= b:
			al = ease((i - a) / 7) * ease((b + 1 - i) / 6)
			spr = sprite(text, size, .045, False, True)
			# dunkler Hauch hinter der Schrift
			yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
			q = np.exp(-(np.abs(yy - H * y / 100) / (size * 1.15)) ** 2.4) * np.exp(-(np.abs(xx - W / 2) / (spr.width * .56)) ** 4)
			x = x * (1 - .52 * al * q[..., None])
			stamp(x, spr, W / 2, H * y / 100, al, 1.0 + .045 * (i - a) / (b - a))
	if name == "logo":
		_logo(x, k)
	for t0, v in FLASH.items():
		if t0 <= i < t0 + 16:
			x = x + (np.array([255, 240, 208], np.float32) - x) * v * math.exp(-(i - t0) / 3.2)
	if i < 18:
		x = x * ease(i / 18)
	if i > N - 26:
		x = x * ease((N - 1 - i) / 24)
	return np.clip(x + .5, 0, 255).astype(np.uint8)

def _logo(x, k):
	# aufsteigender Goldstaub
	r = np.random.default_rng(5)
	for q in r.random((70, 5)):
		px = (q[0] + .012 * math.sin(k * .05 + q[4] * 9)) * W
		py = (1.05 - (q[1] + k / 120 * (.12 + q[2] * .22)) % 1.1) * H
		s = 1.2 + q[3] * 2.4
		a = (.25 + .5 * q[4]) * (.6 + .4 * math.sin(k * .3 + q[0] * 40))
		x0, y0 = int(px) - 8, int(py) - 8
		if 0 <= x0 < W - 17 and 0 <= y0 < H - 17:
			yy, xx = np.mgrid[0:17, 0:17]
			m = np.exp(-((xx + x0 - px) ** 2 + (yy + y0 - py) ** 2) / (2 * s * s))[..., None] * a
			x[y0:y0 + 17, x0:x0 + 17] = x[y0:y0 + 17, x0:x0 + 17] * (1 - m) + np.array([255, 205, 120]) * m
	z = 1.0 + .035 * k / 120
	if "emblem" not in _cache:
		_cache["emblem"] = Image.open(os.path.join(ROOT, "assets/ui/icon_fg.png")).convert("RGBA")
		e = _cache["emblem"]
		_cache["emblem"] = e.crop(e.getbbox()).resize((250, round(250 * e.crop(e.getbbox()).height / e.crop(e.getbbox()).width)), Image.LANCZOS)
	stamp(x, _cache["emblem"], W / 2, H * .245, ease((k - 2) / 10), z)
	stamp(x, sprite("Pax Romana", 172, .05), W / 2, H * .485, ease((k + 2) / 6), z, (k - 12) / 34 if 8 < k < 60 else None)
	a = ease((k - 14) / 12)
	if a > 0:
		stamp(x, sprite("Empire of Rome", 62, .20), W / 2, H * .612, a, z)
		w = int(ease((k - 14) / 26) * 520)
		for s in (-1, 1):
			for j in range(w):
				q = (1 - j / 520) ** 1.2 * a * .9
				px = int(W / 2 + s * j)
				x[int(H * .675):int(H * .675) + 2, px] = x[int(H * .675), px] * (1 - q) + np.array([226, 178, 92]) * q
	stamp(x, sprite("Für Android und Windows", 42, .10, True), W / 2, H * .738, ease((k - 34) / 14), z)

def _job(a):
	src, i, out = a
	Image.fromarray(frame(src, i)).save("%s/%04d.png" % (out, i), compress_level=1)

# ------------------------------------------------------------------ Ton

def load(name):
	p = os.path.join(ROOT, "assets/audio", name + ".ogg") if not name.startswith("/") else name
	raw = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
	return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()

def sound(out):
	mix = np.zeros((int(N / FPS * SR), 2), np.float32)
	rng = np.random.default_rng(4)
	def put(name, t, db, pan=0.0, rate=1.0, fade=0.0, length=None, start=0.0):
		x = _cache.setdefault("a " + name, load(name))[int(start * SR):]
		if rate != 1.0:
			q = np.arange(0, len(x) - 1, rate)
			x = np.stack([np.interp(q, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1).astype(np.float32)
		if length:
			x = x[:int(length * SR)]
		x = x * 10 ** (db / 20) * np.array([min(1, 1 - pan), min(1, 1 + pan)], np.float32)
		k = int(fade * SR)
		if k:
			x[:k] *= np.linspace(0, 1, k)[:, None] ** 1.2
			x[-k:] *= np.linspace(1, 0, k)[:, None] ** 1.2
		a = int(t * SR)
		x = x[:max(0, len(mix) - a)]
		mix[a:a + len(x)] += x
	def hit(t, db):
		"""tiefer Schlag"""
		n = int(1.6 * SR)
		q = np.arange(n) / SR
		x = np.sin(2 * np.pi * (34 * q + 26 * .09 * (1 - np.exp(-q / .09)))) * np.exp(-q / .42)
		x += rng.normal(0, .25, n) * np.exp(-q / .02)
		a = int(t * SR)
		n = min(n, len(mix) - a)
		mix[a:a + n] += (x[:n, None] * 10 ** (db / 20)).astype(np.float32)
	def rush(t, dur, db):
		"""anschwellendes Rauschen, endet genau auf t"""
		n = int(dur * SR)
		q = np.linspace(0, 1, n)
		x = rng.normal(0, 1, (n, 2))
		k = np.exp(-np.arange(64) / 10.0)
		x = np.stack([np.convolve(x[:, c], k / k.sum(), "same") for c in (0, 1)], 1)
		x *= (q ** 2.6)[:, None] * (1 - np.clip((q - .97) / .03, 0, 1))[:, None]
		a = max(0, int(t * SR) - n)
		mix[a:a + n] += (x * 10 ** (db / 20)).astype(np.float32)
	F = lambda i: i / FPS
	put("ambience/sea", 0, -8, fade=.5, length=F(96))
	put("ambience/birds", .2, -14, .3, fade=.5, length=2.9)
	# Bauen
	put("ambience/city", F(90), -8, fade=.12, length=F(70))
	for j, t in enumerate([.36, .74, 1.12, 1.50, 1.88]):
		put("sfx/build", F(90) + t, -9, -.3 + j * .15, .96 + .03 * (j % 3))
		put("sfx/hammer", F(90) + t + .16, -13, -.2 + j * .12, .94 + .05 * (j % 3))
	# Wachsen
	for j in range(13):
		put("sfx/hammer", F(158) + j * .125, -13 + j * .25, rng.uniform(-.6, .6), rng.uniform(.85, 1.2))
	for j in range(7):
		put("sfx/build", F(158) + .1 + j * .2, -11, rng.uniform(-.6, .6), rng.uniform(.8, 1.1))
	rush(6.0, .7, -20); hit(6.0, -7)
	put("sfx/cheer", F(230), -7, .15, fade=.3, length=2.2)
	put("ambience/city", F(290), 3, fade=.08, length=F(48))
	put("ambience/birds", F(335), -2, -.2, fade=.08, length=F(48))
	# Fenster
	put("sfx/open", F(382), -6); put("sfx/click", F(382) + .42, -3); put("sfx/click", F(382) + .75, -3)
	put("sfx/coins", F(382) + .78, -5, .1)
	put("sfx/open", F(427), -6); put("sfx/chime", F(427) + .12, -11)
	# Schlacht
	rush(15.0, .6, -20); hit(15.0, -6)
	put("sfx/order", 15.02, -9); put("sfx/cheer", 15.05, -7, -.2, .84, fade=.1, length=2.9)
	put("sfx/march", 15.0, -7); put("sfx/march", 16.45, -8)
	for j in range(9):
		put("sfx/clash", 15.5 + j * .27 + rng.uniform(-.05, .05), -9 + min(j, 5) * .8, rng.uniform(-.6, .6), rng.uniform(.86, 1.15))
	for t, p in ((15.25, -.5), (15.8, .5), (16.6, -.4), (17.2, .5), (18.5, -.3), (19.0, .4)):
		put("sfx/arrow", t, -5, p, rng.uniform(.9, 1.1))
	put("ambience/sea", F(540), -1, fade=.06, length=F(47), start=6)
	put("sfx/splash", 18.25, -5, .3); put("sfx/splash", 18.95, -6, -.3, .9)
	put("ambience/wind", F(585), 1, fade=.06, length=F(24), start=4)
	put("ambience/crickets", F(607), -3, fade=.06, length=F(26))
	rush(21.0, .9, -17); hit(21.0, -4)
	put("ambience/sea", F(630), -10, fade=.8, length=3.8, start=10)
	m = load(os.path.join(ROOT, "builds/trailer/musik.ogg"))[:len(mix)]
	mix[:len(m)] += m * 10 ** (1.0 / 20)
	mix[-int(.05 * SR):] *= np.linspace(1, 0, int(.05 * SR))[:, None]
	mix = np.tanh(mix * .92) / .92 if abs(mix).max() > 1 else mix
	raw = out + ".f32"
	mix.astype(np.float32).tofile(raw)
	src = ["-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", raw]
	r = subprocess.run(["ffmpeg", "-hide_banner"] + src + ["-af", "loudnorm=I=-14:TP=-1.2:LRA=11:print_format=json", "-f", "null", "-"], capture_output=True, text=True).stderr
	import json
	q = json.loads(r[r.rindex("{"):])
	af = "loudnorm=I=-14:TP=-1.2:LRA=11:linear=true:measured_I=%s:measured_TP=%s:measured_LRA=%s:measured_thresh=%s:offset=%s" % (q["input_i"], q["input_tp"], q["input_lra"], q["input_thresh"], q["target_offset"])
	subprocess.run(["ffmpeg", "-v", "error", "-y"] + src + ["-af", af, "-ar", str(SR), out], check=True)
	os.remove(raw)
	print("Ton: vorher %s LUFS, Spitze %s dB" % (q["input_i"], q["input_tp"]))

# ------------------------------------------------------------------ Ablauf

def main():
	src, out = sys.argv[1], sys.argv[2]
	if "--bilder" in sys.argv:
		l = [int(x) for x in sys.argv[sys.argv.index("--bilder") + 1].split(",")]
		c = 3
		s = Image.new("RGB", (c * 644, (len(l) + c - 1) // c * 364))
		for k, i in enumerate(l):
			s.paste(Image.fromarray(frame(src, i)).resize((640, 360), Image.LANCZOS), (k % c * 644 + 2, k // c * 364 + 2))
		s.save(out, quality=90)
		return
	assert sum(c[2] for c in CUT) == N
	for name, a, n, g in CUT:
		have = len(glob.glob(os.path.join(src, name + "_*.png")))
		if have != n:
			print("Achtung: %s hat %d von %d Bildern" % (name, have, n))
	tmp = tempfile.mkdtemp(prefix="pax_", dir=os.path.dirname(os.path.abspath(src)))
	sound(tmp + "/ton.wav")
	with ProcessPoolExecutor(4) as ex:
		list(ex.map(_job, [(src, i, tmp) for i in range(N)], chunksize=8))
	subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(FPS), "-i", tmp + "/%04d.png", "-i", tmp + "/ton.wav",
		"-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-maxrate", "20M", "-bufsize", "30M", "-profile:v", "high", "-level", "4.1",
		"-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-c:a", "aac", "-b:a", "256k", "-t", "%.3f" % (N / FPS),
		"-metadata", "title=PAX ROMANA – Empire of Rome", "-movflags", "+faststart", out], check=True)
	for f in glob.glob(tmp + "/*"):
		os.remove(f)
	os.rmdir(tmp)
	print("fertig:", out, "%.1f MB" % (os.path.getsize(out) / 1e6))

if __name__ == "__main__":
	main()

"""Geraeusche und Umgebungsschleifen, vollstaendig berechnet (numpy).

Aufruf: python sfx.py [Name ...]   ohne Namen: alle
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt, lfilter, oaconvolve, fftconvolve
from orchestra import SR, hall, save_ogg, spectro, lufs_of

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
R = np.random.default_rng(753)

def T(d): return np.arange(int(d * SR)) / SR
def noise(d): return R.normal(0, 1, int(d * SR))
def bp(x, lo, hi, o=2): return sosfilt(butter(o, [lo, min(hi, SR * 0.49)], "bandpass", fs=SR, output="sos"), x)
def lp(x, f, o=2): return sosfilt(butter(o, f, "lowpass", fs=SR, output="sos"), x)
def hp(x, f, o=2): return sosfilt(butter(o, f, "highpass", fs=SR, output="sos"), x)
def env(n, a, d, p=1.0):
	t = np.arange(n) / SR
	return np.minimum(1, t / max(a, 1e-5)) * np.exp(-np.maximum(t - a, 0) / d) ** p
def modal(d, f, amps, decs, det=0.0):
	t = T(d); x = np.zeros(len(t))
	for q, a, k in zip(f, amps, decs):
		x += a * np.sin(2 * np.pi * q * (1 + R.normal(0, det)) * t + R.uniform(0, 6)) * np.exp(-t / k)
	return x
def put(buf, x, at, g=1.0, pan=0.0):
	i = int(at * SR); n = min(len(x), len(buf) - i)
	if n <= 0: return
	if buf.ndim == 2:
		a = (pan + 1) * np.pi / 4
		buf[i:i + n, 0] += x[:n] * g * np.cos(a) * 1.41
		buf[i:i + n, 1] += x[:n] * g * np.sin(a) * 1.41
	else:
		buf[i:i + n] += x[:n] * g
def room(x, wet=0.15, rt=1.1):
	ir = hall(rt)
	st = np.stack([x, x], 1) if x.ndim == 1 else x
	w = np.stack([oaconvolve(st[:, c], ir[:, c])[:len(st)] for c in range(2)], 1)
	return st + w * wet
def norm(x, peak=0.8):
	x = x - x.mean(0)
	return (x / (np.abs(x).max() + 1e-9) * peak).astype(np.float32)
def tail(x, k=0.02):
	n = int(k * SR); x = x.copy()
	w = np.linspace(1, 0, n)
	x[-n:] *= w[:, None] if x.ndim == 2 else w
	return x

# --------------------------------------------------------------- Bausteine
def wood(f=520, d=0.16, hard=1.0):
	x = modal(d, [f, f * 2.76, f * 5.4, f * 1.58], [1, .5 * hard, .25 * hard, .4], [.035, .014, .008, .024], .01)
	c = bp(noise(d), 900, 5200) * env(int(d * SR), .0004, .004)
	return x + c * 0.8 * hard
def stone(d=0.35, f=140):
	x = lp(noise(d), 900) * env(int(d * SR), .002, .05)
	x += modal(d, [f, f * 1.7, f * 2.9], [1.2, .5, .3], [.07, .04, .02], .02)
	x += bp(noise(d), 1500, 6000) * env(int(d * SR), .0008, .018) * .5
	return x
def metal(f, d=0.6, bright=1.0, k=1.0):
	r = [1, 2.32, 3.11, 4.35, 5.62, 7.08, 8.4]
	return modal(d, [f * q for q in r], [1, .7, .55, .5 * bright, .4 * bright, .3 * bright, .2 * bright], [.22 * k, .16 * k, .12 * k, .08 * k, .06 * k, .04 * k, .03 * k], .004)

# --------------------------------------------------------------- Geraeusche
def click():
	x = np.zeros(int(.12 * SR)); put(x, wood(980, .1, .7), 0); put(x, bp(noise(.02), 2000, 7000) * env(int(.02 * SR), .0003, .003), 0, .4)
	return tail(room(x, .05)), .5
def select():
	x = np.zeros(int(.3 * SR)); put(x, wood(660, .12, .5), 0); put(x, metal(1320, .25, .3, .5), .02, .18)
	return tail(room(x, .1)), .5
def open_():
	n = int(.34 * SR); t = np.arange(n) / SR
	x = np.zeros(n)
	y = noise(.34); e = np.exp(-((t - .09) / .055) ** 2) + .55 * np.exp(-((t - .2) / .04) ** 2)
	x += bp(y, 700, 3800) * e
	cr = (R.random(n) < .004) * R.normal(0, 3, n); x += bp(cr, 1200, 7000) * e * 1.4
	return tail(room(x * .7, .06)), .42
def order():
	x = np.zeros(int(.5 * SR))
	for i, a in enumerate((0, .11)):
		d = .3; y = modal(d, [150, 236, 331, 402], [1, .5, .35, .2], [.09, .05, .04, .03], .01) + bp(noise(d), 200, 1800) * env(int(d * SR), .001, .02) * .5
		put(x, y, a, 1 if i else .7)
	return tail(room(x, .14)), .6
def error():
	x = np.zeros(int(.42 * SR))
	for a, f in ((0, 190), (.12, 150)): put(x, modal(.25, [f, f * 1.5, f * 2.1], [1, .4, .25], [.07, .05, .03]) + lp(noise(.25), 700) * env(int(.25 * SR), .001, .02) * .4, a)
	return tail(room(x, .08)), .6
def build():
	x = np.zeros((int(1.35 * SR), 2))
	put(x, stone(.4, 120), 0, 1.0, -.1)
	for i, a in enumerate((.2, .43, .66, .93)):
		put(x, wood(R.uniform(400, 520), .2, 1.2), a, .8, .2 - .1 * i); put(x, metal(R.uniform(2100, 2500), .16, 1, .25), a, .12, .2 - .1 * i)
	put(x, stone(.35, 160), .62, .5, .25)
	return tail(room(x, .1, .8)), .75
def road():
	x = np.zeros((int(.8 * SR), 2))
	for a in np.sort(R.uniform(0, .5, 9)): put(x, stone(.2, R.uniform(180, 320)), a, R.uniform(.25, .7), R.uniform(-.4, .4))
	put(x, bp(noise(.6), 1500, 7000) * env(int(.6 * SR), .15, .12), 0, .25)
	return tail(room(x, .06, .8)), .55
def raze():
	d = 1.9; x = np.zeros((int(d * SR), 2)); n = int(d * SR)
	put(x, lp(noise(d), 300) * env(n, .03, .4), 0, 2.2)
	put(x, bp(noise(d), 400, 3000) * env(n, .05, .35), 0, .5)
	for a in np.sort(R.exponential(.35, 34)): put(x, stone(.35, R.uniform(80, 260)), min(a, 1.5), R.uniform(.2, .9), R.uniform(-.7, .7))
	return tail(room(x, .12, .9), .3), .8
def upgrade():
	x = np.zeros((int(1.5 * SR), 2))
	for i, a in enumerate((0, .16, .32)): put(x, wood(430 + 60 * i, .2, 1.1), a, .7, -.2 + .2 * i)
	for i, f in enumerate((587.3, 740, 880, 1174.7)): put(x, metal(f, 1.0, .35, 1.6), .42 + i * .055, .32, -.3 + .2 * i)
	return tail(room(x, .2), .2), .6
def coins():
	x = np.zeros((int(.75 * SR), 2))
	for i, a in enumerate(np.concatenate([[0], np.sort(R.uniform(.03, .36, 8))])):
		f = R.choice([3100, 3420, 3870, 4350, 4720]) * R.uniform(.97, 1.03)
		put(x, modal(.3, [f, f * 1.47, f * 2.09, f * .62], [1, .7, .4, .3], [.07, .05, .03, .03], .003) + hp(noise(.3), 4000) * env(int(.3 * SR), .0004, .004) * .5, a, R.uniform(.3, .8) * (1 - i * .05), R.uniform(-.4, .4))
	return tail(room(x, .07)), .45
def chime():
	x = np.zeros((int(1.7 * SR), 2))
	for i, f in enumerate((880, 1318.5)): put(x, modal(1.6, [f, f * 2.0, f * 2.99, f * 4.17, f * 5.4], [1, .35, .25, .12, .07], [.55, .35, .22, .12, .08], .001), i * .13, .6, -.15 + .3 * i)
	return tail(room(x, .22, 1.6), .3), .5
def clash():
	x = np.zeros((int(.9 * SR), 2))
	for a in (0, R.uniform(.16, .24), R.uniform(.36, .46)):
		f = R.uniform(1500, 2300)
		put(x, metal(f, .45, 1.6, .45) + hp(noise(.45), 3500) * env(int(.45 * SR), .0004, .012) * 1.4, a, R.uniform(.5, 1), R.uniform(-.5, .5))
		put(x, wood(260, .2, .6), a + .012, .6, 0)
	return tail(room(x, .1)), .6
def arrow():
	x = np.zeros((int(.7 * SR), 2)); n = int(.32 * SR); t = np.arange(n) / SR
	for i in range(4):
		y = bp(noise(.32), 1800, 5200) * np.exp(-((t - .12) / .06) ** 2)
		put(x, y, i * .045, .6, R.uniform(-.5, .5)); put(x, wood(330, .12, .8), .3 + i * .05, .35, R.uniform(-.5, .5))
	return tail(room(x, .06)), .5
def splash():
	d = 1.4; n = int(d * SR); x = np.zeros((n, 2))
	put(x, bp(noise(d), 350, 4500) * env(n, .03, .2), 0, 1); put(x, lp(noise(d), 260) * env(n, .01, .12), 0, 1.6)
	for a in R.uniform(.1, .9, 26):
		f = R.uniform(700, 1900); k = T(.06); put(x, np.sin(2 * np.pi * (f * k + f * 6 * k * k)) * np.exp(-k / .014), a, R.uniform(.05, .22), R.uniform(-.6, .6))
	return tail(room(x, .08), .2), .6
def fire():
	d = 2.4; n = int(d * SR); x = np.zeros((n, 2))
	for c in range(2):
		y = lp(noise(d), 420) * (1 + .5 * lp(noise(d), 5) * 60) * .9 + bp(noise(d), 600, 2600) * .10
		x[:, c] += y
	for a in R.uniform(0, d - .05, 90):
		k = int(R.uniform(.002, .012) * SR); y = bp(np.concatenate([R.normal(0, 1, k), np.zeros(300)]), 900, 7000); put(x, y, a, R.uniform(.3, 1.7), R.uniform(-.6, .6))
	w = np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) / (.4 * SR))
	return x * w[:, None], .55
def hammer():
	x = np.zeros((int(1.1 * SR), 2))
	for i, a in enumerate((0, .27, .55)): put(x, wood(R.uniform(380, 560), .2, 1.3), a, .9 - .1 * i, -.1); put(x, metal(R.uniform(1800, 2600), .14, 1, .22), a, .14, .1)
	return tail(room(x, .12, .9)), .55
def bell():
	f = 392.0
	x = modal(2.8, [f * .5, f, f * 1.19, f * 1.5, f * 2, f * 2.66, f * 3.01, f * 4.1], [.5, 1, .5, .35, .6, .3, .25, .15], [1.3, .9, .6, .5, .6, .3, .25, .15], .001) + bp(noise(2.8), 1500, 6000) * env(int(2.8 * SR), .001, .01) * .3
	return tail(room(x, .2, 1.8), .5), .45
def _voices(d, m, lo=95, hi=240, up=1.0, talk=True):
	"""Stimmengewirr: Glottispulse durch wechselnde Formanten"""
	n = int(d * SR); out = np.zeros((n, 2)); V = [(730, 1090, 2440), (530, 1840, 2480), (390, 1990, 2550), (570, 840, 2410), (440, 1020, 2240), (300, 870, 2240), (640, 1190, 2390)]
	for v in range(m):
		f0 = R.uniform(lo, hi); t = 0.0; pan = R.uniform(-.9, .9); g = R.uniform(.35, 1.0) ; y = np.zeros(n)
		while t < d:
			if talk and R.random() < .12: t += R.uniform(.25, 1.1); continue
			L = R.uniform(.09, .24) if talk else R.uniform(.5, 1.4); k = int(L * SR); i = int(t * SR)
			if i + k >= n: break
			f = f0 * np.exp(R.normal(0, .12)) * np.linspace(1.05, R.uniform(.88, 1.0), k) * up
			ph = np.cumsum(f) / SR; s = 2 * (ph % 1) - 1
			s = s - np.concatenate([[0], s[:-1]]) * .6 + R.normal(0, .08, k)
			a = V[R.integers(0, len(V))]; q = np.zeros(k)
			for fm, w, am in zip(a, (90, 120, 180), (1, .55, .25)):
				r = np.exp(-np.pi * w / SR); th = 2 * np.pi * fm * R.uniform(.94, 1.08) / SR
				q += lfilter([1 - r], [1, -2 * r * np.cos(th), r * r], s) * am * 6
			y[i:i + k] += q * np.hanning(k) ** .6; t += L * R.uniform(.8, 1.15)
		y = lp(y, R.uniform(1500, 3400), 1)
		a = (pan + 1) * np.pi / 4; out[:, 0] += y * g * np.cos(a); out[:, 1] += y * g * np.sin(a)
	return out / np.sqrt(m)
def cheer():
	d = 3.2; n = int(d * SR); x = _voices(d, 44, 130, 330, 1.35, False)
	e = np.interp(np.arange(n) / SR, [0, .35, 1.4, d], [0, 1, .8, 0])
	nz = np.stack([bp(noise(d), 700, 3200) for _ in range(2)], 1) * .22
	x = x / np.abs(x).max() + nz * .8
	for a in R.uniform(.2, 2.4, 150): put(x, bp(noise(.03), 900, 3400) * env(int(.03 * SR), .0005, .006), a, R.uniform(.1, .5), R.uniform(-.9, .9))
	return room(x * e[:, None], .3, 1.6), .6
def march():
	x = np.zeros((int(1.5 * SR), 2))
	for i in range(3):
		for k in range(9): put(x, lp(noise(.12), 900) * env(int(.12 * SR), .002, .025) + bp(noise(.12), 2500, 6000) * env(int(.12 * SR), .001, .008) * .12, i * .48 + R.uniform(0, .035), R.uniform(.4, .9), R.uniform(-.7, .7))
	return tail(room(x, .08)), .5
SFX = {"click": click, "select": select, "open": open_, "order": order, "error": error, "build": build, "road": road, "raze": raze, "upgrade": upgrade, "coins": coins, "chime": chime, "clash": clash, "arrow": arrow, "splash": splash, "fire": fire, "hammer": hammer, "bell": bell, "cheer": cheer, "march": march}

# --------------------------------------------------------------- Schleifen
def loop(x, k=2.5):
	"""Nahtlos: Ende in den Anfang ueberblenden (gleiche Leistung)"""
	n = int(k * SR); a = np.linspace(0, np.pi / 2, n)[:, None]
	y = x[:-n].copy(); y[:n] = x[:n] * np.sin(a) + x[-n:] * np.cos(a)
	return y
def sea():
	d = 26.5; n = int(d * SR); x = np.zeros((n, 2)); t = np.arange(n) / SR
	for c in range(2): x[:, c] += lp(noise(d), 220) * 1.6 + bp(noise(d), 200, 900) * .30
	a = -1.0
	while a < d:                                   # einzelne Brecher
		L = R.uniform(4.5, 7.5); k = int(L * SR); u = np.linspace(0, 1, k); e = np.where(u < .34, (u / .34) ** 2.2, np.exp(-(u - .34) * 5.2)); pan = R.uniform(-.6, .6)
		y = noise(L); w = bp(y, 260, 2200) * e + bp(y, 1800, 7500) * e ** 2.2 * .55 + lp(y, 180) * e * 2.0
		if a >= 0: put(x, w, a, R.uniform(.5, 1.0), pan)
		a += R.uniform(2.6, 4.6)
	return loop(x), -23
def wind():
	d = 24.5; n = int(d * SR); x = np.zeros((n, 2)); t = np.arange(n) / SR
	for c in range(2):
		y = noise(d)
		for f, a in ((180, 1.3), (360, .8), (720, .42), (1300, .16)):
			m = np.interp(t, np.arange(0, d + 2, 1.3), R.uniform(.25, 1.0, len(np.arange(0, d + 2, 1.3)))); x[:, c] += bp(y, f * .7, f * 1.45) * a * m
	return loop(x), -26
def rain():
	d = 18.5; n = int(d * SR); x = np.zeros((n, 2))
	for c in range(2): x[:, c] += hp(noise(d), 1200) * .30 + bp(noise(d), 300, 1300) * .22
	for a in R.uniform(0, d - .1, 2600):
		f = R.uniform(900, 4200); k = T(.03); put(x, np.sin(2 * np.pi * f * k * (1 + k * 6)) * np.exp(-k / .005), a, R.uniform(.05, .5) ** 1.6, R.uniform(-.95, .95))
	return loop(x, 1.5), -24
def birds():
	d = 32.5; n = int(d * SR); x = np.zeros((n, 2))
	def note(f0, f1, L, trill=0.0, tr=0.0, curve=0.0):
		k = T(L); u = k / L; f = f0 + (f1 - f0) * u + curve * np.sin(np.pi * u) + trill * np.sin(2 * np.pi * tr * k)
		return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * np.clip(u, 0, 1)) ** .7
	def tit(at, g, p, b):
		for i in range(R.integers(3, 6)): put(x, note(b * 1.28, b * 1.22, .10), at + i * .30, g, p); put(x, note(b, b * .96, .12), at + i * .30 + .13, g * .9, p)
	def warbler(at, g, p, b):
		tt = at
		for i in range(R.integers(8, 18)):
			L = R.uniform(.05, .13); put(x, note(b * R.uniform(.75, 1.35), b * R.uniform(.75, 1.35), L, curve=R.uniform(-500, 700)), tt, g * R.uniform(.5, 1), p); tt += L + R.uniform(.015, .07)
	def finch(at, g, p, b):
		for i in range(R.integers(7, 12)): put(x, note(b * (1.25 - .03 * i), b * (.8 - .02 * i), .07), at + i * .095, g * (.5 + i * .05), p)
		put(x, note(b * .9, b * 1.5, .22, curve=600), at + 1.05, g * 1.1, p)
	def dove(at, g, p, b):
		for i, (L, w) in enumerate(((.25, 0), (.55, .32), (.3, 1.0))): k = note(430, 415, L, 9, 16) * .9 + note(860, 830, L, 9, 16) * .12; put(x, k, at + w, g * .45, p)
	def cicada_bee(at): pass
	for a in np.arange(.2, d - 3.0, 1.15):
		q = R.choice([tit, warbler, warbler, finch, dove], p=[.22, .26, .2, .2, .12]); far = R.uniform(.12, 1.0) ** 1.5
		q(a + R.uniform(0, .8), .5 * far, R.uniform(-.9, .9), R.uniform(3000, 5200))
	x = room(x, .55, 1.6)
	for c in range(2): x[:, c] += lp(noise(d), 500) * .006 + bp(noise(d), 1500, 5000) * .004
	return loop(x), -29
def crickets():
	d = 20.5; n = int(d * SR); x = np.zeros((n, 2)); t = np.arange(n) / SR
	for i in range(9):
		f = R.uniform(3900, 4900); rate = R.uniform(1.5, 2.6); pr = R.uniform(26, 34); ph = R.uniform(0, 1); u = (t * rate + ph) % 1
		gate = (u < .42).astype(float); gate = lp(gate, 60, 1); pulse = np.clip(np.sin(2 * np.pi * pr * t), 0, 1) ** 1.2
		sil = np.interp(t, np.arange(0, d + 3, 2.5), (R.random(len(np.arange(0, d + 3, 2.5))) > .22).astype(float)); y = np.sin(2 * np.pi * f * t) * gate * pulse * sil; far = R.uniform(.15, 1) ** 1.6; p = R.uniform(-.95, .95); a = (p + 1) * np.pi / 4
		x[:, 0] += y * far * np.cos(a); x[:, 1] += y * far * np.sin(a)
	x = room(x, .25, 1.2)
	for c in range(2): x[:, c] += lp(noise(d), 300) * .03
	return loop(x), -31
def city():
	d = 27.5; n = int(d * SR); x = np.zeros((n, 2)); b = _voices(d, 46); b = lp(b.T, 2600).T if False else np.stack([lp(b[:, 0], 2400), lp(b[:, 1], 2400)], 1); x += b / np.abs(b).max() * 1.1
	for i in range(3):
		a = R.uniform(1, 5) + i * 8.5; st = R.uniform(.38, .46); p = R.uniform(-.8, .8)          # Schmiede
		for k in range(R.integers(4, 8)): put(x, metal(R.uniform(1500, 1650), .5, .8, .5), a + k * st + R.uniform(0, .02), .05, p)
	for i in range(5):
		a = R.uniform(0, d - 3); p = R.uniform(-.8, .8)                                          # Zimmerleute
		for k in range(R.integers(3, 6)): put(x, wood(R.uniform(380, 520), .15, 1), a + k * .3, .09, p)
	k = 0
	while k < 5:                                                                                  # Karren
		a = R.uniform(0, d - 6.5); L = 6.0; m = int(L * SR); e = np.hanning(m); y = lp(noise(L), 260) * e * .9; cl = (R.random(m) < .0008) * R.normal(0, 4, m); y += bp(cl, 200, 1600) * e * 1.5; put(x, y, a, .22, R.uniform(-.7, .7)); k += 1
	for a in (6.1, 19.4): put(x, modal(1.6, [523, 1046, 1420, 2110], [1, .5, .3, .2], [.5, .3, .2, .1]), a, .035, .5)
	x = room(x, .3, 1.3)
	return loop(x), -26
AMB = {"sea": sea, "wind": wind, "rain": rain, "birds": birds, "crickets": crickets, "city": city}

if __name__ == "__main__":
	names = sys.argv[1:] or list(SFX) + list(AMB)
	prev = os.environ.get("PREVIEW", "")
	for n in names:
		R = np.random.default_rng(sum(map(ord, n)) * 7 + 117)
		if n in SFX:
			x, pk = SFX[n]()
			x = norm(x, pk); p = os.path.join(ROOT, "assets/audio/sfx", n + ".ogg"); save_ogg(p, x, 3.0)
		else:
			x, lu = AMB[n]()
			x = x * 10 ** ((lu - lufs_of(x)) / 20); x = np.tanh(x * 1.2) / 1.2; p = os.path.join(ROOT, "assets/audio/ambience", n + ".ogg"); save_ogg(p, x, 2.0, 32000)
		if prev: spectro(os.path.join(prev, "au_%s.png" % n), np.pad(x, ((0, max(0, 60000 - len(x))), (0, 0))).astype(np.float64), n)
		print("%-9s %.2f s  %.0f kB  Spitze %.2f" % (n, len(x) / SR, os.path.getsize(p) / 1024, np.abs(x).max()))

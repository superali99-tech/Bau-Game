"""Kleines Orchester fuer die Spielmusik.

Noten werden in einer knappen Textschreibweise gesetzt, je Stimme als MIDI
ausgegeben, mit einem frei lizenzierten Instrumentensatz (MuseScore_General,
MIT-Lizenz) ohne Hall gerendert und hier in numpy auf einer Buehne verteilt,
mit einem selbst berechneten Saal versehen und gemastert.
"""
import math, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import numpy as np
import mido
import soundfile as sf
from scipy.signal import butter, sosfilt, oaconvolve

SR = 44100
SF = os.environ.get("PAX_SF", "/usr/share/sounds/sf3/MuseScore_General.sf3")
PC = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

# Name: Bank, Programm, Panorama, Hallanteil, Pegel dB, Vorlauf s, Dynamik ueber CC2, Tiefe (Laufzeit) s
PARTS = {
	"vl1":   (21, 49, -0.50, 0.32, 2.0, 0.07, True, 0.004),
	"vl2":   (26, 49, -0.25, 0.34, 0.0, 0.07, True, 0.006),
	"va":    (31, 49, 0.18, 0.34, -0.5, 0.07, True, 0.007),
	"vc":    (41, 49, 0.42, 0.30, 0.0, 0.07, True, 0.006),
	"cb":    (51, 49, 0.60, 0.26, 0.0, 0.07, True, 0.008),
	"vl1f":  (21, 48, -0.50, 0.30, 0.0, 0.02, True, 0.004),
	"vl2f":  (26, 48, -0.25, 0.32, -1.0, 0.02, True, 0.006),
	"vaf":   (31, 48, 0.18, 0.32, -0.5, 0.02, True, 0.007),
	"vcf":   (41, 48, 0.42, 0.28, 0.0, 0.02, True, 0.006),
	"cbf":   (51, 48, 0.60, 0.24, 0.0, 0.02, True, 0.008),
	"vltr":  (21, 44, -0.40, 0.36, -3.0, 0.03, True, 0.006),
	"vatr":  (31, 44, 0.15, 0.36, -3.0, 0.03, True, 0.007),
	"vlpz":  (20, 45, -0.45, 0.34, 1.0, 0.0, False, 0.005),
	"vapz":  (30, 45, 0.18, 0.34, 1.0, 0.0, False, 0.006),
	"vcpz":  (40, 45, 0.42, 0.30, 1.0, 0.0, False, 0.006),
	"cbpz":  (50, 45, 0.55, 0.28, 2.0, 0.0, False, 0.007),
	"solovl": (18, 40, -0.30, 0.38, 0.0, 0.05, True, 0.003),
	"solovc": (17, 42, 0.25, 0.36, 1.0, 0.05, True, 0.003),
	"fl":    (17, 73, -0.12, 0.40, -1.5, 0.02, True, 0.010),
	"picc":  (17, 72, -0.18, 0.42, -6.0, 0.01, True, 0.010),
	"pan":   (17, 75, -0.20, 0.44, -2.0, 0.02, True, 0.009),
	"ob":    (17, 68, 0.06, 0.40, -3.0, 0.02, True, 0.011),
	"eh":    (17, 69, 0.10, 0.42, -2.0, 0.02, True, 0.011),
	"cl":    (17, 71, -0.06, 0.40, -2.0, 0.02, True, 0.012),
	"bn":    (17, 70, 0.14, 0.38, -2.0, 0.02, True, 0.012),
	"hn":    (17, 60, -0.35, 0.50, 1.0, 0.03, True, 0.016),
	"tp":    (17, 56, 0.28, 0.44, -0.5, 0.01, True, 0.017),
	"tb":    (17, 57, 0.45, 0.42, -6.5, 0.02, True, 0.018),
	"tu":    (17, 58, 0.55, 0.38, -4.5, 0.02, True, 0.018),
	"choir": (17, 52, 0.0, 0.60, -2.0, 0.10, True, 0.022),
	"ooh":   (17, 53, 0.0, 0.62, -2.5, 0.10, True, 0.022),
	"harp":  (0, 46, -0.62, 0.40, 1.0, 0.0, False, 0.008),
	"lyra":  (0, 24, 0.22, 0.34, 0.0, 0.0, False, 0.004),
	"dulc":  (0, 15, -0.28, 0.40, -5.0, 0.0, False, 0.006),
	"cel":   (0, 8, -0.40, 0.50, -7.0, 0.0, False, 0.010),
	"tbell": (0, 14, 0.30, 0.60, -8.0, 0.0, False, 0.018),
	"timp":  (0, 47, 0.12, 0.42, 1.0, 0.0, False, 0.018),
	"taiko": (0, 116, 0.0, 0.40, 5.0, 0.0, False, 0.016),
	"bdrum": (8, 116, -0.08, 0.40, 7.0, 0.0, False, 0.018),
	"kit":   (128, 48, 0.0, 0.42, 0.0, 0.0, False, 0.018),
}

def pitch(s):
	m = re.fullmatch(r"([A-G])(##|#|bb|b)?(-?\d)", s)
	if not m:
		raise ValueError("Ton " + s)
	acc = {"#": 1, "##": 2, "b": -1, "bb": -2, None: 0}[m[2]]
	return 12 * (int(m[3]) + 1) + PC[m[1]] + acc

QUAL = {
	"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "maj7": (0, 4, 7, 11),
	"sus4": (0, 5, 7), "sus2": (0, 2, 7), "7sus4": (0, 5, 7, 10), "add9": (0, 4, 7, 14), "madd9": (0, 3, 7, 14),
	"m9": (0, 3, 7, 10, 14), "maj9": (0, 4, 7, 11, 14), "6": (0, 4, 7, 9), "m6": (0, 3, 7, 9), "dim": (0, 3, 6),
	"5": (0, 7), "9": (0, 4, 7, 10, 14),
}

def chord(s):
	"""'Bb7/D' -> (Grundton, Intervalle, Bass) als Tonklassen"""
	b = None
	if "/" in s:
		s, b = s.split("/")
	m = re.fullmatch(r"([A-G])(#|b)?(.*)", s)
	r = PC[m[1]] + {"#": 1, "b": -1, None: 0}[m[2]]
	bass = r if b is None else PC[b[0]] + (1 if b.endswith("#") else -1 if b.endswith("b") and len(b) > 1 else 0)
	return r % 12, QUAL[m[3]], bass % 12

class Song:
	def __init__(s, bpm, bar=4.0, seed=1):
		s.bar = bar
		s.tempo = [(0.0, bpm)]
		s.notes = {}
		s.dyns = {}
		s.rng = np.random.default_rng(seed)
		s.gains = {}
		s.checks = []      # (Beginn, Dauer, Akkord) fuer die Klangpruefung

	# --------------------------------------------------------- Zeit
	def ramp(s, beat, bpm):
		"""Tempo ab Schlag"""
		s.tempo.append((beat, bpm))
		s.tempo.sort()

	def sec(s, beat):
		t = 0.0
		for i, (b, bpm) in enumerate(s.tempo):
			e = s.tempo[i + 1][0] if i + 1 < len(s.tempo) else 1e9
			if beat <= b:
				break
			t += (min(beat, e) - b) * 60.0 / bpm
		return t

	def rit(s, a, b, lo, steps=8):
		"""Allmaehlich langsamer werden"""
		hi = [q for t, q in s.tempo if t <= a][-1]
		for i in range(steps):
			s.ramp(a + (b - a) * i / steps, hi + (lo - hi) * (i + 1) / steps)

	# --------------------------------------------------------- Noten
	def note(s, part, beat, dur, p, vel=80):
		s.notes.setdefault(part, []).append((beat, dur, int(p), vel))

	def play(s, parts, at, text, vel=84, shift=0, leg=1.0, check=True, swing=0.0):
		"""Melodie setzen: 'D4:3 A4:1 | F4+A4:2 r:2'. Kuerzel: > Akzent, ' kurz. at in Takten."""
		beat = at * s.bar
		start = beat
		if isinstance(parts, str):
			parts = parts.split()
		for n, bar in enumerate(text.split("|")):
			b0 = beat
			for tok in bar.split():
				acc = tok.startswith(">")
				tok = tok.lstrip(">")
				name, d = tok.rsplit(":", 1)
				short = d.endswith("'")
				d = float(eval(d.rstrip("'"), {"__builtins__": {}}))
				if name != "r":
					for q in name.split("+"):
						for part in parts:
							k = 0
							if "^" in part or "_" in part:
								k = 12 * (part.count("^") - part.count("_"))
							s.note(part.strip("^_"), beat, d * (0.5 if short else leg), pitch(q) + shift + k, min(127, vel + (16 if acc else 0)))
				beat += d
			if check and bar.strip() and abs(beat - b0 - s.bar) > 1e-6:
				raise ValueError("Takt %d hat %.3f Schlaege: %s" % (n + 1, beat - b0, bar))
		return (beat - start) / s.bar

	def dyn(s, parts, pts):
		"""Lautstaerkeverlauf: [(Takt, Wert 0-127), ...]"""
		for p in parts.split():
			s.dyns.setdefault(p, []).extend((t * s.bar, v) for t, v in pts)

	# --------------------------------------------------------- Harmonie
	@staticmethod
	def prog(text):
		"""'Dm:4 C:2 F:2' -> [(Dauer, Akkordname)]"""
		out = []
		for tok in text.replace("|", " ").split():
			n, d = tok.rsplit(":", 1)
			out.append((float(d), n))
		return out

	def mark(s, at, prog):
		b = at * s.bar
		for d, n in s.prog(prog):
			s.checks.append((b, d, n))
			b += d

	def pads(s, at, prog, parts="cb vc va vl2 vl1", vel=70, lo=36, top=81, leg=1.02, near=None, split=None):
		"""Akkorde als mehrstimmiger Satz mit ruhiger Stimmfuehrung.
		parts von tief nach hoch; die tiefste Stimme nimmt den Bass."""
		names = parts.split()
		n = len(names)
		base = {"cb": 33, "vc": 45, "va": 55, "vl2": 62, "vl1": 69, "tb": 50, "hn": 55, "tu": 34, "choir": 62, "ooh": 62, "bn": 45, "cl": 60, "fl": 72, "ob": 67, "tp": 64, "vatr": 57, "vltr": 67, "harp": 55}
		centers = near if near else [base.get(x.strip("^_").rstrip("f"), base.get(x.strip("^_"), 60)) for x in names]
		prev = list(centers)
		b = at * s.bar
		for d, name in s.prog(prog):
			r, iv, bass = chord(name)
			pcs = [(r + i) % 12 for i in iv]
			used = []
			cur = []
			# Bass
			cand = [bass + 12 * o for o in range(1, 9)]
			p0 = min(cand, key=lambda x: abs(x - (prev[0] * 0.35 + centers[0] * 0.65)))
			cur.append(p0)
			used.append(bass)
			for i in range(1, n):
				best, bp = 1e9, 60
				for x in range(max(int(centers[i]) - 13, cur[-1] - 1 if i > 1 else 24), int(centers[i]) + 13):
					if x % 12 not in pcs or x < cur[-1]:
						continue
					c = abs(x - prev[i]) * 1.0 + abs(x - centers[i]) * 0.35
					k = pcs.index(x % 12)
					if used.count(x % 12) > 0:
						c += 3.0 * used.count(x % 12)
						if k == 1:
							c += 5.0          # Terz nicht verdoppeln
					if x == cur[-1]:
						c += 4.0
					if x - cur[-1] in (1, 2):
						c += 3.0
					if c < best:
						best, bp = c, x
				cur.append(bp)
				used.append(bp % 12)
			for i, x in enumerate(names):
				s.note(x.strip("^_"), b, d * leg, cur[i], vel)
			prev = cur
			b += d

	def arp(s, part, at, prog, pat, step=0.5, vel=66, lo=48, hi=88, gate=1.6, accent=8):
		"""Gebrochene Akkorde; pat = Folge von Stufen im Akkordstapel ab lo"""
		b = at * s.bar
		for d, name in s.prog(prog):
			r, iv, bass = chord(name)
			pcs = sorted({(r + i) % 12 for i in iv})
			st = [x for x in range(lo, hi + 1) if x % 12 in pcs]
			# unterster Ton: Bass, wenn vorhanden
			while st and st[0] % 12 != bass and len(st) > 6 and bass in pcs:
				st.pop(0)
			n = int(round(d / step))
			for i in range(n):
				k = pat[i % len(pat)]
				if k is None:
					continue
				k = min(k, len(st) - 1)
				s.note(part, b + i * step, step * gate, st[k], vel + (accent if i % int(max(1, round(1 / step))) == 0 else 0) + int(s.rng.integers(-5, 6)))
			b += d

	def ostinato(s, part, at, prog, pat, step=0.5, vel=78, root=50, gate=0.55):
		"""Wiederkehrende Figur in Halbtoenen ueber dem Grundton"""
		b = at * s.bar
		for d, name in s.prog(prog):
			r, iv, bass = chord(name)
			base = root + ((bass - root) % 12)
			if base - root > 7:
				base -= 12
			for i in range(int(round(d / step))):
				k = pat[i % len(pat)]
				if k is None:
					continue
				if isinstance(k, str):          # Akkordton: '0','1','2','3' (3 = Oktave)
					j = int(k)
					q = base + (iv[j] if j < len(iv) else 12 + iv[j - len(iv)])
				else:
					q = base + k
				acc = 14 if i % int(round(1 / step)) == 0 else 0
				s.note(part, b + i * step, step * gate, q, min(127, vel + acc))
			b += d

	def roll(s, part, at, beats, p, v0, v1, rate=13.0):
		"""Wirbel mit Schweller"""
		a = at * s.bar
		n = max(2, int(beats * 60.0 / s.tempo[0][1] * rate))
		for i in range(n):
			x = i / (n - 1)
			s.note(part, a + beats * i / n, beats / n * 1.8, pitch(p) if isinstance(p, str) else p, int(v0 + (v1 - v0) * x * x) + int(s.rng.integers(-4, 5)))

	def hits(s, part, at, pat, p, bars=1, step=0.5, vel=90):
		"""Schlagmuster: 'X..x..x.' je Zeichen ein step; X laut, x mittel, o leise"""
		p = pitch(p) if isinstance(p, str) else p
		pat = pat.replace(" ", "").replace("|", "")
		n = int(round(bars * s.bar / step))
		for i in range(n):
			c = pat[i % len(pat)]
			if c == ".":
				continue
			v = {"X": vel, "x": int(vel * 0.76), "o": int(vel * 0.5)}[c]
			s.note(part, at * s.bar + i * step, step * 1.5, p, max(1, min(127, v + int(s.rng.integers(-5, 6)))))

	# --------------------------------------------------------- Klang
	def end(s):
		return max(s.sec(b + d) for l in s.notes.values() for b, d, p, v in l)

	def render(s, tail=4.0, lufs=-17.0, fade_in=0.0, fade_out=0.0, wet=1.0, rt=2.7, length=None):
		total = int((s.end() + tail if length is None else length) * SR)
		tmp = tempfile.mkdtemp(prefix="pax_")
		jobs = []
		for part, l in s.notes.items():
			jobs.append((part, l))
		def one(job):
			part, l = job
			return part, s._part(part, l, tmp, total)
		with ThreadPoolExecutor(4) as ex:
			res = list(ex.map(one, jobs))
		dry = np.zeros((total, 2), np.float32)
		send = np.zeros((total, 2), np.float32)
		s.levels = {}
		for part, x in res:
			bank, prg, pan, w, gain, lead, cc, dist = PARTS[part]
			g = 10 ** ((gain + s.gains.get(part, 0.0)) / 20)
			x = x * g
			s.levels[part] = float(20 * np.log10(np.sqrt((x ** 2).mean()) + 1e-9))
			# Buehne: Breite verringern, verschieben, Laufzeit
			mid = x.mean(1)
			side = (x[:, 0] - x[:, 1]) * 0.25
			a = (pan * 0.8 + 1) * math.pi / 4
			d = int(dist * SR)
			itd = int(abs(pan) * 0.00045 * SR)
			l = np.concatenate([np.zeros(d + (itd if pan > 0 else 0), np.float32), mid * math.cos(a) + side])[:total]
			r = np.concatenate([np.zeros(d + (itd if pan < 0 else 0), np.float32), mid * math.sin(a) - side])[:total]
			y = np.stack([l, r], 1).astype(np.float32) * 1.25
			dry += y * (1.0 - w * 0.55)
			send += y * w
		ir = hall(rt)
		sm = send.mean(1)
		rev = np.stack([oaconvolve(send[:, 0] * 0.7 + sm * 0.3, ir[:, 0])[:total], oaconvolve(send[:, 1] * 0.7 + sm * 0.3, ir[:, 1])[:total]], 1)
		return master(dry + rev * wet, lufs, fade_in, fade_out)

	def _part(s, part, l, tmp, total):
		bank, prg, pan, w, gain, lead, cc, dist = PARTS[part]
		rng = np.random.default_rng(abs(hash(part)) % 9999 if False else sum(map(ord, part)))
		TPS = 960.0
		ev = []
		ch = 9 if bank == 128 else 0
		ev.append((0, 0, mido.Message("control_change", channel=ch, control=0, value=min(bank, 127))))
		ev.append((0, 1, mido.Message("program_change", channel=ch, program=prg)))
		ev.append((0, 2, mido.Message("control_change", channel=ch, control=7, value=110)))
		ev.append((0, 2, mido.Message("control_change", channel=ch, control=10, value=64)))
		ev.append((0, 2, mido.Message("control_change", channel=ch, control=91, value=0)))
		ev.append((0, 2, mido.Message("control_change", channel=ch, control=93, value=0)))
		pre = 0.25                                        # Vorlauf der Datei
		if cc:
			pts = sorted(s.dyns.get(part, [(0.0, 80)]))
			t_end = max(b + d for b, d, p, v in l)
			tb = np.arange(0.0, t_end + 0.25, 0.125)
			xs, ys = [p[0] for p in pts], [p[1] for p in pts]
			v = np.interp(tb, xs, ys)
			v = v + np.interp(tb, np.arange(0, t_end + 4, 1.7), rng.normal(0, 2.2, len(np.arange(0, t_end + 4, 1.7))))
			last = -1
			for b, x in zip(tb, v):
				x = int(np.clip(x, 1, 127))
				if x != last:
					ev.append(((s.sec(b) + pre - 0.02) * TPS, 3, mido.Message("control_change", channel=ch, control=2, value=x)))
					last = x
			ev.append((0, 2, mido.Message("control_change", channel=ch, control=1, value=22 if part in ("solovl", "solovc", "fl", "ob", "eh") else 8)))
		by = {}
		for b, d, p, v in sorted(l):
			t0 = s.sec(b) + pre - lead + rng.normal(0, 0.006 if not bank == 128 else 0.003)
			t1 = s.sec(b + d) + pre - lead * 0.6
			vv = int(np.clip(v + rng.normal(0, 2.5), 1, 127))
			t1 = max(t1, t0 + 0.03)
			# gleicher Ton darf sich nicht selbst abschneiden
			if p in by and by[p][1] > t0 - 0.004:
				by[p][1] = max(by[p][0] + 0.02, t0 - 0.004)
			n = [t0, t1, p, vv]
			by[p] = n
			ev.append(n)
		out = []
		for e in ev:
			if isinstance(e, list):
				t0, t1, p, vv = e
				out.append((t0 * TPS, 5, mido.Message("note_on", channel=ch, note=p, velocity=vv)))
				out.append((t1 * TPS, 4, mido.Message("note_off", channel=ch, note=p, velocity=0)))
			else:
				out.append(e)
		out.sort(key=lambda e: (e[0], e[1]))
		mf = mido.MidiFile(ticks_per_beat=480)
		tr = mido.MidiTrack()
		mf.tracks.append(tr)
		tr.append(mido.MetaMessage("set_tempo", tempo=500000))
		last = 0
		for t, _, m in out:
			t = int(max(t, last))
			tr.append(m.copy(time=t - last))
			last = t
		tr.append(mido.MetaMessage("end_of_track", time=int(2.5 * TPS)))
		mid, wav = os.path.join(tmp, part + ".mid"), os.path.join(tmp, part + ".wav")
		mf.save(mid)
		subprocess.run(["fluidsynth", "-ni", "-g", "0.5", "-R", "0", "-C", "0", "-r", str(SR), "-O", "float", "-o", "synth.dynamic-sample-loading=1", "-o", "synth.polyphony=512", "-F", wav, SF, mid], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
		x, sr = sf.read(wav, dtype="float32", always_2d=True)
		os.remove(wav)
		os.remove(mid)
		x = x[int(pre * SR):]
		if len(x) < total:
			x = np.concatenate([x, np.zeros((total - len(x), 2), np.float32)])
		return x[:total]

	# --------------------------------------------------------- Pruefung
	def clashes(s, melody):
		"""Lange Melodietoene, die sich mit dem Akkord reiben (kleine Sekunde/None)"""
		out = []
		for part in melody.split():
			for b, d, p, v in sorted(s.notes.get(part, [])):
				if d < 0.9:
					continue
				for cb, cd, n in s.checks:
					o = min(b + d, cb + cd) - max(b, cb)
					if o < 0.9:
						continue
					r, iv, bass = chord(n)
					pcs = {(r + i) % 12 for i in iv}
					if p % 12 in pcs:
						continue
					if (p - 1) % 12 in pcs:
						out.append("%s Takt %.2f: %s ueber %s" % (part, b / s.bar + 1, "C C# D Eb E F F# G Ab A Bb B".split()[p % 12], n))
		return out

_halls = {}
def hall(rt=2.7):
	"""Selbst berechneter Saal: fruehe Reflexionen und frequenzabhaengig ausklingendes Rauschen"""
	if rt in _halls:
		return _halls[rt]
	rng = np.random.default_rng(117)
	n = int(rt * 1.25 * SR)
	t = np.arange(n) / SR
	ir = np.zeros((n, 2))
	bands = [(60, 200, 1.05), (200, 500, 1.1), (500, 1200, 1.0), (1200, 2800, 0.85), (2800, 6000, 0.6), (6000, 12000, 0.36)]
	for lo, hi, k in bands:
		sos = butter(2, [lo, hi], "bandpass", fs=SR, output="sos")
		for c in range(2):
			z = sosfilt(sos, rng.normal(0, 1, n))
			ir[:, c] += z * np.exp(-6.9 * t / (rt * k)) * (1.0 - np.exp(-t / 0.028))
	pre = int(0.024 * SR)
	ir = np.concatenate([np.zeros((pre, 2)), ir])[:n]
	for i in range(14):
		for c in range(2):
			d = int((0.011 + 0.0058 * i + rng.uniform(0, 0.005)) * SR)
			ir[d, c] += rng.choice([-1, 1]) * 9.0 * 0.82 ** i
	ir /= np.sqrt((ir ** 2).sum(0)).mean()
	_halls[rt] = (ir * 0.9).astype(np.float32)
	return _halls[rt]

def lufs_of(x):
	import pyloudnorm
	return pyloudnorm.Meter(SR).integrated_loudness(x)

def master(x, lufs, fade_in=0.0, fade_out=0.0):
	x = sosfilt(butter(2, 30, "highpass", fs=SR, output="sos"), x, axis=0)
	# sanfter Verdichter auf dem Summenpegel
	e = np.sqrt(sosfilt(butter(1, 3.0, "lowpass", fs=SR, output="sos"), (x ** 2).mean(1)).clip(1e-12))
	ref = np.percentile(e, 90)
	g = np.where(e > ref * 0.6, (ref * 0.6 / e) ** 0.35, 1.0)
	x = x * g[:, None]
	n = len(x)
	if fade_in > 0:
		k = int(fade_in * SR)
		x[:k] *= np.linspace(0, 1, k)[:, None] ** 1.5
	if fade_out > 0:
		k = int(fade_out * SR)
		x[n - k:] *= np.linspace(1, 0, k)[:, None] ** 1.5
	x = x * 10 ** ((lufs - lufs_of(x)) / 20)
	# Spitzenbegrenzer mit Vorausschau
	lim = 10 ** (-1.2 / 20)
	pk = np.abs(x).max(1)
	need = np.minimum(1.0, lim / np.maximum(pk, 1e-9))
	from scipy.ndimage import minimum_filter1d, uniform_filter1d
	w = int(0.006 * SR) | 1
	need = uniform_filter1d(minimum_filter1d(need, w * 2 + 1), w)
	return (x * need[:, None]).clip(-lim, lim).astype(np.float32)

def save_ogg(path, x, q=4.0, rate=SR):
	os.makedirs(os.path.dirname(path), exist_ok=True)
	ch = 1 if x.ndim == 1 else x.shape[1]
	p = subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-ar", str(rate), "-c:a", "libvorbis", "-q:a", str(q), "-map_metadata", "-1", path], input=x.astype(np.float32).tobytes(), check=True)

def spectro(path, x, title=""):
	"""Kontrollbild: Pegelverlauf und Spektrum"""
	from PIL import Image, ImageDraw
	m = x.mean(1) if x.ndim > 1 else x
	n, hop = 2048, max(512, len(m) // 1100)
	fr = np.lib.stride_tricks.sliding_window_view(m, n)[::hop] * np.hanning(n)
	S = 20 * np.log10(np.abs(np.fft.rfft(fr, axis=1)) + 1e-6)
	f = np.fft.rfftfreq(n, 1 / SR)
	ys = np.geomspace(40, 14000, 300)
	im = np.stack([S[:, np.searchsorted(f, y)] for y in ys[::-1]])
	im = ((im + 45) / 85).clip(0, 1)
	rgb = np.stack([im ** 0.8, im ** 1.6, im ** 3], 2)
	img = Image.fromarray((rgb * 255).astype(np.uint8)).resize((1100, 300))
	out = Image.new("RGB", (1100, 380), (12, 10, 8))
	out.paste(img, (0, 0))
	d = ImageDraw.Draw(out)
	k = max(1, len(m) // 1100)
	r = np.sqrt((m[:k * 1100].reshape(1100, k) ** 2).mean(1)) if len(m) >= k * 1100 else np.zeros(1100)
	for i, v in enumerate(r[:1100]):
		h = max(0.0, (20 * math.log10(v + 1e-6) + 50) / 45 * 76)
		d.line([(i, 379), (i, 379 - h)], fill=(220, 180, 90))
	d.text((6, 4), "%s  %.1f s  %.1f LUFS" % (title, len(m) / SR, lufs_of(x if x.ndim > 1 else np.stack([x, x], 1))), fill=(255, 240, 200))
	out.save(path)

"""Eigene Kompositionen fuer PAX ROMANA.

Aufruf: python music.py [theme day1 day2 day3 night war fanfare defeat unlock alarm trailer] [--check]
Schreibt nach assets/audio/music bzw. assets/audio/sfx, den Trailer nach builds/trailer.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from orchestra import Song, pitch, save_ogg, spectro

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CRASH, SWELL, SNARE, TAMB, TRI, RIDE = 57, 59, 38, 54, 81, 51

# ------------------------------------------------------------------ Hauptthema
A_MEL = "D4:3 A4:1 | G4:2 F4:1 E4:1 | F4:3 C5:1 | A4:4 | Bb4:3 A4:.5 G4:.5 | A4:2 F4:1 D4:1 | G4:2 F4:1 E4:1 | D4:4"
A_HAR = "Dm:4 C:4 F:4 Am:4 Bb:4 F/A:4 Gm7:2 A:2 Dm:4"
A2_MEL = "D4:3 A4:1 | C5:2 Bb4:1 A4:1 | D5:3 E5:1 | C5:4 | Bb4:1.5 C5:.5 D5:2 | A4:2 G4:1 F4:1 | E4:1 F4:1 G4:1 E4:1 | D4:4"
A2_HAR = "Dm:4 F/C:4 Bb:4 F:4 Gm:4 Dm/F:4 A7:4 Dm:4"
B_MEL = "F4:1 G4:1 A4:2 | C5:3 A4:1 | Bb4:2 A4:1 G4:1 | A4:4 | F4:1 G4:1 A4:2 | D5:3 C5:1 | Bb4:1 A4:1 G4:1 F4:1 | G4:2 A4:2"
B_HAR = "F:4 Am:4 Gm7:4 Dm:4 Bb:2 F/A:2 Dm:4 Gm7:4 C:2 A:2"

def theme():
	s = Song(78, 4, seed=3)
	# Einleitung
	s.note("cb", 0, 8.1, 38)
	s.note("vc", 0, 8.1, 50)
	s.note("vc", 0, 8.1, 45)
	s.roll("timp", 1, 4, "D2", 14, 44)
	h = "Dm:4 F/C:4 Bb:4 F/A:4 Gm7:4 Asus4:2 A:2"
	s.pads(2, h, "cb vc va vl2", 60)
	s.pads(4, "Bb:4 F/A:4 Gm7:4 Asus4:2 A:2", "ooh_ ooh ooh", 60, near=[50, 62, 69])
	s.arp("harp", 2, h, [0, 2, 3, 4, 5, 4, 3, 2], 0.5, 58, 50)
	s.play("eh", 2, "A4:2 D5:1 E5:1 | F5:1.5 E5:.5 C5:2 | D5:3 C5:.5 Bb4:.5 | A4:4 | Bb4:2 A4:1 G4:1 | A4:3.5 r:.5")
	s.mark(2, h)
	s.roll("kit", 7, 4, SWELL, 6, 60, 16)
	s.roll("timp", 7, 4, "A2", 16, 66)
	# A: Hoerner und Celli
	s.play("hn vc", 8, A_MEL)
	s.pads(8, A_HAR, "cb va vl2 vl1", 62)
	s.pads(8, A_HAR, "bn_ cl", 55, near=[38, 57])
	s.arp("harp", 8, A_HAR, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, 62, 48)
	s.mark(8, A_HAR)
	for b in (8, 10, 12, 14):
		s.note("timp", b * 4, 2, 38 if b != 10 else 41, 62)
	s.play("ob", 12, "r:2 D5:1 C5:1 | C5:4 | Bb4:2 A4:1 C#5:1 | D5:4")
	# A2: Violinen, Gegenstimme in den Hoernern
	s.roll("kit", 15, 4, SWELL, 6, 64, 16)
	s.play("vl1^ vl2", 16, A2_MEL)
	s.play("fl^", 16, A2_MEL, vel=66)
	s.play("hn", 16, "r:2 F4:1 E4:1 | F4:4 | D4:2 F4:2 | A4:3 G4:1 | G4:4 | F4:2 D4:2 | C#4:2 E4:2 | D4:4")
	s.pads(16, A2_HAR, "cb vc va", 72)
	s.pads(16, A2_HAR, "ooh_ choir choir", 62, near=[50, 62, 69])
	s.ostinato("vaf", 16, A2_HAR, ["0", "2", "3", "2"], 0.5, 58, 50, 0.8)
	s.arp("harp", 16, A2_HAR, [0, 2, 4, 5, 6, 7, 6, 4], 0.5, 66, 46)
	s.mark(16, A2_HAR)
	s.hits("bdrum", 16, "x.....o. o.......", 48, 8, 0.5, 62)
	s.hits("timp", 16, "x.......", "D2", 1, 0.5, 80)
	s.hits("timp", 20, "x.......", "G2", 1, 0.5, 80)
	s.hits("timp", 22, "x...x...", "A2", 1, 0.5, 80)
	s.note("kit", 64, 4, CRASH, 58)
	# B: hell, Trompeten
	s.play("tp ob", 24, B_MEL)
	s.play("vl1^", 24, B_MEL, vel=78)
	s.pads(24, B_HAR, "tu tb tb hn", 62, near=[34, 46, 53, 60])
	s.pads(24, B_HAR, "cb vc va vl2", 76)
	s.ostinato("vaf", 24, B_HAR, ["0", "1", "2", "1"], 0.5, 64, 55, 0.6)
	s.ostinato("vcf", 24, B_HAR, ["0", None, "0", "0"], 0.5, 66, 43, 0.6)
	s.hits("kit", 24, "x..xx.x. x..xx.xx", SNARE, 8, 0.5, 44)
	s.hits("timp", 24, "X..x...x X.......", "F2", 2, 0.5, 78)
	s.hits("timp", 27, "X...x...", "D2", 1, 0.5, 78)
	s.hits("timp", 31, "X...X.X.", "A2", 1, 0.5, 86)
	s.mark(24, B_HAR)
	# Steigerung ueber dem Orgelpunkt A
	h = "Asus4:4 Bb/A:4 Gm/A:4 A7:4"
	s.pads(32, h, "cb vc", 80, near=[33, 45])
	s.pads(32, h, "vatr vatr vltr vltr", 80, near=[57, 62, 69, 74])
	s.pads(32, h, "tu tb tb", 74, near=[33, 45, 52])
	s.play("hn", 32, "A3:1 Bb3:1 A3:1 G3:1 | Bb3:1 C4:1 Bb3:1 A3:1 | D4:1 C4:1 Bb3:1 D4:1 | E4:2 C#4:1 E4:1")
	s.play("tp", 34, "D4:1 C4:1 Bb3:1 D4:1 | E4:2 G4:1 A4:1")
	s.roll("timp", 32, 16, "A2", 30, 100)
	s.hits("taiko", 32, "x...x... x...x.x. x.x.x.x. xxxxxxxx", 55, 4, 0.5, 84)
	s.roll("kit", 34, 8, SWELL, 6, 92, 16)
	s.pads(34, "Gm/A:4 A7:4", "choir_ choir choir", 78, near=[53, 62, 69])
	s.mark(32, h)
	# Tutti
	har = A_HAR + " " + "Dm:4 F/C:4 Bb:4 F:4 Gm:4 Dm/F:4 A7:4 D:4"
	s.play("tp hn vl1^", 36, A_MEL, vel=98)
	s.play("tp hn vl1^", 44, A2_MEL, vel=104)
	s.play("fl^ ob", 36, A_MEL, vel=84)
	s.play("fl^ ob^", 44, A2_MEL, vel=88)
	s.pads(36, har, "tu tb tb tb", 88, near=[34, 46, 53, 58])
	s.pads(36, har, "cb vc va", 92)
	s.pads(36, har, "choir_ choir choir choir", 88, near=[50, 62, 67, 74])
	s.ostinato("vaf", 36, har, ["0", "1", "2", "3", "2", "1", "2", "1"], 0.25, 74, 50, 0.7)
	s.ostinato("vl2f", 36, har, ["2", "3", "4", "3", "2", "3", "4", "3"], 0.25, 72, 55, 0.7)
	s.ostinato("vcf", 36, har, ["0", None, "0", None, "0", "0", "0", None], 0.5, 82, 38, 0.6)
	s.arp("harp", 36, har, [0, 2, 4, 6, 8, 6, 4, 2], 0.5, 82, 46)
	s.mark(36, har)
	roots = {0: "D2", 1: "C2", 2: "F2", 3: "A2", 4: "Bb2", 5: "A2", 6: "G2", 7: "D2", 8: "D2", 9: "C2", 10: "Bb2", 11: "F2", 12: "G2", 13: "F2", 14: "A2", 15: "D2"}
	for i, n in roots.items():
		s.hits("timp", 36 + i, "X.....xx" if i % 2 == 0 else "X...x.x.", n, 1, 0.5, 96)
	s.hits("bdrum", 36, "X.......x..o....", 48, 16, 0.5, 92)
	s.hits("taiko", 36, "X...x..xx...x.x.", 55, 15, 0.5, 80)
	s.hits("kit", 36, "x..xx.x.x..xx.xx", SNARE, 15, 0.5, 56)
	for b in (36, 40, 44, 48):
		s.note("kit", b * 4, 4, CRASH, 96)
	s.roll("kit", 43, 4, SWELL, 10, 90, 16)
	s.roll("kit", 50, 4, SWELL, 10, 104, 16)
	s.note("kit", 51 * 4, 4, CRASH, 112)
	s.note("tbell", 51 * 4, 4, 62, 80)
	s.roll("timp", 51, 4, "D2", 100, 40)
	s.rit(48.5 * 4, 51 * 4, 62)
	# Nachklang in D-Dur
	h = "Gm/D:4 D:4 Gm/D:4 D:8"
	s.pads(52, h, "cb vc va vl2 vl1", 60)
	s.pads(52, h, "ooh_ ooh ooh", 56, near=[50, 57, 66])
	s.arp("harp", 52, "Gm/D:4 D:4 Gm/D:4 D:4", [0, 2, 3, 4, 5, 4, 3, 2], 0.5, 54, 50)
	s.note("harp", 56 * 4, 6, 50, 60)
	s.note("harp", 56 * 4 + .08, 6, 62, 56)
	s.note("harp", 56 * 4 + .16, 6, 69, 54)
	s.note("harp", 56 * 4 + .24, 6, 78, 54)
	s.play("eh", 52, "Bb4:2 A4:1 G4:1 | A4:3 F#4:1 | G4:1 A4:1 Bb4:2 | A4:4")
	s.mark(52, h)
	s.ramp(52 * 4, 72)
	# Lautstaerken
	s.dyn("cb vc", [(0, 26), (2, 44), (6, 50), (8, 60), (12, 74), (15, 56), (16, 72), (20, 86), (23, 70), (24, 78), (32, 60), (36, 108), (51, 112), (51.8, 80), (52, 46), (56, 40), (58, 14)])
	s.dyn("va vl2 vl1", [(0, 20), (2, 34), (5, 46), (7, 40), (8, 46), (12, 58), (15, 44), (16, 78), (19, 90), (22, 84), (23, 60), (24, 80), (29, 94), (32, 58), (36, 106), (44, 108), (50, 118), (51.7, 84), (52, 44), (56, 38), (58, 12)])
	s.dyn("eh", [(2, 58), (3.5, 78), (5, 62), (7, 58), (8, 30), (52, 60), (53, 70), (55, 60), (56, 30)])
	s.dyn("ooh", [(4, 30), (7, 52), (8, 24), (16, 46), (20, 64), (23, 44), (52, 46), (56, 40), (58, 10)])
	s.dyn("hn", [(8, 68), (10, 82), (11.5, 74), (12, 86), (15, 62), (16, 56), (20, 72), (24, 60), (32, 62), (36, 104), (44, 108), (50.5, 118), (51.9, 60)])
	s.dyn("ob", [(12, 56), (15, 60), (24, 78), (32, 60), (36, 90), (52, 60)])
	s.dyn("bn cl", [(8, 48), (16, 50)])
	s.dyn("fl", [(16, 60), (20, 74), (24, 40), (36, 92), (51, 100)])
	s.dyn("choir", [(16, 40), (20, 62), (23, 40), (34, 50), (36, 100), (44, 104), (51, 116), (51.9, 60)])
	s.dyn("tp", [(24, 74), (29, 88), (31.9, 70), (34, 72), (36, 98), (44, 102), (51, 114), (51.9, 60)])
	s.dyn("tb tu", [(24, 52), (32, 50), (36, 96), (44, 98), (51, 112), (51.9, 60)])
	s.dyn("vatr vltr", [(32, 34), (36, 104)])
	s.dyn("vaf vl2f vcf", [(16, 46), (20, 60), (24, 60), (32, 66), (36, 82), (51, 90)])
	return s, dict(lufs=-16.5, tail=3.5, fade_out=2.0), "eh hn vl1 tp ob fl"

# ------------------------------------------------------------------ Morgen ueber Hesperia
def day1():
	s = Song(82, 4, seed=5)
	am = "B4:1.5 A4:.5 G4:1 D4:1 | E4:1 G4:1 A4:2 | B4:1.5 C5:.5 D5:1 B4:1 | A4:4 | C5:1.5 B4:.5 A4:1 G4:1 | B4:1 A4:1 E4:2 | D4:1 G4:1 F#4:1 A4:1 | G4:4"
	ah = "G:4 C:2 Am:2 G/B:4 D:4 Am:2 C:2 Em:4 Dsus4:2 D:2 G:4"
	bm = "E5:2 D5:1 B4:1 | C5:1 B4:1 A4:2 | D5:2 C5:1 A4:1 | B4:4 | E5:1.5 D5:.5 B4:1 G4:1 | A4:1 B4:1 C5:2 | B4:1 A4:1 G4:1 E4:1 | A4:2 D4:2"
	bh = "Em:4 Am:4 D7:4 G:4 Cmaj7:4 Am:4 Em:4 D:4"
	pat = [0, 2, 4, 5, 6, 5, 4, 2]
	h = "G:4 C/G:4 G:4 D/F#:4"
	s.arp("harp", 0, h, pat, 0.5, 60, 50)
	s.pads(1, "C/G:4 G:4 D/F#:4", "vc va vl2", 52)
	s.play("cl", 2, "r:2 B4:1 D5:1 | A4:4")
	s.mark(0, h)
	# A Floete
	def bed(at, har, harp=60, strings="vc va vl2", v=58, bass=True):
		s.arp("harp", at, har, pat, 0.5, harp, 48)
		s.pads(at, har, strings, v)
		s.mark(at, har)
		if bass:
			b = at * 4
			from orchestra import chord
			for d, n in s.prog(har):
				r, iv, bs = chord(n)
				p = 36 + bs if bs >= 2 else 48 + bs
				k = 0.0
				while k < d - 0.01:
					s.note("cbpz", b + k, 1.2, p, 66 if k == 0 else 52)
					k += 2.0
				b += d
	bed(4, ah)
	s.play("fl", 4, am, shift=12)
	bed(12, ah, 56, "vc va vl2")
	s.play("vl1", 12, am)
	s.play("cl", 12, "B3:2 D4:2 | C4:2 E4:2 | D4:2 G4:2 | F#4:1 E4:1 D4:2 | C4:2 E4:2 | G4:2 B3:2 | A3:2 C4:2 | B3:4")
	s.play("fl", 16, "r:4 | r:2 G5:1 F#5:1 | G5:2 F#5:2 | D5:4")
	# B Oboe
	bed(20, bh, 58, "vc va vl2 vl1", 56)
	s.play("ob", 20, bm)
	s.pads(20, bh, "hn_ hn", 50, near=[47, 55])
	bed(28, bh, 60, "vc va vl2 vl1", 60, True)
	s.play("solovc", 28, bm, shift=-12)
	s.play("fl", 28, "r:4 | r:2 E5:1 C5:1 | F#5:3 D5:1 | G5:2 D5:2 | r:4 | r:2 E5:1 A5:1 | G5:3 E5:1 | F#5:2 D5:2")
	# Zwischenspiel
	h = "G:4 Em:4 C:4 D:4"
	s.arp("harp", 36, h, [0, 3, 5, 7, 8, 7, 5, 3], 0.5, 60, 48)
	s.pads(36, h, "vc va vl2", 50)
	s.play("cl", 36, "D5:1 B4:1 G4:2 | r:4 | E5:1 C5:1 G4:2 | r:4")
	s.play("ob", 37, "B4:1 G4:1 E4:2 | r:4 | A4:1 F#4:1 D4:2")
	s.mark(36, h)
	# A Tutti
	bed(40, ah, 66, "cb vc va vl2", 74, False)
	s.play("vl1^", 40, am)
	s.play("fl", 40, am, shift=12)
	s.play("hn", 40, "D4:4 | E4:2 E4:2 | D4:4 | F#4:2 D4:2 | E4:4 | G4:2 E4:2 | D4:2 C4:2 | B3:4")
	s.hits("timp", 40, "x.......", "G2", 1, 0.5, 50)
	s.hits("timp", 47, "x.......", "G2", 1, 0.5, 46)
	s.note("kit", 160, 3, TRI, 40)
	s.roll("kit", 39, 4, SWELL, 5, 44, 15)
	# Ausklang
	h = "C:4 G/B:4 Am7:2 D:2 G:8"
	s.arp("harp", 48, "C:4 G/B:4 Am7:2 D:2 G:4", pat, 0.5, 54, 48)
	s.pads(48, h, "cb vc va vl2 vl1", 56)
	s.play("fl", 48, "E5:2 D5:1 C5:1 | B4:3 D5:1 | C5:2 A4:2 | B4:4")
	s.note("harp", 52 * 4, 6, 43, 56)
	s.note("harp", 52 * 4 + .1, 6, 59, 52)
	s.note("harp", 52 * 4 + .2, 6, 67, 52)
	s.mark(48, h)
	s.rit(49 * 4, 52 * 4, 62)
	s.dyn("vc va vl2", [(0, 24), (4, 40), (8, 48), (12, 46), (16, 52), (20, 42), (24, 52), (28, 46), (36, 38), (40, 70), (44, 78), (48, 48), (51, 40), (53, 14)])
	s.dyn("cb", [(40, 66), (48, 48), (53, 14)])
	s.dyn("vl1", [(12, 66), (14, 80), (16, 74), (18, 82), (20, 40), (28, 42), (36, 40), (40, 82), (44, 92), (47, 74), (48, 44), (53, 12)])
	s.dyn("fl", [(4, 66), (6, 80), (8, 72), (10, 80), (12, 60), (16, 58), (28, 60), (40, 78), (44, 86), (48, 66), (52, 48)])
	s.dyn("ob", [(20, 66), (22, 82), (24, 70), (26, 82), (28, 60), (37, 64)])
	s.dyn("cl", [(2, 56), (12, 54), (16, 62), (20, 40), (36, 66)])
	s.dyn("solovc", [(28, 72), (30, 90), (32, 80), (34, 92), (36, 60)])
	s.dyn("hn", [(20, 34), (28, 40), (40, 58), (44, 68), (48, 40)])
	s.gains.update({"hn": -1.0})
	return s, dict(lufs=-18.0, tail=3.0, fade_out=2.0), "fl vl1 ob solovc cl hn"

# ------------------------------------------------------------------ Auf dem Forum
def day2():
	s = Song(286, 6, seed=7)          # Zaehlzeit = Achtel, 6/8
	am = "A4:2 B4:1 C5:2 D5:1 | E5:3 E5:2 D5:1 | C5:2 D5:1 B4:2 G4:1 | A4:3 r:3 | A4:2 B4:1 C5:2 D5:1 | E5:2 F#5:1 G5:2 E5:1 | D5:1 C5:1 B4:1 C5:2 B4:1 | A4:5 r:1"
	ah = "Am:6 Am:6 C:3 G:3 Am:6 Am:6 C:6 G:3 C:3 Am:6"
	bm = "G5:3 E5:2 F#5:1 | G5:2 F#5:1 E5:3 | D5:3 B4:2 C5:1 | D5:2 C5:1 B4:3 | C5:3 A4:2 B4:1 | C5:2 D5:1 E5:3 | D5:1 C5:1 B4:1 A4:1 B4:1 G4:1 | A4:5 r:1"
	bh = "Em:6 C:6 G:6 G/B:6 Am:6 C:6 G:6 Am:6"
	cm = "E4:3 F#4:3 | G4:6 | D4:3 E4:2 F#4:1 | E4:6 | C4:3 D4:3 | E4:4 G4:2 | F#4:3 D4:3 | E4:6"
	ch = "Em:6 C:6 G:6 Am:6 Am:6 C:6 D:6 Em:6"
	ch2 = "Em:6 C:6 G:6 Am:6 Am:6 C:6 D:6 E:6"
	from orchestra import chord
	def bass(at, har, v=70):
		b = at * 6
		for d, n in s.prog(har):
			r, iv, bs = chord(n)
			p = 36 + bs if bs >= 4 else 48 + bs
			f = p + 7 if p + 7 < 52 else p - 5
			k = 0
			while k < d:
				s.note("cbpz", b + k, 2.0, p if (k // 3) % 2 == 0 else f, v if k == 0 else v - 14)
				s.note("vcpz", b + k, 1.5, (p if (k // 3) % 2 == 0 else f) + 12, v - 10)
				k += 3
			b += d
	def lute(at, har, v=66):
		s.arp("lyra", at, har, [0, 3, 4, 5, 4, 3], 1, v, 45, gate=1.8, accent=0)
	def perc(at, bars, t=52, d=58):
		s.hits("kit", at, "x.oX.o x.ox.x", TAMB, bars, 1, t)
		s.hits("bdrum", at, "X..x.o X..x..", 60, bars, 1, d)
		s.hits("taiko", at, "..o..x ..o.oo", 67, bars, 1, d - 14)
	# Einleitung
	h = "Am:6 G:6 Am:6 G:6 Am:6 C:6 G:6 Am:6"
	perc(0, 8, 46, 54)
	lute(2, "Am:6 G:6 Am:6 C:6 G:6 Am:6", 62)
	bass(4, "Am:6 C:6 G:6 Am:6", 60)
	s.play("pan", 5, "r:3 E5:2 D5:1 | C5:2 D5:1 B4:3 | A4:5 r:1")
	at = 8
	def block(at, har, lv=66, bv=70, t=52, d=58):
		lute(at, har, lv); bass(at, har, bv); perc(at, len(s.prog(har)) and int(sum(x for x, _ in s.prog(har)) / 6), t, d); s.mark(at, har)
	block(8, ah); s.play("ob", 8, am, vel=84)
	block(16, ah); s.play("fl", 16, am, shift=12, vel=84); s.play("ob", 16, am, vel=70)
	s.pads(16, ah, "va vl2", 50)
	block(24, bh); s.play("fl", 24, bm, vel=88)
	s.pads(24, bh, "va vl2", 54)
	block(32, bh, 66, 74); s.play("vl1f", 32, bm, vel=84); s.play("fl", 32, bm, shift=12, vel=74)
	s.pads(32, bh, "vc va vl2", 60)
	block(40, ah, 70, 78); s.play("vl1f ob", 40, am, vel=88); s.play("cl", 40, "C4:6 | E4:6 | E4:3 D4:3 | C4:6 | C4:6 | E4:3 G4:3 | D4:3 E4:3 | C4:6")
	s.pads(40, ah, "va vl2", 60)
	# ruhiger Mittelteil
	lute(48, ch, 58); lute(56, ch2, 58); bass(48, ch, 56); bass(56, ch2, 58)
	s.mark(48, ch); s.mark(56, ch2)
	s.hits("bdrum", 48, "x....o", 60, 16, 1, 46)
	s.play("solovc", 48, cm, vel=84)
	s.play("cl", 56, cm, vel=80, shift=0)
	s.play("fl", 56, "r:6 | r:3 E5:3 | D5:6 | r:3 C5:3 | r:6 | r:3 G5:3 | A5:3 F#5:3 | G#5:6")
	s.pads(48, ch, "va vl2 vl1", 50); s.pads(56, ch2, "va vl2 vl1", 58)
	s.roll("kit", 63, 6, SWELL, 5, 48, 15)
	# Wiederkehr
	block(64, ah, 64, 66); s.play("cl", 64, am, vel=82); s.arp("vlpz", 64, ah, [None, 2, 3, None, 3, 2], 1, 56, 57, gate=1.0, accent=0)
	block(72, bh, 68, 76); s.play("vl1f", 72, bm, vel=86); s.play("ob", 72, "B4:6 | E5:6 | B4:6 | B4:3 D5:3 | E5:6 | E5:6 | B4:3 D5:3 | C5:5 r:1", vel=70)
	s.pads(72, bh, "vc va vl2", 60)
	block(80, bh, 72, 82, 62, 70); s.play("vl1f^ fl", 80, bm, vel=92); s.play("tp", 80, "r:6 | r:6 | r:6 | B4:3 D5:3 | r:6 | r:6 | D5:3 B4:3 | C5:3 r:3", vel=74)
	s.pads(80, bh, "vc va vl2 hn", 68, near=[45, 57, 64, 60])
	block(88, ah, 74, 84, 64, 74); s.play("vl1f^ ob", 88, am, vel=94); s.play("picc^", 88, am, vel=72)
	s.pads(88, ah, "vc va vl2 hn", 70, near=[45, 57, 64, 60])
	h = "Am:6 G:6 Am:6 Am:6"
	lute(96, "Am:6 G:6 Am:6", 62); bass(96, "Am:6 G:6", 66); perc(96, 2, 46, 54)
	s.play("pan", 96, "r:3 E5:2 D5:1 | C5:2 D5:1 B4:3 | A4:6")
	s.note("cbpz", 98 * 6, 3, 45, 70); s.note("vcpz", 98 * 6, 3, 57, 62); s.note("bdrum", 98 * 6, 3, 60, 60)
	s.dyn("ob", [(8, 74), (12, 82), (16, 64), (40, 78), (72, 58), (88, 84)])
	s.dyn("fl", [(16, 70), (24, 78), (28, 86), (32, 66), (56, 62), (80, 84)])
	s.dyn("vl1f", [(32, 78), (36, 88), (40, 82), (72, 84), (80, 92), (88, 98), (96, 80)])
	s.dyn("vc va vl2 vl1", [(16, 40), (24, 46), (32, 56), (40, 54), (48, 42), (56, 52), (63, 46), (72, 54), (80, 66), (88, 72), (96, 50)])
	s.dyn("cl", [(40, 60), (56, 72), (64, 78), (72, 50)])
	s.dyn("solovc", [(48, 76), (52, 90), (56, 70)])
	s.dyn("pan", [(5, 70), (96, 74), (99, 50)])
	s.dyn("tp", [(80, 58), (88, 60)])
	s.dyn("hn", [(80, 50), (88, 58), (96, 40)])
	s.dyn("picc", [(88, 66), (96, 60)])
	s.gains.update({"kit": -6.0, "bdrum": -5.0, "taiko": -4.0, "lyra": 1.0, "pan": -1.0})
	return s, dict(lufs=-18.0, tail=2.5, rt=2.0, wet=0.8, fade_out=1.5), "ob fl vl1f cl solovc pan"

# ------------------------------------------------------------------ Die Strasse nach Rom
def day3():
	s = Song(74, 4, seed=9)
	am = "C4:1 F4:2 G4:1 | A4:3 G4:1 | F4:1 Bb4:2 A4:1 | G4:4 | C4:1 F4:2 G4:1 | A4:2 C5:2 | Bb4:1 A4:1 G4:1 E4:1 | F4:4"
	ah = "F:4 Dm:4 Bb:4 C:4 F/A:4 Dm7:4 Gm7:2 C7:2 F:4"
	bm = "A4:1 D5:2 E5:1 | F5:3 E5:1 | D5:1 C5:1 Bb4:1 A4:1 | C5:4 | Bb4:1 D5:2 C5:1 | A4:2 F4:2 | G4:1 A4:1 Bb4:1 G4:1 | A4:2 G4:2"
	bh = "Dm:4 Bb:4 Gm7:4 F/A:4 Bb:4 Dm:4 Gm7:4 F/C:2 C:2"
	h = "F:4 Bb/F:4 F:4 C:4"
	s.pads(0, h, "cb vc va vl2 vl1", 56); s.mark(0, h)
	s.arp("harp", 2, "F:4 C:4", [0, 2, 4, 5, 6, 5, 4, 2], 0.5, 52, 48)
	# A Horn
	s.play("hn", 4, am); s.pads(4, ah, "cb vc va vl2", 58); s.mark(4, ah)
	s.arp("harp", 4, ah, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, 58, 48)
	# A' Violinen, Celli singen dagegen
	s.play("vl1^ vl2", 12, am); s.pads(12, ah, "cb va hn", 60, near=[33, 57, 53]); s.mark(12, ah)
	s.play("vc", 12, "F3:3 E3:1 | D3:2 F3:2 | D3:1 F3:1 Bb3:2 | E3:2 G3:1 C4:1 | A3:3 C4:1 | D4:3 C4:1 | Bb3:2 Bb3:1 G3:1 | A3:4")
	s.arp("harp", 12, ah, [0, 2, 4, 6, 7, 6, 4, 2], 0.5, 60, 48)
	# B Oboe/Klarinette, dann Streicher
	s.play("ob", 20, bm); s.play("cl_", 24, "Bb4:1 D5:2 C5:1 | A4:2 F4:2 | G4:1 A4:1 Bb4:1 G4:1 | A4:2 G4:2")
	s.pads(20, bh, "cb vc va vl2", 56); s.mark(20, bh)
	s.arp("harp", 20, bh, [0, 2, 4, 5, 6, 5, 4, 2], 0.5, 58, 50)
	s.play("vl1 vl1^", 28, bm); s.play("fl^", 28, bm, vel=70)
	s.pads(28, bh, "cb vc va vl2 hn", 72, near=[34, 46, 57, 64, 60]); s.mark(28, bh)
	s.ostinato("vaf", 28, bh, ["0", "2", "3", "2"], 0.5, 58, 53, 0.8)
	s.arp("harp", 28, bh, [0, 2, 4, 6, 7, 6, 4, 2], 0.5, 64, 48)
	s.hits("timp", 28, "x.......", "D2", 1, 0.5, 66); s.hits("timp", 31, "x.......", "F2", 1, 0.5, 60)
	s.hits("timp", 35, "x...x.x.", "C2", 1, 0.5, 76)
	# Holzblaeser allein
	h = "F:4 Dm:4 Bb:4 C:4"
	s.pads(36, h, "bn cl_ cl", 60, near=[41, 57, 65]); s.mark(36, h)
	s.play("fl", 36, "C5:1 F5:2 E5:1 | D5:4 | r:1 D5:2 F5:1 | E5:4")
	s.roll("kit", 39, 4, SWELL, 6, 84, 16); s.roll("timp", 39, 4, "C2", 24, 90)
	# Tutti
	s.play("tp hn vl1^", 40, am, vel=96); s.play("fl^ ob", 40, am, vel=80)
	s.pads(40, ah, "tu tb tb tb", 80, near=[34, 46, 53, 58]); s.pads(40, ah, "cb vc va vl2", 90); s.mark(40, ah)
	s.pads(40, ah, "choir_ choir choir", 78, near=[53, 60, 69])
	s.ostinato("vaf", 40, ah, ["0", "1", "2", "3", "2", "1", "2", "1"], 0.25, 66, 53, 0.7)
	s.arp("harp", 40, ah, [0, 2, 4, 6, 8, 6, 4, 2], 0.5, 76, 46)
	for i, n in enumerate(["F2", "D2", "Bb2", "C2", "A2", "D2", "G2", "F2"]):
		s.hits("timp", 40 + i, "X......x" if i % 2 == 0 else "X...x...", n, 1, 0.5, 88)
	s.hits("bdrum", 40, "X.......", 48, 8, 0.5, 78)
	s.hits("kit", 40, "x..xx.x.", SNARE, 7, 0.5, 42)
	s.note("kit", 160, 4, CRASH, 86); s.note("kit", 176, 4, CRASH, 76)
	h = "Bb/F:4 F:4 Bb/F:4 F:8"
	s.pads(48, h, "cb vc va vl2 vl1", 56); s.mark(48, h)
	s.arp("harp", 48, "Bb/F:4 F:4 Bb/F:4 F:4", [0, 2, 4, 5, 6, 5, 4, 2], 0.5, 52, 48)
	s.play("hn", 48, "D4:2 F4:2 | C4:4 | D4:1 F4:1 Bb3:2 | C4:4")
	s.rit(50 * 4, 52 * 4, 58)
	s.dyn("cb vc va vl2", [(0, 24), (2, 44), (4, 42), (8, 52), (12, 60), (16, 72), (20, 44), (26, 58), (28, 78), (33, 92), (36, 40), (39, 60), (40, 102), (47, 96), (48, 50), (51, 40), (53, 12)])
	s.dyn("vl1", [(0, 24), (2, 44), (4, 40), (12, 72), (14, 84), (16, 78), (18, 90), (20, 40), (28, 84), (30, 100), (33, 92), (36, 40), (40, 106), (47, 98), (48, 46), (53, 10)])
	s.dyn("hn", [(4, 66), (6, 84), (8, 72), (10, 88), (12, 44), (28, 50), (36, 40), (40, 100), (47, 100), (48, 58), (51, 50), (52, 30)])
	s.dyn("ob", [(20, 66), (22, 84), (24, 72), (28, 60), (40, 84)])
	s.dyn("cl bn", [(20, 52), (28, 40), (36, 56), (40, 40)])
	s.dyn("fl", [(28, 66), (32, 78), (36, 72), (38, 80), (40, 84)])
	s.dyn("tp tb tu", [(40, 88), (44, 94), (47.5, 90), (48, 40)])
	s.dyn("choir", [(40, 84), (44, 92), (47.8, 80), (48, 40)])
	s.dyn("vaf", [(28, 50), (36, 50), (40, 70), (48, 60)])
	return s, dict(lufs=-17.5, tail=3.0, fade_out=2.0), "hn vl1 ob fl tp"

# ------------------------------------------------------------------ Nacht ueber dem Mare Nostrum
def night():
	s = Song(60, 4, seed=11)
	am = "B3:3 C4:.5 B3:.5 | G3:4 | A3:2 B3:1 C4:1 | B3:4 | E4:3 D4:.5 C4:.5 | B3:2 G3:2 | A3:2 F#3:2 | E3:4"
	ah = "Em:4 Cmaj7:4 Am:4 Em:4 C:4 G/B:4 B7:4 Em:4"
	bm = "E5:2 F#5:1 G5:1 | D5:4 | C5:2 E5:1 D5:1 | B4:4 | G4:2 A4:1 B4:1 | C5:3 B4:1 | A4:1.5 G4:.5 F#4:2 | E4:4"
	bh = "Em:4 G:4 Am7:4 Em:4 C:4 Am:4 Am:2 B7:2 Em:4"
	pat = [0, 2, 3, 5, 4, 5, 3, 2]
	h = "Em:4 Em:4"
	s.arp("harp", 0, "Em:8 " + ah, pat, 0.5, 50, 52); s.pads(0, "Em:8 " + ah, "cb vc_ va", 46, near=[40, 47, 59]); s.mark(2, ah)
	s.play("solovc", 2, am)
	s.arp("harp", 10, bh, pat, 0.5, 52, 52); s.pads(10, bh, "cb vc va vl2", 50); s.mark(10, bh)
	s.play("fl", 10, bm)
	h = "C:4 G/B:4 Am:4 B7:4"
	s.arp("harp", 18, h, [0, 3, 5, 7, 8, 7, 5, 3], 0.5, 52, 50); s.pads(18, h, "ooh_ ooh ooh", 56, near=[52, 60, 67]); s.pads(18, h, "cb vc", 46); s.mark(18, h)
	s.play("cel", 18, "E5:1.5 D5:.5 C5:2 | D5:1.5 C5:.5 B4:2 | C5:1.5 B4:.5 A4:2 | F#5:2 D#5:2", vel=52)
	s.arp("harp", 22, ah, pat, 0.5, 54, 52); s.pads(22, ah, "cb vc va vl2", 54); s.pads(22, ah, "ooh_ ooh ooh", 54, near=[52, 60, 67]); s.mark(22, ah)
	s.play("solovl^", 22, am, vel=82)
	s.play("fl", 26, "r:4 | r:2 D5:1 E5:1 | D#5:4 | E5:4")
	h = "Am:4 Em:4 Am:4 Em:8"
	s.arp("harp", 30, "Am:4 Em:4 Am:4 Em:4", pat, 0.5, 46, 52); s.pads(30, h, "cb vc va vl2", 46); s.mark(30, h)
	s.play("solovc", 30, "C4:3 B3:.5 A3:.5 | B3:4 | A3:2 C4:1 A3:1 | B3:4")
	s.rit(32 * 4, 34 * 4, 48)
	s.dyn("cb vc va vl2", [(0, 22), (2, 34), (8, 42), (10, 38), (14, 46), (18, 34), (22, 44), (26, 54), (30, 40), (33, 32), (35, 10)])
	s.dyn("solovc", [(2, 58), (4, 74), (6, 70), (7, 88), (10, 50), (30, 58), (32, 60), (34, 34)])
	s.dyn("fl", [(10, 58), (12, 74), (14, 62), (16, 74), (18, 48), (26, 50), (30, 40)])
	s.dyn("solovl", [(22, 60), (24, 76), (26, 74), (27.2, 92), (30, 50)])
	s.dyn("ooh", [(18, 34), (20, 48), (22, 40), (27, 54), (30, 26)])
	s.gains.update({"solovl": -2.0})
	return s, dict(lufs=-20.0, tail=4.0, rt=3.4, wet=1.2, fade_out=2.5, fade_in=0.4), "solovc fl solovl cel"

# ------------------------------------------------------------------ Legio
def war():
	s = Song(130, 4, seed=13)
	h1 = "Dm:4 Dm:4 Bb:4 C:4 Dm:4 Dm:4 Gm:4 A:4"
	m1 = "D4:1.5 D4:.5 A4:2 | A4:1 G4:1 F4:1 E4:1 | D4:1 F4:1 Bb4:2 | C5:2 G4:1 E4:1 | F4:1.5 F4:.5 D5:2 | C5:1 A4:1 F4:1 A4:1 | Bb4:1 A4:1 G4:2 | A4:3 r:1"
	h2 = "F:4 C:4 Dm:4 Am:4 Bb:4 F/A:4 Gm:4 A:4"
	m2 = "C5:1.5 C5:.5 F5:2 | E5:1 D5:1 C5:1 G4:1 | A4:1 D5:2 F5:1 | E5:2 C5:1 r:1 | D5:1.5 D5:.5 F5:2 | C5:1 A4:1 F4:1 A4:1 | Bb4:1 D5:1 G5:2 | E5:3 r:1"
	ost = ["0", "0", "1", "0", "2", "0", "1", "0"]
	def drive(at, har, v=78, hi=True):
		s.ostinato("vcf", at, har, ost, 0.5, v, 38, 0.5)
		s.ostinato("cbf", at, har, ["0", None, None, "0", None, None, "0", None], 0.5, v, 31, 0.6)
		if hi:
			s.ostinato("vaf", at, har, ["0", "2", "3", "2"], 0.25, v - 12, 50, 0.6)
		s.mark(at, har)
	def drums(at, bars, v=86, sn=60):
		s.hits("taiko", at, "X..x..X.x.X.x.xx X..x..X.x.xxX.x.", 52, bars, 0.25, v)
		s.hits("bdrum", at, "X.......x..x....", 45, bars, 0.25, v)
		if sn:
			s.hits("kit", at, "..x...x.x.x...xx ..x...x.xxx.x.xx", SNARE, bars, 0.25, sn)
	def timps(at, har, v=88):
		from orchestra import chord
		b = at * 4
		for d, n in s.prog(har):
			r, iv, bs = chord(n)
			p = 36 + bs if bs < 10 else 24 + bs
			p = p if p >= 38 else p
			s.note("timp", b, 1, p, v); s.note("timp", b + 1.5, 1, p, v - 20); s.note("timp", b + 3, .5, p, v - 26); s.note("timp", b + 3.5, .5, p, v - 14)
			b += d
	# Anmarsch
	drums(0, 8, 70, 0)
	s.ostinato("vcf", 2, "Dm:24", ost, 0.5, 66, 38, 0.5)
	s.ostinato("cbf", 4, "Dm:16", ["0", None, None, "0", None, None, "0", None], 0.5, 70, 31, 0.6)
	s.play("tb hn", 4, "D3:4 | F3:2 E3:2 | D3:4 | A2:2 C#3:2", vel=80)
	s.roll("kit", 7, 4, SWELL, 6, 96, 16); s.roll("timp", 7, 4, "A2", 30, 100)
	# Thema 1
	s.note("kit", 32, 4, CRASH, 100)
	drive(8, h1); drums(8, 8); timps(8, h1)
	s.play("hn tb_", 8, m1, vel=96); s.pads(8, h1, "va vl2 vl1", 70)
	s.note("kit", 64, 4, CRASH, 84)
	drive(16, h1, 84); drums(16, 8, 90, 66); timps(16, h1, 92)
	s.play("hn tp", 16, m1, vel=98); s.play("vl1^", 16, m1, vel=84)
	s.pads(16, h1, "tu tb tb", 80, near=[34, 46, 53]); s.pads(16, h1, "choir_ choir choir", 74, near=[50, 62, 69])
	# Thema 2
	s.note("kit", 96, 4, CRASH, 104)
	drive(24, h2, 84); drums(24, 8, 90, 66); timps(24, h2, 92)
	s.play("tp vl1", 24, m2, vel=98); s.play("hn", 24, "F4:4 | E4:2 G4:2 | F4:2 A4:2 | E4:3 r:1 | F4:4 | F4:2 C4:2 | D4:2 G4:2 | E4:3 r:1", vel=88)
	s.pads(24, h2, "tu tb tb", 80, near=[34, 46, 53]); s.pads(24, h2, "choir_ choir choir", 78, near=[53, 62, 69])
	# Atemholen: Pauken, dunkler Chor, Tremolo
	h3 = "Dm:8 Bb:8 Gm:8 A:8"
	s.hits("taiko", 32, "X.....x.X...x...", 50, 8, 0.25, 78); s.hits("bdrum", 32, "X...............", 45, 8, 0.25, 90)
	s.pads(32, h3, "vatr vltr", 70, near=[62, 69]); s.pads(32, h3, "choir_ choir_ choir", 80, near=[50, 57, 62]); s.pads(32, h3, "cb vc", 78); s.mark(32, h3)
	s.play("solovc", 32, "F3:3 E3:1 | D3:4 | D3:2 F3:1 A3:1 | Bb3:4 | Bb3:3 A3:1 | G3:4 | A3:2 C#4:2 | E4:4", vel=90)
	s.roll("timp", 38, 8, "A2", 24, 104); s.roll("kit", 38, 8, SWELL, 6, 104, 16)
	s.hits("kit", 38, "x.x.x.x.x.x.x.x.xxxxxxxxxxxxxxxx", SNARE, 2, 0.25, 72)
	# Wiederkehr
	s.note("kit", 160, 4, CRASH, 112)
	drive(40, h1, 90); drums(40, 8, 96, 72); timps(40, h1, 98)
	s.play("hn tp vl1^", 40, m1, vel=106); s.pads(40, h1, "tu tb tb", 90, near=[34, 46, 53]); s.pads(40, h1, "choir_ choir choir", 88, near=[50, 62, 69])
	s.note("kit", 192, 4, CRASH, 112)
	drive(48, h2, 90); drums(48, 8, 96, 72); timps(48, h2, 98)
	s.play("tp vl1 fl", 48, m2, vel=108); s.play("hn", 48, "F4:4 | E4:2 G4:2 | F4:2 A4:2 | E4:3 r:1 | F4:4 | F4:2 C4:2 | D4:2 G4:2 | E4:3 r:1", vel=96)
	s.pads(48, h2, "tu tb tb", 92, near=[34, 46, 53]); s.pads(48, h2, "choir_ choir choir", 92, near=[53, 62, 69])
	# Schluss, leitet in den Anfang zurueck
	h4 = "Dm:4 C:4 Bb:4 A:4 Dm:8"
	drive(56, "Dm:4 C:4 Bb:4 A:4", 86); drums(56, 4, 92, 66); timps(56, "Dm:4 C:4 Bb:4 A:4", 96)
	s.play("hn tp", 56, "D5:2 A4:2 | G4:2 E4:2 | F4:2 D4:2 | E4:3 C#4:1 | D4:4", vel=104)
	s.pads(56, h4, "tu tb tb", 90, near=[34, 46, 53]); s.pads(56, h4, "choir_ choir choir", 90, near=[50, 62, 69]); s.pads(56, h4, "cb vc va vl2 vl1", 96); s.mark(56, h4)
	s.note("kit", 240, 4, CRASH, 118); s.note("bdrum", 240, 4, 45, 118); s.note("taiko", 240, 4, 50, 112); s.roll("timp", 60, 6, "D2", 108, 24)
	s.dyn("vcf cbf vaf", [(0, 50), (8, 84), (32, 84), (40, 96), (60, 100)])
	s.dyn("hn", [(4, 60), (8, 92), (16, 94), (24, 80), (40, 104), (48, 92), (56, 106), (60, 112), (60.9, 60)])
	s.dyn("tb tu", [(4, 62), (8, 88), (16, 76), (24, 78), (40, 90), (48, 92), (56, 98), (60, 112), (60.9, 60)])
	s.dyn("tp", [(16, 84), (24, 96), (40, 100), (48, 108), (56, 108), (60, 116), (60.9, 60)])
	s.dyn("vl1", [(8, 50), (16, 86), (24, 92), (40, 104), (48, 108), (56, 106), (60, 116), (61, 50)])
	s.dyn("va vl2 vc cb", [(8, 56), (32, 60), (40, 76), (56, 104), (60, 114), (61, 50)])
	s.dyn("choir", [(16, 66), (24, 78), (32, 60), (37, 84), (39.8, 100), (40, 92), (48, 98), (56, 100), (60, 116), (61, 50)])
	s.dyn("vatr vltr", [(32, 36), (40, 100)])
	s.dyn("solovc", [(32, 80), (36, 96), (39, 110)])
	s.dyn("fl", [(48, 90)])
	s.gains.update({"taiko": -2.0, "bdrum": -3.0})
	return s, dict(lufs=-15.5, tail=3.0, rt=2.2, wet=0.85, fade_out=1.0), "hn tp vl1 solovc"

# ------------------------------------------------------------------ Kurze Zeichen
def fanfare():
	s = Song(112, 4, seed=15)
	s.play("tp", 0, "D5:.5' D5:.25' D5:.25' D5:.5 F#5:.5 A5:2 | A5:4", vel=104, check=False)
	s.play("tp", 0, "A4:.5' A4:.25' A4:.25' A4:.5 D5:.5 F#5:2 | F#5:4", vel=98, check=False)
	s.play("hn", 0, "F#4:.5' F#4:.25' F#4:.25' F#4:.5 A4:.5 D5:2 | D5:4", vel=100, check=False)
	s.play("tb", 0, "D4:.5' D4:.25' D4:.25' D4:.5 D4:.5 A3:2 | A3:4", vel=100, check=False)
	s.play("tu tb_", 0, "D3:1' D3:.5 D3:.5 D3:2 | D3:4", vel=96, check=False)
	s.note("kit", 2, 4, CRASH, 100); s.note("bdrum", 2, 4, 45, 100)
	s.roll("timp", 0, 2, "D2", 40, 96); s.roll("timp", 0.5, 4, "D2", 100, 30)
	s.pads(0.5, "D:4", "cb vc va vl2 vl1", 90)
	s.arp("harp", 0.5, "D:2", [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], 0.125, 70, 50, 98)
	s.dyn("tp hn tb tu", [(0, 100), (0.5, 110), (1.0, 90), (1.6, 10)])
	s.dyn("cb vc va vl2 vl1", [(0, 100), (0.9, 90), (1.5, 10)])
	return s, dict(lufs=-14.5, tail=0.5, length=5.2, fade_out=2.0, rt=2.2), ""

def defeat():
	s = Song(64, 4, seed=17)
	s.play("tb hn", 0, "D4:1 C4:.5 A3:.5 Bb3:1.5 A3:.5 | D3:4", vel=88, check=False)
	s.pads(0, "Dm:2 Gm:2 Dm:4", "cb vc va", 80)
	s.pads(0, "Dm:2 Gm:2 Dm:4", "choir_ choir", 70, near=[50, 57])
	s.note("timp", 0, 1, 38, 80); s.note("timp", 2, 1, 43, 74); s.note("timp", 4, 3, 38, 96); s.note("bdrum", 4, 3, 45, 90)
	s.dyn("tb hn", [(0, 70), (0.8, 84), (1.1, 76), (1.9, 20)])
	s.dyn("cb vc va choir", [(0, 60), (1, 80), (1.9, 16)])
	return s, dict(lufs=-16.0, tail=1.0, length=9.0, fade_out=2.6), ""

def unlock():
	s = Song(120, 4, seed=19)
	for i, p in enumerate([50, 54, 57, 59, 62, 66, 69, 71, 74, 78, 81, 83, 86]):
		s.note("harp", i * 0.11, 3, p, 62 + i * 3)
	s.note("cel", 1.45, 2, 90, 60); s.note("cel", 1.45, 2, 86, 56)
	s.note("kit", 1.45, 2, TRI, 40)
	return s, dict(lufs=-18.0, length=2.6, fade_out=1.2, rt=1.8), ""

def alarm():
	s = Song(100, 4, seed=21)
	s.play("hn tb", 0, "A3:.5 E4:1.9 r:1.6", vel=108, leg=1.0)
	s.play("tb_", 0, "A3:.5 A3:1.9 r:1.6", vel=100)
	s.note("bdrum", 0, 1, 45, 90); s.note("bdrum", .5, 1, 45, 104)
	s.dyn("hn tb", [(0, 104), (0.13, 112), (0.4, 96), (0.6, 30)])
	return s, dict(lufs=-16.0, length=2.9, fade_out=1.2, rt=2.0), ""

# ------------------------------------------------------------------ Trailer (25 s, ein Takt = 3 s)
def trailer():
	s = Song(80, 4, seed=23)
	har = "Dm:4 F/C:4 Bb:4 F:4 Gm7:2 A7:2 D:5"
	# Auftakt
	s.note("cb", 0, 4.2, 38, 84)
	s.note("vc", 0, 4.2, 50, 80)
	s.note("bdrum", 0, 4, 45, 96); s.note("taiko", 0, 4, 50, 84)
	s.pads(0, "Dm:4 Bb:2 A7:2", "cb vc va vl2", 66)
	s.pads(0, "Dm:4 Bb:2 A7:2", "ooh_ ooh ooh", 58, near=[50, 62, 69])
	s.arp("harp", 0, "Dm:4 Bb:2 A7:2", [0, 2, 3, 4, 5, 6, 5, 4], 0.5, 66, 50)
	s.play("hn", 0, "A3:1 D4:1.5 E4:.5 F4:1 | G4:1 F4:1 E4:1 C#4:1", vel=88)
	s.ostinato("vaf", 1, "Bb:2 A7:2", ["0", "1", "2", "1"], 0.25, 70, 50, 0.7)
	s.hits("taiko", 0, "..............x. X...x...X.x.xxxx", 55, 2, 0.25, 84)
	s.roll("timp", 1, 4, "A2", 30, 104)
	s.roll("kit", 1, 4, SWELL, 8, 100, 16)
	# Alle
	s.play("tp hn vl1^", 2, "D4:3 A4:1 | C5:2 Bb4:1 A4:1 | D5:3 E5:1 | C5:3 A4:1 | Bb4:1 D5:1 C#5:1 E5:1 | D5:5", vel=104, check=False)
	s.play("fl^ ob^", 2, "D4:3 A4:1 | C5:2 Bb4:1 A4:1 | D5:3 E5:1 | C5:3 A4:1 | Bb4:1 D5:1 C#5:1 E5:1 | D5:5", vel=88, check=False)
	s.pads(2, har, "tu tb tb tb", 92, near=[34, 46, 53, 58])
	s.pads(2, har, "cb vc va", 94)
	s.pads(2, har, "choir_ choir choir choir", 92, near=[50, 62, 67, 74])
	run = "Dm:4 F/C:4 Bb:4 F:4 Gm7:2 A7:2"
	s.ostinato("vaf", 2, run, ["0", "1", "2", "3", "2", "1", "2", "1"], 0.25, 76, 50, 0.7)
	s.ostinato("vl2f", 2, run, ["2", "3", "4", "3", "2", "3", "4", "3"], 0.25, 74, 55, 0.7)
	s.ostinato("vcf", 2, run, ["0", None, "0", None, "0", "0", "0", None], 0.5, 86, 38, 0.6)
	s.arp("harp", 2, run, [0, 2, 4, 6, 8, 6, 4, 2], 0.5, 80, 46)
	for i, n in enumerate(["D2", "C2", "Bb2", "F2"]):
		s.hits("timp", 2 + i, "X.....xx" if i % 2 == 0 else "X...x.x.", n, 1, 0.5, 98)
	s.hits("bdrum", 2, "X.......x..o....", 48, 5, 0.5, 96)
	s.hits("taiko", 2, "X...x..xx...x.x.", 55, 3, 0.5, 84)
	s.hits("kit", 2, "x..xx.x.x..xx.xx", SNARE, 3, 0.5, 58)
	# Schlacht: durchgehende Sechzehntel
	s.hits("taiko", 5, "X..x..X.x.X.x.xx X..x..X.x.xxX.x.", 52, 2, 0.25, 94)
	s.hits("kit", 5, "..x...x.x.x...xx ..x...x.xxx.x.xx", SNARE, 2, 0.25, 70)
	s.roll("timp", 6, 4, "A2", 44, 112)
	s.roll("kit", 6, 4, SWELL, 10, 108, 16)
	for b, v in ((2, 108), (4, 92), (5, 100), (7, 118)):
		s.note("kit", b * 4, 4, CRASH, v)
	# Schlussakkord zum Schriftzug
	s.note("tbell", 28, 5, 62, 92)
	s.note("bdrum", 28, 5, 45, 118); s.note("taiko", 28, 5, 50, 112)
	s.roll("timp", 7, 4.5, "D2", 112, 30)
	s.arp("harp", 7, "D:2", [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], 0.125, 72, 50, 98)
	s.mark(2, har)
	s.dyn("cb vc", [(0, 58), (1, 66), (1.95, 92), (2, 106), (6, 104), (7, 114), (7.6, 96), (8.25, 20)])
	s.dyn("va vl2 vl1", [(0, 40), (1, 60), (1.95, 96), (2, 104), (6, 108), (7, 118), (7.6, 96), (8.25, 16)])
	s.dyn("ooh", [(0, 44), (1, 60), (1.95, 84)])
	s.dyn("hn", [(0, 76), (1, 88), (1.95, 104), (2, 102), (6, 110), (7, 118), (7.6, 92), (8.25, 14)])
	s.dyn("tp", [(2, 98), (4, 104), (6, 108), (7, 116), (7.6, 90), (8.25, 12)])
	s.dyn("tb tu", [(2, 96), (6, 100), (7, 114), (7.6, 88), (8.25, 12)])
	s.dyn("choir", [(2, 98), (6, 106), (7, 118), (7.6, 100), (8.25, 14)])
	s.dyn("fl ob", [(2, 90), (7, 100), (8.25, 14)])
	s.dyn("vaf vl2f vcf", [(1, 40), (1.95, 80), (2, 86), (5, 94), (7, 96)])
	return s, dict(lufs=-14.0, length=25.0, fade_out=1.6, rt=2.4), "hn tp vl1 fl"

MUSIC = ["theme", "day1", "day2", "day3", "night", "war"]
STING = ["fanfare", "defeat", "unlock", "alarm"]

if __name__ == "__main__":
	a = [x for x in sys.argv[1:] if not x.startswith("--")] or MUSIC + STING
	prev = os.environ.get("PREVIEW", "")
	for n in a:
		s, kw, mel = globals()[n]()
		for c in s.clashes(mel):
			print(n, "Reibung:", c)
		print(n, "Dauer %.1f s, Noten %d" % (s.sec(s.end() * 0) if False else s.end(), sum(len(v) for v in s.notes.values())))
		if "--check" in sys.argv:
			continue
		x = s.render(**kw)
		out = os.path.join(ROOT, "assets/audio", "music" if n in MUSIC else "sfx", n + ".ogg")
		if n == "trailer":          # gehoert nicht ins Spiel
			out = os.path.join(ROOT, "builds", "trailer", "musik.ogg")
			os.makedirs(os.path.dirname(out), exist_ok=True)
		save_ogg(out, x, 4.0 if n in MUSIC else 4.0)
		if prev:
			spectro(os.path.join(prev, "au_%s.png" % n), x, n)
			print("   ", " ".join("%s %.0f" % (k, v) for k, v in sorted(s.levels.items(), key=lambda kv: -kv[1])))
		print("   ->", out, "%.0f kB" % (os.path.getsize(out) / 1024))

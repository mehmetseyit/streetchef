"""Plays the music for the chef's dances into assets/audio/dance_*.ogg. Our own tunes, mixed from scratch with numpy and scipy:

  python3 dance_music.py        (needs ffmpeg)

Every piece is: a groove to walk to, the dance itself at the tempo of the recording (see DANCES in motions.py), one last hit.
scripts/world/show.gd starts it so that the dance begins on the first beat after the groove; WALK below is in its DANCES as well."""
import os, subprocess, wave
import numpy as np
from scipy.signal import butter, sosfilt
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "..", "assets", "audio"); RATE = 32000; dice = np.random.default_rng(7)
def note(n): return 440.0 * 2 ** ((n - 69) / 12)
def t_(s): return np.arange(int(s * RATE)) / RATE
def cut(x, f, kind="low", order=2): return sosfilt(butter(order, np.array(f) / (RATE / 2), kind, output="sos"), x)
def env(t, attack, decay): return np.minimum(1, t / attack) * np.exp(-t / decay)
def saw(f, t, phase=0.0): return 2 * ((f * t + phase) % 1) - 1

# --- instruments ---------------------------------------------------------------------------------
def kick(): t = t_(.32); return np.sin(2 * np.pi * (46 * t + 5.2 * (1 - np.exp(-t * 32)))) * np.exp(-t * 11) + dice.normal(0, .25, len(t)) * np.exp(-t * 400)
def snare(): t = t_(.24); return cut(dice.normal(0, 1, len(t)), 1400, "high") * np.exp(-t * 20) * .55 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 28) * .6
def clap(): t = t_(.26); e = sum(np.where(t >= d, np.exp(-(t - d) * k), 0) for d, k in ((0, 160), (.011, 160), (.022, 22))); return cut(dice.normal(0, 1, len(t)), (900, 3600), "band") * e * .95
def hat(open_=False): t = t_(.28 if open_ else .06); return cut(dice.normal(0, 1, len(t)), 7500, "high") * np.exp(-t * (14 if open_ else 70)) * .5
def crash(): t = t_(1.9); return cut(dice.normal(0, 1, len(t)), 4200, "high") * np.exp(-t * 2.6) * .5
def snap(): t = t_(.12); return cut(dice.normal(0, 1, len(t)), (1700, 2600), "band") * np.exp(-t * 55) * 2.2
def riser(s): t = t_(s); return cut(dice.normal(0, 1, len(t)), (1200, 6000), "band") * (t / s) ** 2.5 * .5
def bass(n, s, bright=6.0): t = t_(s); f = note(n); return cut(saw(f, t) * .6 + np.sign(np.sin(2 * np.pi * f * t)) * .25, min(f * bright, 6000)) * env(t, .004, s * .7) * np.minimum(1, (s - t) / .012) + np.sin(2 * np.pi * f * t) * .5 * env(t, .004, s) * np.minimum(1, (s - t) / .012)
def chord(ns, s, bright=2600, decay=.5, attack=.006): t = t_(s); return cut(sum(saw(note(n) * d, t, p) for n in ns for d, p in ((.996, .1), (1, .4), (1.004, .8))), bright) * env(t, attack, decay) * np.minimum(1, (s - t) / .02) / (len(ns) * 1.6)
def brass(ns, s): t = t_(s); x = sum(saw(note(n) * (1 + .004 * np.sin(2 * np.pi * 5.5 * t) * np.minimum(1, t * 4)), t, k * .3) for k, n in enumerate(ns)); return (cut(x, 900) + (cut(x, 3800) - cut(x, 900)) * np.exp(-t * 7) * np.minimum(1, t / .025)) * np.minimum(1, t / .015) * np.minimum(1, (s - t) / .03) / (len(ns) ** .7) * .8
def pluck(n, s=.45, metal=1.5): t = t_(s); f = note(n); return np.sin(2 * np.pi * f * t + metal * np.exp(-t * 14) * np.sin(2 * np.pi * f * 2 * t)) * env(t, .002, s * .32)
def reed(n, s): t = t_(s); f = note(n) * (1 + .006 * np.sin(2 * np.pi * 5.8 * t) * np.minimum(1, t * 3)); p = 2 * np.pi * np.cumsum(f) / RATE; return (np.sin(p) + .42 * np.sin(3 * p) + .16 * np.sin(5 * p)) * np.minimum(1, t / .02) * np.minimum(1, (s - t) / .03) * .6
def string(n, s): # a plucked string that rings through a hoop
    k = int(RATE / note(n)); line = dice.uniform(-1, 1, k); out = np.empty(int(s * RATE)); last = 0.0
    for i in range(0, len(out), k): out[i:i + k] = line[:len(out[i:i + k])]; line = (line + np.r_[last, line[:-1]]) * .497; last = line[-1]
    return cut(out, 500, "high") * np.minimum(1, (s - t_(s)) / .01)
def strings(n, s): t = t_(s); return cut(sum(saw(note(n) * d * (1 + .004 * np.sin(2 * np.pi * 5.2 * t)), t, d) for d in (.995, 1, 1.006)), 3200) * np.minimum(1, t / .05) * np.minimum(1, (s - t) / .05) * .3
def dhol(low): # the barrel drum: a deep side and a crisp side
    t = t_(.34 if low else .14); return np.sin(2 * np.pi * (72 * t + 2.2 * (1 - np.exp(-t * 26)))) * np.exp(-t * 10) * 1.1 + cut(dice.normal(0, 1, len(t)), (300, 900), "band") * np.exp(-t * 60) if low else np.sin(2 * np.pi * (330 * t + .8 * (1 - np.exp(-t * 60)))) * np.exp(-t * 38) * .8 + cut(dice.normal(0, 1, len(t)), (1800, 5200), "band") * np.exp(-t * 90)

class Tape:
    def __init__(self, name, bpm, walk, beats): self.name, self.beat, self.walk, self.beats = name, 60 / bpm, walk, beats; n = int(((walk + beats) * self.beat + 2.2) * RATE); self.drums, self.music = np.zeros((n, 2)), np.zeros((n, 2)); self.duck = np.ones(n)
    def put(self, sound, beat, gain=1.0, pan=0.0, drum=False):
        i = int(round(beat * self.beat * RATE)); tape = self.drums if drum else self.music; x = sound[:max(0, len(tape) - i)] * gain; tape[i:i + len(x), 0] += x * (1 - max(0, pan)); tape[i:i + len(x), 1] += x * (1 + min(0, pan))
    def hit(self, sound, beats, gain=1.0, pan=0.0):
        for b in beats: self.put(sound, b, gain * dice.uniform(.92, 1.06), pan, True)
    def pump(self, beats, depth=.55): # the music makes room for the kick
        t = t_(.26)
        for b in beats: i = int(b * self.beat * RATE); d = 1 - depth * np.exp(-t * 16); self.duck[i:i + len(t)] = np.minimum(self.duck[i:i + len(t)], d[:len(self.duck) - i])
    def save(self, room=.16):
        music = self.music * self.duck[:, None]; echo = np.zeros_like(music)
        for d, g in ((.031, .5), (.047, .42), (.073, .34), (.113, .24), (.171, .15)): k = int(d * RATE); echo[k:] += music[:-k, ::-1] * g + self.drums[:-k, ::-1] * g * .35
        mix = np.tanh((self.drums * .8 + music * .75 + echo * room) * 1.15); mix *= .86 / np.abs(mix).max(); os.makedirs(OUT, exist_ok=True); path = os.path.join(OUT, self.name); w = wave.open(path + ".wav", "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE); w.writeframes((mix * 32000).astype("<i2").tobytes()); w.close()
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", path + ".wav", "-c:a", "libvorbis", "-q:a", "3", path + ".ogg"], check=True); os.remove(path + ".wav"); print("%-14s walk %.2fs  dance %.2fs  %d kB  loud %.3f" % (self.name, self.walk * self.beat, self.beats * self.beat, os.path.getsize(path + ".ogg") // 1024, np.sqrt((mix ** 2).mean())))
def each(start, end, step, places): return [b + p for b in np.arange(start, end, step) for p in places if b + p < end]

def street(): # broken beat, a growling bass and short stabs
    T = Tape("dance_street", 131.0, 24, 24); a, z = T.walk, T.walk + T.beats
    k = each(0, a, 4, (0, 2.5)) + each(a, z, 4, (0, .75, 2.5)); T.hit(kick(), k, 1.0); T.pump(k, .4); T.hit(snare(), each(8, z, 4, (1, 3)), .75); T.hit(snap(), each(0, 8, 2, (1,)), .5)
    T.hit(hat(), each(0, z, .5, (0,)), .32, .2); T.hit(hat(), each(a, z, 1, (.25, .75)), .2, -.3); T.hit(hat(True), each(a, z, 4, (3.5,)), .45); T.hit(snare(), each(a, z, 8, (7.25, 7.5, 7.75)), .4)
    riff = [(0, 33, .5), (.75, 33, .2), (1.5, 36, .4), (2, 38, .2), (2.5, 40, .4), (3.25, 38, .2), (3.5, 36, .4), (4, 33, .5), (4.75, 45, .2), (5.5, 43, .4), (6, 40, .2), (6.5, 38, .4), (7.25, 36, .2), (7.5, 31, .4)]
    for b in np.arange(0, z, 8):
        for at, n, l in riff: T.put(bass(n, l * T.beat * 1.5, 9 if b >= a else 5), b + at, .62 if b >= a else .45)
    for b in np.arange(a, z, 8):
        for at, ns in ((0, (57, 60, 64, 67)), (1.5, (57, 60, 64, 67)), (4, (55, 59, 62, 65)), (5.75, (52, 56, 59, 62)), (6.5, (52, 56, 59, 62))): T.put(brass([n + 12 for n in ns], .30 * T.beat * 2), b + at, .5, .15)
    for b, up in ((a + 8, 0), (a + 16, 12)):
        for at, n in ((0, 69), (.5, 72), (1, 74), (1.75, 76), (2.5, 74), (3, 72), (4, 69), (4.5, 67), (5, 69), (5.75, 72), (6.5, 64)): T.put(pluck(n + up, .5, 3.2), b + at, .34, -.25)
    T.hit(crash(), [a, z], .5); T.put(riser(4 * T.beat), a - 4, .5); T.hit(kick(), [z], 1); T.put(brass((57, 64, 69, 72, 76), .9), z, .8); T.put(bass(33, .9), z, .7); T.save()
def bolly(): # a dhol, a one-stringed tumbi and a string section
    T = Tape("dance_bolly", 85.5, 16, 20); a, z = T.walk, T.walk + T.beats; swing = .56
    lows = each(0, z, 2, (0, .5 + .5 * swing, 1.5)); T.hit(dhol(True), lows, .85); T.pump(lows, .25); T.hit(dhol(False), each(4, z, 1, (.5 * swing, .5, .5 + .5 * swing)), .42, .2); T.hit(dhol(False), each(4, z, 1, (0,)), .6, .2)
    T.hit(clap(), each(8, z, 2, (1,)), .8); T.hit(kick(), each(a, z, 1, (0,)), .75); T.hit(hat(), each(a, z, .5, (.25,)), .3, -.3); T.hit(dhol(False), each(a + 7, z, 8, (.0, .125, .25, .375, .5, .625, .75, .875)), .5, .2)
    tum = [(0, 74), (.28, 74), (.5, 75), (.78, 74), (1, 78), (1.5, 75), (1.78, 74), (2, 74), (2.28, 74), (2.5, 72), (2.78, 74), (3, 75), (3.28, 74), (3.5, 72)]
    for b in np.arange(4, z, 4):
        for at, n in tum: T.put(string(n, .5), b + at, .5, -.2)
    for b in np.arange(8, z, 2):
        for at, n in ((0, 38), (.78, 38), (1.5, 45 if (b // 2) % 2 else 36)): T.put(bass(n, .42, 4), b + at, .6)
    line = [(0, 74, 1), (1, 75, .5), (1.5, 78, .5), (2, 79, 1), (3, 78, .5), (3.5, 75, .5), (4, 74, 1.5), (5.5, 72, .5), (6, 74, 1.8)]
    for b in (a, a + 8, a + 16):
        for at, n, l in line:
            if b + at < z: T.put(strings(n, l * T.beat), b + at, .75, .2); T.put(strings(n - 12, l * T.beat), b + at, .6, -.2)
    T.hit(crash(), [a, z], .5); T.put(riser(2 * T.beat), a - 2, .45); T.hit(dhol(True), [z], 1.2); T.put(strings(74, .9), z, .8); T.put(strings(62, .9), z, .8); T.put(bass(38, .9, 4), z, .8); T.save()
def pop(): # four to the floor, pumping chords, a bright hook
    T = Tape("dance_pop", 121.0, 24, 24); a, z = T.walk, T.walk + T.beats
    k = each(8, a - 1, 1, (0,)) + each(a, z, 1, (0,)); T.hit(kick(), k, 1.0); T.pump(k, .7); T.hit(snap(), each(0, a, 2, (1,)), .55); T.hit(clap(), each(a, z, 2, (1,)), .85); T.hit(hat(True), each(a, z, 1, (.5,)), .38); T.hit(hat(), each(8, z, .5, (.25,)), .25, .3); T.hit(snare(), each(a - 4, a - 1, .5, (0,)) + each(a - 1, a, .25, (0,)), .32)
    chords = [(53, 57, 60, 64), (55, 59, 62, 67), (57, 60, 64, 67), (55, 60, 64, 67)]; roots = [41, 43, 45, 36]
    for i, b in enumerate(np.arange(0, z, 2)):
        c, r = chords[i % 4], roots[i % 4]
        if b < a: T.put(chord(c, 2 * T.beat, 700 + 60 * b, 1.2, .05), b, .6)
        else:
            for at in (0, .75, 1.5): T.put(chord([n + 12 for n in c], .42, 4200, .22), b + at, .62, .15)
            T.put(chord(c, 2 * T.beat, 1500, 1.5, .03), b, .5, -.2)
        if b >= 8:
            for at in (.5, 1.5, 1.75) if b >= a else (.5, 1.5): T.put(bass(r, .24, 7), b + at, .66)
    hook = [(0, 76), (.5, 79), (1, 81), (1.75, 79), (2.5, 76), (3, 74), (3.5, 76), (4, 72), (4.5, 74), (5, 76), (5.75, 79), (6.5, 76), (7, 74), (7.5, 72)]
    for b in np.arange(a, z, 8):
        for at, n in hook: T.put(pluck(n, .55, 2.0), b + at, .42, .2); T.put(pluck(n + 12, .4, 1.2), b + at + .03, .18, -.4)
    T.hit(crash(), [a, z], .5); T.put(riser(4 * T.beat), a - 4, .6); T.hit(kick(), [z], 1); T.put(chord((57, 64, 69, 72, 76), 1.3, 4200, .7), z, .9); T.put(bass(45, .9), z, .7); T.save()
def swing(): # a walking bass, brass answers and a clarinet over a modern beat
    T = Tape("dance_swing", 198.0, 40, 40); a, z = T.walk, T.walk + T.beats
    k = each(0, a, 4, (0,)) + each(a, z, 4, (0, 2)); T.hit(kick(), k, .95); T.pump(k, .35); T.hit(snap(), each(0, a, 4, (2,)), .6); T.hit(snare(), each(a, z, 4, (1, 3)), .42); T.hit(clap(), each(a, z, 4, (1, 3)), .45); T.hit(hat(), each(0, z, 2, (0, 1, 1.66)), .34, .25); T.hit(hat(True), each(a, z, 8, (7.66,)), .4)
    walk = [38, 41, 45, 47, 43, 47, 50, 49, 48, 52, 55, 52, 45, 49, 52, 49]; chords = [(65, 69, 72, 76), (65, 71, 74, 77), (64, 67, 71, 74), (67, 73, 76, 79)]
    for b in range(0, z): T.put(bass(walk[b % 16], T.beat * .9, 4), b, .62)
    for i, b in enumerate(np.arange(0, z, 4)):
        c = chords[i % 4]; T.put(brass(c, .20), b, .42 if b < a else .62, .2); T.put(brass(c, .34), b + 1.66, .42 if b < a else .62, .2) # the Charleston rhythm
    tune = [(0, 74, .6), (.66, 77, .3), (1, 81, 1.4), (2.66, 79, .3), (3, 77, .6), (3.66, 74, .3), (4, 79, 1), (5, 77, .6), (5.66, 74, .3), (6, 71, 1.6), (8, 76, .6), (8.66, 79, .3), (9, 83, 1.4), (10.66, 81, .3), (11, 79, .6), (11.66, 76, .3), (12, 73, .9), (13, 76, .6), (13.66, 79, .3), (14, 81, 1.7)]
    for b in range(a, z, 16):
        for at, n, l in tune:
            if b + at < z: T.put(reed(n, l * T.beat), b + at, .42, -.2)
    T.hit(crash(), [a, z], .5); T.hit(snare(), each(a - 2, a, .33, (0,)), .35); T.hit(kick(), [z], 1); T.put(brass((62, 69, 74, 77, 81), .8), z, .9); T.put(bass(38, .8, 4), z, .7); T.save()
if __name__ == "__main__":
    for play in (street, bolly, pop, swing): play()

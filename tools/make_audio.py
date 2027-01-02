"""Generates every placeholder sound in audio/. Run: python3 tools/make_audio.py"""
import wave
from pathlib import Path
import numpy as np

SR = 22050
rng = np.random.default_rng(7)
OUT = Path(__file__).resolve().parent.parent / "audio"
t = lambda s: np.arange(int(SR * s)) / SR
noise = lambda x: rng.uniform(-1, 1, len(x))
sine = lambda f, x: np.sin(2 * np.pi * f * x)
saw = lambda f, x: 2 * ((f * x) % 1) - 1
sweep = lambda f: np.sin(2 * np.pi * np.cumsum(f) / SR)


def band(x, lo, hi):
    """Circular band-pass, so looped sounds stay seamless."""
    f = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / SR)
    f[(hz < lo) | (hz > hi)] = 0
    y = np.fft.irfft(f, len(x))
    return y / (np.abs(y).max() + 1e-9)


def save(name, x, peak=0.8, loop=False):
    x = x / (np.abs(x).max() + 1e-9) * peak
    if not loop:
        n = min(200, len(x) // 4)
        x[-n:] *= np.linspace(1, 0, n)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


OUT.mkdir(exist_ok=True)
x = t(20)  # whole-number cycles, so it loops cleanly
save("ambience", 0.5 * sine(41, x) * (1 + 0.5 * sine(0.1, x)) + 0.35 * sine(43.5, x) + 0.15 * sine(61.7, x) * sine(0.05, x)
     + 0.5 * band(noise(x), 60, 300) * (0.6 + 0.4 * sine(0.15, x)) + 0.12 * band(noise(x), 900, 1400) * np.clip(sine(0.1, x), 0, 1) ** 3, 0.6, True)
x = t(2)
save("hum", sine(50, x) + 0.5 * sine(100, x) + 0.8 * band(noise(x), 40, 200) * (np.sin(np.pi * 1.0 * x) ** 8), 0.7, True)
save("siren", np.sign(sine(1, x)) * 0 + np.tanh(3 * np.where((x * 2) % 1 < 0.5, sine(620, x), sine(820, x))) + 0.2 * noise(x), 0.7, True)
x = t(4)
save("growl", np.tanh(2 * band(noise(x), 50, 160) * (1 + 0.8 * sine(23, x))) * (0.5 + 0.5 * sine(0.5, x)) + 0.3 * saw(38, x) * (0.5 + 0.5 * sine(0.25, x)), 0.7, True)
x = t(0.18); save("step", band(noise(x), 60, 700) * np.exp(-x * 30))
x = t(0.35); save("stomp", sine(48, x) * np.exp(-x * 14) + 0.6 * band(noise(x), 50, 500) * np.exp(-x * 25), 0.9)
x = t(0.5); save("bump", sine(70, x) * np.exp(-x * 14) + 0.7 * band(noise(x), 80, 1200) * np.exp(-x * 18), 0.95)
x = t(0.25); save("crank", sum(band(noise(x), 900, 4500) * np.exp(-np.abs(x - d) * 160) * (x >= d) for d in (0, .06, .12, .18)))
x = t(0.03); save("tick", sine(3200, x) * np.exp(-x * 160))
x = t(0.12); save("swap", band(noise(x), 600, 3500) * np.exp(-x * 45))
x = t(0.7); save("ping", sine(940, x) * np.exp(-x * 7))
x = t(0.25); save("sweep", sine(300, x) * np.exp(-x * 18))
x = t(0.25); save("pickup", sine(np.where(x < 0.1, 520, 780), x) * np.exp(-x * 9))
x = t(0.5); save("glitch", np.sign(sine(60 + 900 * (np.floor(x * 30) * 0.618 % 1), x)) * (noise(x) > -0.4) * np.exp(-x * 4), 0.6)
x = t(1.6); save("buzzer", np.tanh(3 * saw(140, x) + 2 * saw(147, x)) * ((x * 4) % 1 < 0.7), 0.95)
x = t(1.8); save("power_down", sweep(420 * np.exp(-x * 2.2) + 30) * np.exp(-x * 1.2) + 0.3 * band(noise(x), 1500, 6000) * np.exp(-x * 9))
x = t(0.9); save("smash", band(noise(x), 100, 5000) * np.exp(-x * 9) + sine(310, x) * np.exp(-x * 8) * 0.5 + sine(457, x) * np.exp(-x * 6) * 0.4 + sine(55, x) * np.exp(-x * 10), 0.95)
noise(t(1.6))  # its voice has moved to the end of this file; this keeps every later sound as it was
x = t(3.5); save("radio", band(noise(x), 400, 4000) * (0.5 + 0.5 * (sine(2.3, x) > -0.3)) + 0.4 * sine(1000 + 300 * sine(0.7, x), x) * (sine(1.1, x) > 0.5), 0.9)
x = t(0.4); save("heart", sine(52, x) * (np.exp(-x * 22) + 0.7 * np.exp(-np.abs(x - 0.18) * 30) * (x > 0.18)), 0.9)
x = t(2); save("spray", band(noise(x), 700, 6000), 0.5, True)
save("hiss", band(noise(x), 2500, 9000) + 0.4 * band(noise(x), 80, 300), 0.5, True)
noise(t(0.45))  # the splash moved to the end of this file; this keeps every later sound as it was
x = t(0.35); save("chirp", sine(np.where(x < 0.12, 1250, 1650), x) * np.exp(-((x % 0.12) * 12)) * (x < 0.3), 0.6)
x = t(2.2); save("caught", sine(46, x) * np.exp(-x * 1.8) + 0.35 * band(noise(x), 40, 260) * np.exp(-x * 2.5), 0.7)
x = t(0.4); save("flicker", band(noise(x), 90, 2500) * ((x * 25) % 1 < 0.4) * np.exp(-x * 5), 0.6)
x = t(1.5); save("blast_door", (0.7 * band(noise(x), 40, 400) + 0.4 * saw(33, x) + 0.25 * band(noise(x), 1200, 2600) * (0.5 + 0.5 * sine(9, x))) * (x < 0.9) + 1.6 * (x >= 0.9) * (sine(52, x) + 0.6 * band(noise(x), 80, 2500)) * np.exp(-np.maximum(0, x - 0.9) * 9), 0.9)
x = t(1.0); save("door_hit", sine(61, x) * np.exp(-x * 7) + 0.5 * sine(187, x) * np.exp(-x * 5) + 0.35 * sine(293, x) * np.exp(-x * 6) + band(noise(x), 60, 1500) * np.exp(-x * 22), 0.95)


# --- Version 5: jumpscare, dread, and the building talking to itself ---
def ring(x, seconds=1.6, dark=1800):
    """Put a sound in a big concrete space."""
    n = np.arange(int(SR * seconds)) / SR
    tail = band(rng.uniform(-1, 1, len(n)), 40, dark) * np.exp(-n * 4.5 / seconds)
    size = len(x) + len(n)
    wet = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(tail, size), size)
    dry = np.concatenate([x, np.zeros(len(n))])
    return 0.5 * dry / (np.abs(dry).max() + 1e-9) + 0.7 * wet / (np.abs(wet).max() + 1e-9)


for i in range(6): noise(t(1.5))  # the screams moved to the end of this file; this keeps every later sound as it was
for i in range(2): noise(t(1.3))
x = t(0.22); save("snap", band(noise(x), 900, 5500) * (np.exp(-x * 90) + 0.6 * np.exp(-np.abs(x - .045) * 200) * (x > .045)) + 0.5 * sine(130, x) * np.exp(-x * 40), 0.9)
x = t(1.6); save("breath", band(noise(x), 350, 2600) * (np.clip(np.sin(np.pi * x / 0.7), 0, 1) ** 2 * (x < 0.7) + 0.7 * np.clip(np.sin(np.pi * (x - 0.8) / 0.75), 0, 1) ** 2 * (x > 0.8)), 0.6, True)
for long in (.45, .6, .3): noise(t(long)); noise(t(2.2))  # the far screams moved too
for i, hits in enumerate(((0,), (0, .34, .62), (0, .22, .41, .58, 1.1)), 1):
    x = t(1.5); b = sum((sine(64, x - d) + .5 * sine(143, x - d) + .8 * band(noise(x), 50, 1100) * np.exp(-np.abs(x - d) * 30)) * np.exp(-np.abs(x - d) * 13) * (x >= d) * (1 - .1 * k) for k, d in enumerate(hits))
    save(f"wall_bang{i}", ring(np.tanh(2 * b), 1.8, 900), 0.95)
for i, (lo, hi, long) in enumerate(((90, 150, 2.6), (210, 120, 1.8)), 1):
    x = t(long); f = lo + (hi - lo) * x / long + 14 * sine(2.3, x) + 6 * noise(x)
    stick = np.clip(sine(9 + 5 * sine(.7, x), x), 0, 1) ** 2  # slips, catches, slips again
    save(f"creak{i}", ring((sweep(f) + .6 * sweep(f * 2.76) + .4 * sweep(f * 5.4)) * stick * np.sin(np.pi * x / long), 2.0, 2600), 0.7)
x = t(3); motor = np.minimum(1, x * 1.5) * np.minimum(1, (3 - x) * 1.5)
save("machinery", ring((.6 * saw(47 + 9 * motor, x) + .5 * band(noise(x), 200, 1500) * ((x * 7) % 1 < .35) + .3 * sweep(260 + 240 * motor)) * motor, 1.4, 1500), 0.7)
x = t(1.2); save("pipe_knock", ring(sum(sine(f, x) * np.exp(-x * d) for f, d in ((340, 14), (811, 18), (1290, 26))), 1.6, 2400), 0.7)
x = t(0.35); save("grate", (sine(420, x) * .5 + sine(1130, x) * .3 + band(noise(x), 700, 4500)) * np.exp(-x * 26) + .5 * sine(90, x) * np.exp(-x * 20), 0.8)
x = t(0.16); save("plate", band(noise(x), 500, 3000) * (np.exp(-x * 120) + .8 * np.exp(-np.abs(x - .06) * 150) * (x > .06)), 0.7)
x = t(3.2); save("airlock", band(noise(x), 1200, 9000) * np.exp(-np.abs(x - .35) * 1.5) + .5 * band(noise(x), 60, 300) * np.exp(-x) + .25 * sine(75, x) * np.sin(np.pi * x / 3.2), 0.75)
x = t(0.9); save("flash", sweep(300 + 2600 * np.minimum(1, x * 7)) * (x < .15) * .4 + (x >= .15) * (1.5 * band(noise(x), 80, 5000) * np.exp(-np.maximum(0, x - .15) * 26) + .5 * np.sign(sine(100, x)) * np.exp(-np.maximum(0, x - .15) * 5)), 0.85)
x = t(0.09); save("key", band(noise(x), 1500, 6000) * np.exp(-x * 110) + .3 * sine(1900, x) * np.exp(-x * 60), 0.6)

# --- Version 6: it is blind, and it crawls ---
def clack(x, at, f=1500, g=1.0):
    """One hard click of a tongue against a wet palate."""
    y = np.maximum(0, x - at)
    return g * (x >= at) * ((sine(f, y) + .7 * sine(f * 1.83, y) + .4 * sine(f * .41, y)) * np.exp(-y * 260) + 1.2 * band(noise(x), 1200, 7000) * np.exp(-y * 700))


for i in range(9): noise(t(0.75))  # its clicks have moved too
noise(t(0.9))
for i in range(3): noise(t(0.16))
noise(t(0.5))
x = t(0.3); claws = sum(clack(x, d, 2600, g) for d, g in ((0, .5), (.018, .7), (.03, .4), (.115, .5), (.13, .6)))
save("scuttle", claws + 1.1 * sine(74, x) * np.exp(-x * 30) + .7 * band(noise(x), 80, 600) * np.exp(-x * 34) + .25 * band(noise(x), 1800, 5000) * np.exp(-x * 14), 0.85)

# --- Version 7: the way in, and the way out ---
x = t(12)  # gusts made of whole cycles, so the loop has no seam
gust = 0.55 + 0.25 * sine(1 / 12, x) + 0.2 * sine(3 / 12, x + 1.1) + 0.12 * sine(7 / 12, x)
save("wind", band(noise(x), 60, 420) * gust + 0.5 * band(noise(x), 420, 900) * gust ** 3 + 0.22 * band(noise(x), 1500, 4000) * gust ** 4, 0.6, True)
x = t(2); save("fluoro", 0.5 * sine(100, x) + 0.35 * sine(200, x) + 0.2 * sine(300, x) + 0.12 * band(noise(x), 2000, 7000) * (0.5 + 0.5 * sine(100, x)) + 0.2 * band(noise(x), 80, 400), 0.4, True)
x = t(0.6); save("breaker", ring(np.tanh(3 * (sine(58, x) * np.exp(-x * 14) + 0.9 * band(noise(x), 200, 4500) * np.exp(-x * 55) + 0.4 * sine(410, x) * np.exp(-x * 22) + 0.6 * band(noise(x), 300, 3000) * np.exp(-np.abs(x - 0.07) * 90) * (x > 0.07))), 1.6, 1600), 0.9)
x = t(0.75); save("klaxon", ring(np.tanh(3 * (saw(233, x) + 0.8 * saw(311, x) + 0.4 * saw(117, x))) * np.minimum(1, x * 40) * np.minimum(1, (0.75 - x) * 12), 1.2, 2400), 0.85)
x = t(2.6); save("hatch_slam", ring(np.tanh(3 * (sine(38, x) * np.exp(-x * 4) + 0.7 * sine(83, x) * np.exp(-x * 5) + 0.35 * sine(217, x) * np.exp(-x * 3.5) + 0.2 * sine(331, x) * np.exp(-x * 4) + 1.2 * band(noise(x), 50, 1800) * np.exp(-x * 16))), 2.6, 1200), 0.98)
x = t(1.2); f = 95 + 60 * x; save("hatch_groan", (sweep(f) + .6 * sweep(f * 2.76) + .4 * sweep(f * 5.4)) * np.clip(sine(13 + 4 * x, x), 0, 1) ** 2 * np.minimum(1, x * 6) + .5 * band(noise(x), 40, 500) * (x / 1.2), 0.8)
x = t(16)  # a slow chord that never settles, in whole cycles over 16 s
pad = sum(g * sine(n / 16, x + 0.3 * k) * (0.6 + 0.4 * sine((1 + k % 3) / 16, x + k)) for k, (n, g) in enumerate(((587, 1), (591, .8), (880, .5), (698, .45), (1175, .3), (1183, .3), (1863, .16), (2217, .1))))
save("title", pad + 0.9 * band(noise(x), 30, 120) * (0.5 + 0.5 * sine(2 / 16, x)) + 0.25 * band(noise(x), 300, 700) * np.clip(sine(3 / 16, x), 0, 1) ** 2, 0.6, True)

# --- Version 8: screams, and water that sounds like water ---
older, rng = rng, np.random.default_rng(81)  # its own dice, so sounds can be added before or after


def formants(x, peaks):
    """The resonances of a mouth: (Hz, width, loudness) each."""
    hz = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) * (0.04 + sum(g / (1 + ((hz - f) / w) ** 2) for f, w, g in peaks)), len(x))


def wobble(x, rate, depth):
    """Smooth random drift, about +-depth."""
    return depth * np.interp(x, np.arange(0, x[-1] + 2 / rate, 1 / rate), rng.normal(0, 0.6, len(np.arange(0, x[-1] + 2 / rate, 1 / rate))))


rng.bit_generator.advance(252592)  # the screams have moved to the end of this file; this keeps the water as it was


def bubbles(x, density, lo, hi, long=1.0):
    """Air caught under water: each bubble rings at the pitch of its size, bending up as it rises."""
    y = np.zeros(len(x))
    for at in np.flatnonzero(rng.random(len(x)) < density / SR):
        f = lo * (hi / lo) ** (rng.random() ** 1.5)
        n = np.arange(min(len(x) - at, int(SR * .16 * long))) / SR
        ring_down = (22 + f * .045) / long
        y[at:at + len(n)] += (450 / f) ** .5 * rng.uniform(.25, 1) * np.sin(2 * np.pi * (f * n + f * rng.uniform(.5, 3) * n ** 2)) * np.exp(-n * ring_down) * np.minimum(1, n * 900)
    return y


def water(long, hit, slosh, gloop, count, top, drips):
    """A foot going in (hit), the water closing round it (slosh, gloop), bubbles, then drips."""
    x = t(long)
    wash = np.sin(np.pi * np.clip((x - .03) / (long * .72), 0, 1)) ** 1.6 * (1 + wobble(x, 16, .55))
    y = hit * band(noise(x), 250, 5200) * np.exp(-x * 30) * np.minimum(1, x * 350)
    y += slosh * (band(noise(x), 180, 900) + .4 * band(noise(x), 900, 2600) * np.clip(1 + wobble(x, 30, .9), 0, 3)) * wash
    lump = np.maximum(0, x - .05)
    y += gloop * np.sin(2 * np.pi * (150 * lump + 330 * lump ** 2)) * np.minimum(1, lump * 60) * np.exp(-lump * 15)
    y += bubbles(x, count * (np.exp(-np.abs(x - .13) * 7) + .12), 330, top)
    for d in np.sort(rng.uniform(.3, .85, drips)) * long:  # drops falling back in
        n = np.maximum(0, x - d); f = rng.uniform(1100, 2300)
        y += .32 * (x >= d) * np.sin(2 * np.pi * (f * n + 2.2 * f * n ** 2)) * np.exp(-n * 55) * np.minimum(1, n * 700)
    return y * np.minimum(1, (long - x) * 12)


for i in range(4):
    save("splash" if i == 0 else f"splash{i + 1}", water(.95, .8, .6, .7, 120, 2600, 4), 0.85)
    save(f"wade{i + 1}", water(.85, .06, .42, .5, 60, 1500, 2), 0.5)  # eased in: no slap, but still water
rng = older
# --- The tracker: its own random numbers, so it does not depend on the sounds above ---
static = np.random.default_rng(81)
fuzz = lambda x: static.uniform(-1, 1, len(x))
x = t(5.0)  # Tuning.TRACKER_TIME. Wide band and hard edges: easy to place by ear
beep = (x * 6) % 1
gate = np.minimum(1, beep * 40) * (beep < 0.62) * np.minimum(1, np.maximum(0, 0.62 - beep) * 40)
pitch = np.where((x * 3) % 1 < 0.5, 1870, 2490) + 260 * beep
save("tracker", np.tanh(2.2 * (np.sign(sweep(pitch)) * 0.7 + 0.5 * sweep(pitch * 1.51) + 0.35 * saw(311, x)) + 0.9 * band(fuzz(x), 500, 9500)) * gate + 0.05 * band(fuzz(x), 1000, 8000), 0.9)
x = t(0.2); save("tracker_button", band(fuzz(x), 900, 6000) * np.exp(-x * 140) + 0.5 * sine(np.where(x < 0.08, 1320, 1760), x) * (x > 0.02) * np.exp(-x * 14), 0.6)
x = t(0.9); save("tracker_dead", band(fuzz(x), 700, 5000) * (fuzz(x) > 0.2) * np.exp(-x * 5) + 0.7 * np.sign(sweep(520 * np.exp(-x * 1.8) + 90)) * np.minimum(1, (0.9 - x) * 5) * ((x * 14) % 1 < 0.7), 0.6)

# --- Version 8: it leaps ---
x = t(0.5); save("leap", band(noise(x), 250, 1800) * np.sin(np.pi * np.minimum(1, x / 0.45)) ** 2 * (0.4 + x) + 0.7 * band(noise(x), 900, 4000) * np.exp(-x * 45) + 0.4 * sine(70, x) * np.exp(-x * 25), 0.7)
x = t(0.6); save("land", sine(50, x) * np.exp(-x * 13) + 0.6 * band(noise(x), 60, 700) * np.exp(-x * 20) + 0.35 * sum(clack(x, d, 2300, g) for d, g in ((0.01, .6), (.035, .5), (.06, .4), (.17, .3))), 0.85)

# --- Version 10: one throat for everything it says ---
# Nothing here is a tone. Two folds of flesh slap together, never twice alike: each cycle
# has its own length, strength and shape, and every other one is weaker, which is what
# makes a growl. A second, slower pair above them flaps along and chops up the breath.
rng = np.random.default_rng(1010)


def drift(x, rate, depth):
    """Smooth random wandering around 1."""
    n = int(x[-1] * rate) + 4
    k = np.interp(np.arange(0, n - 1, .125), np.arange(n), rng.normal(0, 1, n))
    k = np.convolve(k, np.hanning(13) / np.hanning(13).sum(), "same")
    return np.exp(depth * np.interp(x * rate, np.arange(len(k)) * .125, k))


def folds(x, f, jitter=.03, shimmer=.25, double=.4, edge=.12):
    """Air through a pair of vocal folds, one cycle at a time. Returns the pulses, and how
    far open they are. double: how much weaker and later every second cycle is."""
    out, gap = np.zeros(len(x)), np.zeros(len(x))
    at, k, chaos = 0.0, 0, .37
    while at < len(x) - 2:
        chaos = 3.86 * chaos * (1 - chaos)  # neither regular nor plain random
        odd = k % 2 if chaos > .2 else 0  # now and then it loses count
        long = SR / f[int(at)] * (1 + jitter * rng.normal() + jitter * 2.2 * (chaos - .6) + .22 * double * odd)
        long = max(long, 6)
        force = max(.05, 1 + shimmer * rng.normal() + shimmer * (chaos - .5)) * (1 - double * odd)
        a, b = int(np.ceil(at)), min(len(x), int(np.ceil(at + long)))
        u = (np.arange(a, b) - at) / long
        rise, fall = rng.uniform(.34, .52), edge * rng.uniform(.6, 1.7)
        open_ = np.where(u < rise, .5 - .5 * np.cos(np.pi * u / rise), np.clip(1 - (u - rise) / fall, 0, 1) ** 1.4)
        gap[a:b] += force * open_
        at, k = at + long, k + 1
    out[1:] = np.diff(gap)  # the slap of closing is what is heard
    return out / (np.sqrt(np.mean(out ** 2)) + 1e-9), np.clip(gap, 0, 1.5)


def gullet(x, air, shape):
    """A throat that changes shape: rows of (time, then four resonances in Hz), a hundred times a second."""
    size, hop = 1024, 220
    shape = np.array(shape, float)
    win = np.hanning(size + 1)[:-1]
    pad = np.concatenate([np.zeros(size), air, np.zeros(size)])
    hz, y, sums = np.fft.rfftfreq(size * 2, 1 / SR), np.zeros(len(pad) + size), np.zeros(len(pad) + size)
    shake = [drift(x, 9, .07) for i in range(4)]
    for a in range(0, len(pad) - size, hop):
        i = min(max(a - size // 2, 0), len(x) - 1)
        peaks = [np.interp(x[i], shape[:, 0], shape[:, 1 + j]) * shake[j][i] for j in range(4)]
        gain = .03 + sum(g / (1 + ((hz - p) / (55 + .10 * p)) ** 2) for p, g in zip(peaks, (1, 1.0, .95, .75)))
        gain *= 1 / (1 + (hz / 5200) ** 4) * hz / (hz + 45)
        y[a:a + 2 * size] += np.fft.irfft(np.fft.rfft(pad[a:a + size] * win, 2 * size) * gain)
        sums[a:a + size] += win
    y = y[size:size + len(x)] / np.maximum(sums[size:size + len(x)], .1)
    return y / (np.sqrt(np.mean(y ** 2)) + 1e-9)


def voice(x, f, shape, breath=.5, flap=38, chop=.6, **how):
    """One voice: the folds, the breath torn between them, and the slower flaps above."""
    f = f * drift(x, 7, .05) * drift(x, 31, .03)
    cords, gap = folds(x, f, **how)
    _, upper = folds(x, flap * drift(x, 5, .18), .12, .4, .5, .3)
    hiss = np.convolve(rng.normal(0, 1, len(x)), (1, -.55), "same")
    air = cords * (1 - .4 * chop + .8 * chop * upper) + breath * hiss * (.25 + gap) * (1 - chop + 1.6 * chop * upper)
    return gullet(x, air, shape)


def spittle(x, density):
    """Wet pops and strings of slime parting."""
    y = np.zeros(len(x))
    for at in np.flatnonzero(rng.random(len(x)) < density / SR):
        n = np.arange(min(len(x) - at, 400)) / SR
        y[at:at + len(n)] += rng.exponential(.5) * rng.normal(0, 1, len(n)) * np.exp(-n * rng.uniform(200, 900))
    return band(y, 500, 5000)


def swell(x, up, hold, down):
    """Loudness: rises over `up`, stays until `hold`, then dies away at rate `down`."""
    return np.clip(x / up, 0, 1) ** 1.3 * np.clip((x[-1] - x) / .15, 0, 1) * np.exp(-np.maximum(0, x - hold) * down)


def wet(x, drive=1.0):
    """Flesh gives way unevenly: louder one way than the other, and never with a hard corner."""
    x = drive * x / (np.sqrt(np.mean(x ** 2)) * 2.6 + 1e-9)
    x = np.where(x > 0, x / (1 + np.abs(x) ** 1.6) ** (1 / 1.6), 1.12 * x / (1 + np.abs(1.12 * x) ** 1.2) ** (1 / 1.2))
    return band(x, 28, 8500)


def hall(x, seconds=.7, share=.22):
    """Bare concrete close by: a few hard echoes, then a short dark tail."""
    n = np.arange(int(SR * seconds)) / SR
    tail = band(rng.normal(0, 1, len(n)), 60, 2600) * np.exp(-n * 7 / seconds)
    tail[0] = 0
    for d, g in ((.007, .8), (.0113, -.6), (.0187, .55), (.0271, -.4), (.041, .3)):
        tail[int(d * SR)] += g * 3
    size = len(x) + len(n)
    echo = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(tail, size), size)
    dry = np.concatenate([x, np.zeros(len(n))])
    return dry / np.abs(dry).max() + share * echo / np.abs(echo).max() * 2


def press(x, crest):
    """Brings the quiet parts up, as a throat at full stretch does, until peaks stand only `crest` dB clear."""
    for i in range(40):
        level = np.sqrt(np.convolve(x ** 2, np.hanning(661) / np.hanning(661).sum(), "same"))
        if 20 * np.log10(np.abs(x).max() / np.sqrt(np.mean(x ** 2))) < crest:
            break
        x = x / (level + .25 * level.max()) ** .25
        x = x / np.abs(x).max()
        x = np.tanh(1.12 * x)
    return x


glide = lambda x, *points: np.interp(x, *zip(*points))
# Resonances of a neck half a metre long. SHUT: behind closed teeth. ROAR: wide open.
SHUT, ROAR, TORN = (230, 640, 1500, 2300), (520, 980, 1900, 2900), (690, 1330, 2350, 3500)

# Caught: a snarl that is on you at once, in the chest, with the teeth still shut
x = t(1.05); hold = swell(x, .012, .5, 5)
shape = ((0, *ROAR), (.12, *ROAR), (.35, *SHUT), (.6, *ROAR), (1.1, *SHUT))
save("grab", press(wet(hold * (1.0 * voice(x, glide(x, (0, 150), (.1, 118), (.5, 88), (1, 66)), shape, .9, 34, .7, jitter=.05, double=.55)
     + .8 * voice(x, glide(x, (0, 61), (1, 43)), shape, .4, 21, .5, jitter=.06, double=.5, edge=.07)
     + .5 * voice(x, glide(x, (0, 330), (.15, 260), (1, 150)), shape, 1.1, 41, .85, jitter=.07, shimmer=.4)
     + .25 * spittle(x, 60)) + 2.2 * band(rng.normal(0, 1, len(x)), 45, 260) * np.exp(-x * 16), 1.15), 8), 0.93)

# The scream, as its head comes apart: a roar with a torn scream riding on top of it
x = t(1.75); hold = swell(x, .02, .95, 4.2) * (1 - .35 * np.exp(-((x - .43) / .05) ** 2))  # a catch of breath, and again
shape = ((0, *SHUT), (.09, *ROAR), (.3, *TORN), (.8, *ROAR), (1.1, *TORN), (1.75, *SHUT))
high = glide(x, (0, 260), (.12, 470), (.34, 590), (.5, 430), (.75, 640), (1.0, 520), (1.7, 210))
low = glide(x, (0, 82), (.15, 128), (.6, 104), (.9, 122), (1.7, 56))
parts = 1.0 * voice(x, high, shape, 1.2, 43, .75, jitter=.055, shimmer=.45, double=.5, edge=.10)
parts += .7 * voice(x, high * 1.13 * drift(x, 3, .06), shape, 1.6, 57, .8, jitter=.08, shimmer=.5, double=.35)
parts += 1.05 * voice(x, low, shape, .6, 31, .6, jitter=.05, shimmer=.35, double=.55, edge=.08)
parts += .8 * voice(x, low * .52, shape, .4, 23, .5, jitter=.07, shimmer=.4, double=.4, edge=.06)
save("jumpscare", press(hall(wet(hold * (parts + .3 * spittle(x, 90)), 1.3), .6, .16)[:int(1.9 * SR)], 8), 0.95)

# From across the building: the same, but it has not got hold of anybody yet
x = t(1.9); hold = swell(x, .10, 1.0, 3.4)
shape = ((0, *SHUT), (.25, *ROAR), (.7, *TORN), (1.3, *ROAR), (1.9, *SHUT))
mid = glide(x, (0, 96), (.3, 178), (.75, 232), (1.2, 170), (1.9, 74))
save("screech", press(hall(wet(hold * (voice(x, mid, shape, .9, 33, .7, jitter=.045, shimmer=.35, double=.55)
     + .75 * voice(x, mid * 2.3 * drift(x, 4, .08), shape, 1.4, 47, .8, jitter=.07, shimmer=.45, double=.4)
     + .7 * voice(x, mid * .37, shape, .4, 24, .5, jitter=.06, double=.45, edge=.07)), 1.15), .9, .25), 10), 0.95)

# Teeth and gristle, with the growl still going behind them
x = t(1.3); y = np.zeros(len(x))
for d, g in ((0, 1), (.016, .6), (.07, .7), (.083, .5), (.12, .9), (.31, .5), (.36, .7), (.375, .4), (.62, .4)):
    n = np.maximum(0, x - d); crack = rng.normal(0, 1, len(x)) * drift(x, 300, .9)
    y += g * (x >= d) * (band(crack, 250, 3800) * np.exp(-n * rng.uniform(45, 120)) * 3 + band(crack, 60, 420) * np.exp(-n * 30) * 2)
y += 1.1 * swell(x, .02, .1, 3) * voice(x, glide(x, (0, 74), (1.3, 45)), ((0, *ROAR), (.06, *SHUT), (1.3, *SHUT)), .8, 22, .7, jitter=.07, double=.5)
save("bite", wet(y + .8 * spittle(x, 120) * np.exp(-x * 2) + 4 * band(rng.normal(0, 1, len(x)), 38, 130) * np.exp(-x * 13), 1.1), 0.95)

# Finding its way: single slaps of the folds, slowing down, on hardly any breath
def croak(long, first, last, breath):
    x = t(long)
    y = voice(x, glide(x, (0, first), (long, last)), ((0, 380, 1250, 2300, 3400), (long, 300, 1000, 1900, 3000)), breath, 14, .3, jitter=.10, shimmer=.45, double=.3, edge=.025)
    return x, swell(x, .02, long * .6, 5 / long) * (y + 1.4 * band(y, 900, 6000) * np.abs(y).max())


x, y = croak(.8, 34, 11, .16); save("clicks", hall(wet(y + .15 * spittle(x, 14), .8), .5, .2), 0.85)
x, y = croak(.24, 62, 34, .35); save("click", hall(wet(y, 1.0), .35, .16), 0.9)

# The same animal, a long way off: the walls keep the edge of its voice and give back the boom
for i, (long, first, top, last, flap) in enumerate(((1.5, 88, 196, 82, 31), (1.9, 70, 150, 58, 26), (1.1, 120, 238, 104, 37)), 1):
    x = t(long); f = glide(x, (0, first), (long * .35, top), (long * .6, top * .82), (long, last))
    shape = ((0, *SHUT), (long * .3, *ROAR), (long * .55, *TORN), (long, *SHUT))
    y = swell(x, .12, long * .5, 4 / long) * (voice(x, f, shape, .8, flap, .65, jitter=.045, shimmer=.35, double=.55)
        + .55 * voice(x, f * 2.2 * drift(x, 4, .07), shape, 1.1, flap * 1.4, .75, jitter=.06, shimmer=.4, double=.4)
        + .6 * voice(x, f * .42, shape, .4, flap * .7, .5, jitter=.06, double=.45, edge=.07))
    far = np.fft.rfft(wet(y)); hz = np.fft.rfftfreq(len(x), 1 / SR)
    muffled = np.fft.irfft(far / (1 + (hz / 900) ** 2), len(x))
    save(f"far_screech{i}", press(hall(hall(muffled, 1.1, .5), 1.6, .8), 11), (.37, .45, .28)[i - 1])

# --- What the building does instead of telling you ---------------------------
own = np.random.default_rng(1911)
rough = lambda x: own.uniform(-1, 1, len(x))

# A relay that cannot pull in: chatter, and the buzz of its coil
x = t(.75); y = np.zeros(len(x))
for d in np.cumsum(own.uniform(.028, .062, 13)):
    n = np.maximum(0, x - d); y += (x >= d) * band(rough(x), 700, 5200) * np.exp(-n * 260)
buzz = band(np.tanh(4 * saw(100, x)) + .5 * rough(x) * (sine(50, x) > .2), 90, 2600)
save("relay", y + .45 * buzz * (x < .62) * np.minimum(1, x * 30), .8)

# Air in the pipes: heavy knocks that hurry, and then the water
x = t(3.4); y = np.zeros(len(x)); d = .05; i = 0
while d < 2.0:
    n = np.maximum(0, x - d); f = own.uniform(.95, 1.06)
    ring = sum(g * sine(f * h, n) * np.exp(-n * k) for h, g, k in ((83, 1, 9), (211, .6, 13), (367, .4, 17), (598, .25, 24)))
    y += (x >= d) * (.55 + .45 * min(1, d)) * (ring + .7 * band(rough(x), 120, 2400) * np.exp(-n * 60))
    d += max(.085, .30 - i * .022) * own.uniform(.85, 1.2); i += 1
save("pipe_hammer", y + .55 * band(rough(x), 500, 5200) * np.clip((x - 1.5) / .5, 0, 1) * np.exp(-np.maximum(0, x - 2.1) * 1.6), .92)

# A big fan losing a bearing: it scrapes round, slower and slower, and stops
x = t(3.6); f = 11 * np.exp(-x * .75) + .4; turn = np.cumsum(f) / SR
blade = (.5 + .5 * np.cos(2 * np.pi * turn)) ** 6
save("vent_fail", blade * (band(rough(x), 280, 2100) + .6 * np.sin(2 * np.pi * np.cumsum(170 + 90 * blade + 20 * f) / SR)) * np.exp(-x * .5)
     + .5 * band(rough(x), 60, 420) * np.exp(-x * .9), .85)

# Sheet steel torn across, and the carrier gone
x = t(2.3); rip = np.repeat(own.uniform(0, 1, len(x) // 90 + 1), 90)[:len(x)] ** 3
tear = band(rough(x) * rip, 500, 6500) + .5 * np.sin(2 * np.pi * np.cumsum(700 + 900 * rip + 500 * x) / SR) * rip
hush = band(rough(x), 900, 7000) * (.55 + .45 * np.repeat(own.uniform(0, 1, len(x) // 700 + 1), 700)[:len(x)])
save("collar_lost", tear * np.minimum(1, x * 40) * np.clip((.8 - x) / .12, 0, 1) + .4 * hush * np.clip((x - .7) / .05, 0, 1) * np.exp(-np.maximum(0, x - 1.0) * 1.8), .85)

# Your own ears, when there is nothing else to hear
x = t(5); env = np.minimum(1, x / .5) * np.exp(-np.maximum(0, x - .8) * .75)
save("ringing", env * (sine(5230, x) + .7 * sine(5236.5, x) + .3 * sine(7870, x) + .12 * band(rough(x), 3500, 8000)), .3)

# A breaker lets go, and every motor in the building sags and picks up again
x = t(2.2); dip = 1 - .55 * np.exp(-((x - .5) / .32) ** 2)
mains = np.cumsum(50 * dip) / SR * 2 * np.pi
save("power_dip", (np.sin(mains) + .6 * np.sin(2 * mains) + .35 * np.tanh(3 * np.sin(4 * mains))) * dip * np.minimum(1, x * 20) * np.exp(-x * 1.1)
     + 1.1 * band(rough(x), 40, 900) * np.exp(-x * 22), .85)

# --- Version 11: the coolant bay bursts ---
rng = np.random.default_rng(1111)


def ice(x, density, lo, hi, fall):
    """Ice giving way: sharp ticks, each ringing for a moment at its own pitch."""
    y = np.zeros(len(x)); rate = density if np.ndim(density) else np.full(len(x), density)
    for at in np.flatnonzero(rng.random(len(x)) < rate / SR):
        n = np.arange(min(len(x) - at, int(SR * .09))) / SR; f = lo * (hi / lo) ** rng.random()
        y[at:at + len(n)] += rng.exponential(.5) * (np.sin(2 * np.pi * f * n * (1 - n)) + .8 * rng.normal(0, 1, len(n)) * np.exp(-n * 700)) * np.exp(-n * fall * rng.uniform(.6, 1.6))
    return y


rush = lambda x, lo, hi: band(rng.normal(0, 1, len(x)), lo, hi)
x = t(5.0)  # the vessel lets go, its plates fly, and everything in it comes out as gas
y = 5 * rush(x, 24, 95) * np.exp(-x * 2.6) + 3.2 * rush(x, 70, 900) * np.exp(-x * 7) + 2.4 * rush(x, 700, 8000) * np.exp(-x * 26)
y += 1.1 * rush(x, 900, 7500) * np.minimum(1, x * 5) * np.exp(-x * .95) * drift(x, 14, .22) + .8 * rush(x, 200, 1400) * np.minimum(1, x * 3) * np.exp(-x * 1.2)
for d in (.32, .47, .81, .93, 1.36, 1.9):  # pieces coming down
    n = np.maximum(0, x - d); f = rng.uniform(180, 420)
    y += (x >= d) * rng.uniform(.3, .8) * sum(g * np.sin(2 * np.pi * f * r * n) * np.exp(-n * (9 + 4 * r)) for r, g in ((1, 1), (2.32, .8), (4.17, .6), (6.4, .4))) * (1 - np.exp(-n * 900))
y += .5 * ice(x, 90 * np.minimum(1, x * 2) * np.exp(-x * .5), 1800, 6500, 60)
save("coolant_blast", press(hall(wet(y, 1.25), 1.3, .3), 11), 0.96)
x = t(8)  # cold air pouring along the floor: whole cycles, no seam
gust = .6 + .25 * sine(1 / 8, x) + .2 * sine(3 / 8, x + .7)
save("cold_wind", rush(x, 90, 420) * gust + .45 * rush(x, 500, 1100) * gust ** 3 + .10 * rush(x, 3000, 7500) * gust, 0.5, True)
for i in range(1, 4):  # metal shrinking under it
    x = t(1.5); f = rng.uniform(70, 120) * (1 + .5 * x) * drift(x, 9, .10); pulls, _ = folds(x, f * .35, .25, .5, .3, .03)
    body = sum(np.convolve(pulls, np.sin(2 * np.pi * rng.uniform(.95, 1.05) * h * np.arange(900) / SR) * np.exp(-np.arange(900) / SR * 45), "full")[:len(x)] * g for h, g in ((310, 1), (690, .7), (1240, .5), (2100, .3)))
    save(f"frost_creak{i}", hall(wet((body / np.abs(body).max() + .5 * ice(x, 16, 1500, 5000, 80)) * np.sin(np.pi * np.minimum(1, x / 1.4)) ** .7), .9, .3), 0.55)
x = t(.9); save("ice_crackle", ice(x, 190 * np.exp(-x * 3.5) + 12, 1700, 7000, 90) + .12 * rush(x, 3000, 8000) * np.exp(-x * 6), 0.6)
for i in range(1, 5):  # an open hand on a steel case, and ice jumping off it
    x = t(.42); f = rng.uniform(210, 290)
    y = 1.6 * rush(x, 120, 1500) * np.exp(-x * 75) + .8 * rush(x, 1500, 6000) * np.exp(-x * 160) + .9 * np.sin(2 * np.pi * 95 * x) * np.exp(-x * 32)
    y += sum(g * np.sin(2 * np.pi * f * r * x + r) * np.exp(-x * (14 + 6 * r)) for r, g in ((1, .7), (2.41, .5), (3.9, .4), (5.3, .25))) * np.minimum(1, x * 900)
    save(f"smack{i}", hall(wet(y + .45 * ice(x, 70 * np.exp(-x * 9), 2500, 7500, 110)), .3, .12), 0.88)

# A steel bolt shot home by a solenoid, for the panel in the opening scene.
# A generator of its own, so that nothing above changes when this does.
steel = np.random.default_rng(1111)
x = t(.5); y = np.zeros(len(x))
for d, g in ((0, .35), (.028, 1), (.047, .3)):  # drawn, home, and a bounce
    n = np.maximum(0, x - d)
    y += g * (x >= d) * (band(steel.normal(0, 1, len(x)), 900, 7000) * np.exp(-n * 210) * 1.6 + .9 * np.sin(2 * np.pi * 92 * n) * np.exp(-n * 34)
        + sum(a * np.sin(2 * np.pi * f * n + f) * np.exp(-n * k) for f, a, k in ((412, .35, 30), (1130, .28, 42), (2270, .2, 60), (3890, .12, 85))))
save("bolt", np.tanh(1.6 * y), 0.9)

# --- Version 11: its habits ---
rng = np.random.default_rng(1111)  # its own dice again


def metal(x, at, base, decay, g=1.0, partials=9):
    """A struck plate: partials that fit no scale, the high ones gone first."""
    n = np.maximum(0, x - at); y = np.zeros(len(x))
    for k in range(partials):
        f = base * (1 + k * rng.uniform(.55, .95) + .07 * k * k)
        y += rng.uniform(.4, 1) / (1 + .35 * k) * np.sin(2 * np.pi * f * n + rng.uniform(0, 6)) * np.exp(-n * decay * (1 + .45 * k))
    return g * (x >= at) * y


def grate(x, f, rough=26):
    """Something hard dragged over steel: it sticks and slips, and the plate sings along."""
    slip = np.clip(np.sin(2 * np.pi * np.cumsum(rough * drift(x, 9, .35)) / SR), 0, 1) ** 1.5
    tone = np.tanh(2.2 * sum(g * np.sin(2 * np.pi * np.cumsum(f * r * drift(x, 14, .03)) / SR) for r, g in ((1, 1), (1.41, .7), (2.27, .55), (3.19, .4), (4.6, .25))))
    return (.25 + .75 * slip) * (tone + .9 * band(rng.normal(0, 1, len(x)), 900, 6500) * 2.5)


# Teeth on a steel vat: crunches as they go through, a long wrenching grind, the vat booming behind
for i, (bites, f, base) in enumerate((((.04, .27, .46, .95), 410, 96), ((.03, .19, .62, .78, 1.05), 520, 118), ((.05, .5, .66, 1.2), 340, 84)), 1):
    x = t(1.7); y = np.zeros(len(x))
    for d in bites:
        n = np.maximum(0, x - d); g = rng.uniform(.6, 1)
        crunch = rng.normal(0, 1, len(x)) * drift(x, 260, 1.0)
        y += g * (x >= d) * (3.4 * band(crunch, 300, 5200) * np.exp(-n * rng.uniform(26, 48)) + 1.8 * band(crunch, 60, 300) * np.exp(-n * 24))
        y += metal(x, d, base * rng.uniform(.95, 1.05), 4.5, .55 * g) + metal(x, d, base * 5.3, 16, .3 * g, 6)
    pull = np.clip((x - bites[-2]) / .12, 0, 1) * np.exp(-np.maximum(0, x - bites[-1] - .15) * 7)
    y += 1.0 * pull * grate(x, f * glide(x, (0, .8), (bites[-1], 1.25), (1.7, .7)))
    y += .5 * swell(x, .1, .8, 4) * voice(x, glide(x, (0, 62), (.8, 80), (1.7, 48)), ((0, *SHUT), (1.7, *SHUT)), .6, 24, .6, jitter=.06, double=.5)
    save(f"chew{i}", press(hall(wet(y, 1.2), .9, .28), 11), .95)

# The whole weight of it against a wall, a ceiling, a rack of something
for i, (base, loose) in enumerate(((58, 0), (74, 5), (49, 9)), 1):
    x = t(1.3)
    y = 1.6 * np.sin(2 * np.pi * np.cumsum(glide(x, (0, 92), (.12, 44), (1.3, 38))) / SR) * np.exp(-x * 9) + 2.2 * band(rng.normal(0, 1, len(x)), 50, 1500) * np.exp(-x * 30)
    y += metal(x, 0, base * 2.6, 6, .5) + metal(x, .012, base * 7.1, 11, .3, 7)
    for k in range(loose): # what was standing there
        y += metal(x, .08 + rng.exponential(.18), rng.uniform(700, 2100), 22, rng.uniform(.08, .28), 5)
    press(hall(wet(y, 1.3), 1.0, .3), 10)  # it rang like a bell, and has given way to the wreckage at the end; this keeps every later sound as it was

# Four claws down a wall
x = t(1.9); y = np.zeros(len(x))
for k in range(4):
    y += grate(x, (930, 1130, 1480, 1710)[k] * glide(x, (0, 1.05), (.9, .93), (1.9, 1.0)), 34 + 7 * k) * np.roll(np.clip(x / .25, 0, 1) * np.clip((1.9 - x) / .5, 0, 1), k * 500)
save("scrape", hall(band(y, 350, 7000) * (.6 + .4 * drift(x, 3, .5)), .8, .25), .7)

# Snuffling: short wet draughts through a ruined nose
x = t(1.25); y = np.zeros(len(x))
for d, long, g in ((.02, .13, .7), (.2, .11, .6), (.36, .15, .9), (.62, .42, 1.0)):
    u = np.clip((x - d) / long, 0, 1); puff = np.sin(np.pi * u) ** .8 * (u > 0) * (u < 1)
    y += g * puff * (band(rng.normal(0, 1, len(x)), 350, 3600) * (1 + .7 * np.sin(2 * np.pi * 41 * x)) + .35 * band(rng.normal(0, 1, len(x)), 120, 420))
save("sniff", hall(y + .12 * spittle(x, 40), .4, .14), .8)

# Hanging there, breathing: a slow rattle deep in the neck
x = t(2.6); env = np.sin(np.pi * np.clip(x / 2.5, 0, 1)) ** 1.4
save("rattle", hall(env * (voice(x, glide(x, (0, 26), (1.2, 33), (2.6, 21)), ((0, *SHUT), (1.3, 380, 900, 1700, 2600), (2.6, *SHUT)), .5, 13, .5, jitter=.09, shimmer=.45, double=.35, edge=.04) + .1 * spittle(x, 18)), .6, .18), .75)

# Too cold: the breath shakes, and the teeth knock together
x = t(2.4); shake = .55 + .45 * np.sin(2 * np.pi * np.cumsum(9.5 * drift(x, 4, .12)) / SR); env = np.sin(np.pi * np.clip(x / 2.35, 0, 1)) ** .8
y = env * shake * voice(x, glide(x, (0, 118), (.7, 150), (2.4, 92)), ((0, *SHUT), (1.0, 330, 900, 1700, 2500), (2.4, *SHUT)), 1.5, 19, .5, jitter=.05, double=.3)
for d in np.arange(.5, 1.9, .083):
    y += clack(x, d + rng.normal(0, .008), rng.uniform(1900, 2500), .5 * rng.uniform(.3, 1))
save("shiver", hall(y, .5, .15), .7)

# Coming back to itself: ice cracking off it, slowly and then all at once, over a rising growl
x = t(6.5); y = np.zeros(len(x))
for d in np.concatenate([6.0 * rng.random(26) ** .55, [5.5, 5.56, 5.64, 5.7]]):
    n = np.maximum(0, x - d); g = rng.uniform(.25, 1)
    y += g * (x >= d) * (1.6 * band(rng.normal(0, 1, len(x)), 900, 7500) * np.exp(-n * 90) + .5 * np.sin(2 * np.pi * rng.uniform(1300, 3200) * n) * np.exp(-n * 45))
y += np.clip(x / 5.5, 0, 1) ** 2 * np.clip((6.5 - x) / .5, 0, 1) * voice(x, glide(x, (0, 38), (4, 60), (5.8, 104), (6.5, 80)), ((0, *SHUT), (4.5, *SHUT), (5.7, *ROAR), (6.5, *SHUT)), .7, 24, .65, jitter=.06, double=.5)
save("thaw", press(hall(wet(y, 1.1), .8, .22), 11), .9)

# --- Version 12: the lidar test room ---
beam = np.random.default_rng(1212)  # a generator of its own, so that nothing above changes


def motor(x, f, whine=.5):
    """An old electric motor: its hum, the brushes, and the whine of the gears."""
    turn = 2 * np.pi * np.cumsum(f * np.ones(len(x))) / SR
    return (sum(g * np.sin(turn * n + n) for n, g in ((1, .8), (2, .5), (3, .3), (5, .16)))
        + whine * (.5 * np.sin(turn * 11.3) + .3 * np.sin(turn * 17.1)) + .5 * band(beam.normal(0, 1, len(x)), 500, 5200) * (.6 + .4 * np.sin(turn)))


def knock(x, at, f, decay, g=1.0):
    """A relay or a latch: a click with some steel behind it."""
    n = np.maximum(0, x - at)
    return g * (x >= at) * (1.5 * band(beam.normal(0, 1, len(x)), 1200, 8000) * np.exp(-n * 230) + .9 * np.sin(2 * np.pi * f * n) * np.exp(-n * decay)
        + .35 * np.sin(2 * np.pi * f * 6.7 * n) * np.exp(-n * decay * 2.2) + .2 * np.sin(2 * np.pi * f * 15.3 * n) * np.exp(-n * decay * 3))


# The lidar settles into its forks and the clamps close on it
x = t(.75); save("dock", np.tanh(1.5 * (knock(x, 0, 150, 40, .6) + knock(x, .16, 95, 26, 1.0) + knock(x, .185, 210, 45, .5) + knock(x, .34, 310, 60, .35))), .85)
# A contactor, then the motor that lets the screen down, until it hits the stop
x = t(2.5); run = np.clip((x - .3) / .25, 0, 1) * np.clip((2.02 - x) / .06, 0, 1)
y = knock(x, 0, 62, 15, 1.2) + knock(x, .07, 140, 30, .6) + .30 * run * motor(x, 47 + 9 * np.clip((x - .3) / .5, 0, 1), .8)
save("projector_start", np.tanh(1.3 * (y + knock(x, 2.02, 74, 17, 1.0) + knock(x, 2.09, 180, 30, .3))), .85)
# The fan: whole-number cycles, so it loops cleanly
x = t(4); air = band(beam.normal(0, 1, len(x)), 140, 3800)
y = air * (.75 + .12 * sine(29, x)) + .5 * band(beam.normal(0, 1, len(x)), 60, 420) + .20 * sine(100, x) + .10 * sine(200, x) + .13 * sine(348, x) + .06 * sine(1044, x)
y += .16 * band(beam.normal(0, 1, len(x)), 2000, 7000) * np.clip(sine(14.5, x), 0, 1) ** 12  # a blade that just touches
save("projector_fan", y, .6, True)
# An arc lamp: three sparks that do not take, one that does, and a ballast humming up
x = t(1.6); y = np.zeros(len(x))
for d, g in ((0, .5), (.13, .6), (.24, .45), (.41, 1.2)):
    n = np.maximum(0, x - d); y += g * (x >= d) * (band(beam.normal(0, 1, len(x)), 2400, 9000) * np.exp(-n * 150) + .5 * band(beam.normal(0, 1, len(x)), 200, 1500) * np.exp(-n * 60))
n = np.maximum(0, x - .41); y += (x >= .41) * (.9 * np.sin(2 * np.pi * 70 * n) * np.exp(-n * 20) + .3 * np.tanh(2 * np.sin(2 * np.pi * 100 * n)) * np.clip(n * 6, 0, 1) * np.exp(-n * 3.2))
save("lamp_strike", y, .75)
# The picture goes down to a dot: a falling whistle and a thump, then the motor winding back
x = t(3.0); f = 160 + 5200 * np.exp(-x * 7)
y = .35 * sweep(f) * np.exp(-x * 6) + knock(x, .40, 58, 14, 1.1) + knock(x, .46, 170, 34, .4)
y += .24 * np.clip((x - .55) / .2, 0, 1) * np.clip((2.8 - x) / .05, 0, 1) * motor(x, 54 - 4 * x, .7) + knock(x, 2.8, 105, 28, .7)
save("projector_stop", np.tanh(1.2 * y), .8)

# --- Version 15: the cloning chamber ---
vat = np.random.default_rng(1515)  # a generator of its own, so that nothing above changes
grit = lambda x: vat.normal(0, 1, len(x))


def clang(x, at, f, decay, g=1.0, dull=1.0):
    """Heavy steel struck: a thud, and partials that fit no scale."""
    n = np.maximum(0, x - at)
    y = 1.6 * band(grit(x), 60, 1800) * np.exp(-n * 55) + 1.3 * np.sin(2 * np.pi * 47 * n) * np.exp(-n * 13)
    for r, a in ((1, .6), (1.57, .5), (2.41, .42), (3.83, .3), (5.29, .2), (7.6, .12)):
        y += a * np.sin(2 * np.pi * f * r * n + r) * np.exp(-n * decay * (1 + .5 * r * dull))
    return g * (x >= at) * y


def gargle(x, rate, lo, hi):
    """Thick fluid with air in it: every bubble is a short rising note."""
    y = np.zeros(len(x))
    for at in np.flatnonzero(vat.random(len(x)) < rate / SR):
        n = np.arange(min(len(x) - at, int(SR * .09))) / SR; f = lo * (hi / lo) ** vat.random()
        y[at:at + len(n)] += vat.uniform(.3, 1) * np.sin(2 * np.pi * f * n * (1 + 3.5 * n)) * np.exp(-n * 42) * np.minimum(1, n * 400)
    return y


# It runs: ten strokes of the pump in eight seconds, every one a labour. Whole cycles,
# and each blow rings on past the end into the beginning, so there is no seam.
x = t(8); long = t(10); y = np.zeros(len(long))
for i in range(20):  # a ram comes down on each half stroke, the second a little late
    d = i * .4 + (.018 if i % 2 else 0) + vat.uniform(-.006, .006)
    y += clang(long, d, (128, 151)[i % 2] * vat.uniform(.985, 1.015), 9, vat.uniform(.85, 1.1))
    y += .30 * clang(long, d + .075, 415 + 30 * (i % 3), 20, vat.uniform(.5, 1))  # the slack in the links
y[:len(long) - len(x)] += y[len(x):]; y = y[:len(x)]
load = .5 + .5 * sine(2.5, x)  # the motor bogs down under each of them
turn = 2 * np.pi * 49 * x - 1.1 * np.sin(2 * np.pi * 2.5 * x)
engine = np.tanh(2.6 * (np.sin(turn) + .7 * np.sin(2 * turn + .5) + .45 * np.sin(3 * turn))) + .35 * np.sin(6 * turn) + .22 * np.sin(14 * turn) * (.4 + .6 * load)
squeal = np.sin(2 * np.pi * 1290 * x + 26 * np.sin(2 * np.pi * 1.25 * x)) + .6 * np.sin(2 * np.pi * 1935 * x + 39 * np.sin(2 * np.pi * 1.25 * x))
y += 1.0 * engine * (.75 + .25 * load) + .30 * squeal * np.clip(sine(1.25, x + .13), 0, 1) ** 5
y += .9 * band(grit(x), 180, 1500) * np.clip(sine(1.25, x), 0, 1) ** 2 + .55 * band(grit(x), 1500, 6500) * np.clip(-sine(1.25, x), 0, 1) ** 3  # it sucks, and it spits
wet_part = gargle(x, 26, 90, 420)
save("clone_run", np.tanh(1.15 * (y + 1.0 * wet_part * np.minimum(1, np.minimum(x, 8 - x) * 12))), .95, True)

# It starts: a contactor, a motor that will not at first, and the fluid coming in
x = t(4.2); push = np.clip((x - .18) / 1.9, 0, 1) ** 1.6
spin = 2 * np.pi * np.cumsum(9 + 40 * push + 2.5 * np.sin(2 * np.pi * np.cumsum(.8 + 1.7 * push) / SR)) / SR
y = clang(x, 0, 92, 8, 1.5) + clang(x, .09, 240, 16, .6)
y += (x > .18) * np.minimum(1, (x - .18) * 6) * np.clip((4.2 - x) / .9, 0, 1) * (np.tanh(3 * (np.sin(spin) + .7 * np.sin(2 * spin) + .5 * np.sin(3 * spin))) + .3 * np.sin(14 * spin))
for d in (1.05, 1.72, 2.26, 2.72, 3.12):
    y += clang(x, d, 136, 9, .8)
flood = np.clip((x - 1.3) / .8, 0, 1) * np.clip((4.2 - x) / .8, 0, 1)
y += flood * (1.1 * band(grit(x), 120, 1900) * (.7 + .3 * drift(x, 9, .5)) + .9 * gargle(x, 60, 110, 700))
save("clone_start", np.tanh(1.1 * y), .95)

# It empties: a valve, a long pull down the pipe, and the last of it sucked away
x = t(4.6); pull = np.clip(x / .3, 0, 1) * np.clip((4.4 - x) / .5, 0, 1)
y = clang(x, 0, 205, 14, .8) + pull * (1.1 * band(grit(x), 90, 1300) * (1 - .45 * x / 4.6) + 1.3 * gargle(x, 30 + 45 * x / 4.6, 80, 460))
slurp = np.clip((x - 2.7) / .4, 0, 1) * np.clip((4.3 - x) / .2, 0, 1) * (np.clip(np.sin(2 * np.pi * np.cumsum(7 + 5 * (x - 2.7)) / SR), 0, 1) ** 1.5)
save("clone_drain", hall(np.tanh(1.1 * (y + 2.0 * slurp * band(grit(x), 260, 2400))), .7, .2), .9)

# It opens: bolts drawn, the pressure let go, and the glass grinding round to its stop
x = t(4.0); y = clang(x, 0, 176, 11, 1.1) + clang(x, .13, 224, 13, .9) + clang(x, .24, 198, 12, 1.0)
y += 1.7 * (x > .26) * band(grit(x), 900, 9000) * np.exp(-np.maximum(0, x - .26) * 2.1) + .9 * (x > .26) * band(grit(x), 70, 420) * np.exp(-np.maximum(0, x - .26) * 3)
roll = np.clip((x - .55) / .15, 0, 1) * np.clip((2.08 - x) / .05, 0, 1); grind = 2 * np.pi * np.cumsum(118 * drift(x, 8, .10)) / SR
stick = .35 + .65 * np.clip(np.sin(2 * np.pi * np.cumsum(17 * drift(x, 6, .3)) / SR), 0, 1)
y += .8 * roll * stick * (np.tanh(2 * (np.sin(grind) + .7 * np.sin(1.93 * grind) + .5 * np.sin(4.7 * grind) + .35 * np.sin(9.1 * grind))) + 1.2 * band(grit(x), 300, 3600))
y += clang(x, 2.08, 104, 6, 1.7) + clang(x, 2.19, 260, 14, .5)
for d in (2.5, 2.74, 3.05, 3.5):  # and it drips
    y += .5 * (x >= d) * np.sin(2 * np.pi * (760 + 300 * (x - d) * 12) * np.maximum(0, x - d)) * np.exp(-np.maximum(0, x - d) * 40)
save("clone_open", hall(np.tanh(1.1 * y), .9, .25), .95)

# --- Version 17: it tears the place down ---
# Nothing here may ring: no steady notes, only blows, sheet steel giving way, things
# breaking off, and claws that catch and slip.
ruin = np.random.default_rng(1717)  # a generator of its own, so that nothing above changes
grain = lambda x: ruin.normal(0, 1, len(x))


def heavy(x, at, g=1.0, low=62):
    """Something of a few hundred kilos meets the floor: felt more than heard."""
    n = np.maximum(0, x - at)
    f = 30 + low * np.exp(-n * 26)
    y = 1.7 * np.sin(2 * np.pi * np.cumsum(f * (x >= at)) / SR) * np.exp(-n * 11)
    y += 1.5 * band(grain(x), 45, 260) * np.exp(-n * 17) + 1.0 * band(grain(x), 260, 3200) * np.exp(-n * 48)
    return g * (x >= at) * y


def shards(x, at, long, many, lo, hi, fade=3.0, size=.012):
    """A crowd of tiny cracks, thick at first and then fewer. Each is noise, not a note."""
    y = np.zeros(len(x))
    for d in np.minimum(ruin.exponential(long / fade, many), long):
        i = int((at + d) * SR); m = int(SR * size * ruin.uniform(.3, 2.2))
        if i + m >= len(x): continue
        k = np.arange(m) / SR; f = lo * (hi / lo) ** ruin.random()
        hiss = np.convolve(ruin.normal(0, 1, m), np.ones(max(1, int(SR / f / 3))), "same")
        y[i:i + m] += ruin.uniform(.2, 1) ** 2 * hiss * np.exp(-k * 5 / (m / SR)) * np.sin(2 * np.pi * f * k * ruin.uniform(.97, 1.03) + ruin.normal(0, .5))
    return y / (np.abs(y).max() + 1e-9)


def buckle(x, at, long, g=1.0):
    """Sheet steel folding: a coarse roar that pops and jolts as it goes."""
    n = x - at; on = np.clip(n / .015, 0, 1) * np.clip((long - n) / (long * .6), 0, 1)
    jolt = np.repeat(ruin.uniform(0, 1, len(x) // 420 + 1) ** 2.5, 420)[:len(x)]
    jolt = np.convolve(jolt, np.hanning(180) / np.hanning(180).sum(), "same")
    y = band(grain(x), 110, 900) * 1.2 + band(grain(x), 900, 4200) * .8
    return g * on * (np.tanh(3 * y * (.12 + 1.6 * jolt)) + .7 * shards(x, max(at, 0), long, int(130 * long), 300, 3800, 1.6))


def claws(x, at, long, high, g=1.0):
    """Four claws dragged through sheet metal. Rough, with a shriek that never holds still."""
    n = np.clip((x - at) / long, 0, 1); on = np.clip((x - at) / .03, 0, 1) * np.clip((at + long - x) / .09, 0, 1)
    y = np.zeros(len(x))
    walk = lambda rate, depth: np.exp(depth * np.interp(x * rate, np.arange(int(x[-1] * rate) + 3), ruin.normal(0, 1, int(x[-1] * rate) + 3)))
    for k in range(4):
        slip = np.clip(np.sin(2 * np.pi * np.cumsum((31 + 9 * k) * walk(14, .45)) / SR), 0, 1) ** 1.5  # catches and slips
        f = high * (1, 1.31, 1.77, 2.23)[k] * walk(23, .13) * (1 + .22 * np.sin(np.pi * n))
        shriek = np.tanh(1.8 * np.sin(2 * np.pi * np.cumsum(f * (1 + .05 * band(grain(x), 60, 700))) / SR))
        y += np.roll(slip, 300 * k) * (.42 * shriek + 1.0 * band(grain(x), high * (1.4 + .5 * k), min(10000, high * (3 + k)))) * walk(9, .35)
    return g * on * (y + 1.1 * band(grain(x), 120, 700) * walk(18, .5))


def close(y, seconds=.8, share=.2):
    """Into the room, by hall() but with these dice."""
    global rng
    kept, rng = rng, ruin
    y = hall(np.tanh(1.25 * y / np.abs(y).max() * 1.6), seconds, share)
    rng = kept
    return y


# 1: a locker goes over, and what was in it comes out
x = t(1.9); save("wreck1", press(close(.5 * buckle(x, 0, .3) + 1.5 * heavy(x, .20, 1.2) + .9 * buckle(x, .21, .5) + heavy(x, .47, .55, 45) + .75 * shards(x, .3, 1.3, 90, 500, 5200)), 11), .97)
# 2: something very heavy is dropped, rocks, and settles
x = t(1.8); save("wreck2", press(close(2.1 * heavy(x, 0, 1.2, 80) + .5 * buckle(x, .01, .22) + 1.0 * heavy(x, .36, .8, 48) + .35 * buckle(x, .36, .2) + .6 * heavy(x, .60, .6, 42) + .35 * heavy(x, .75, .5, 40) + .4 * shards(x, .05, 1.0, 50, 250, 2600)), 11), .97)
# 3: shelving comes down one bay after another
x = t(2.4); y = np.zeros(len(x))
for k, d in enumerate((0, .17, .29, .48, .60, .86)):
    y += (.7 + .5 * ruin.random()) * heavy(x, d, .8, 44 + 6 * k) + .55 * buckle(x, d, .26) + .5 * shards(x, d, .7, 45, 600, 6000)
save("wreck3", press(close(y + 1.2 * heavy(x, 1.05, 1.1, 70)), 11), .97)
# 4: a door is torn off, and thrown
x = t(2.2); save("wreck4", press(close(1.0 * claws(x, 0, .55, 610) / 2 + 1.1 * buckle(x, .1, .6) + 1.7 * heavy(x, .92, 1.2, 74) + .8 * buckle(x, .93, .35) + .6 * heavy(x, 1.2, .5) + .5 * shards(x, .95, 1.0, 60, 400, 4200)), 11), .97)
# 5: a cabinet is shoved across the concrete into a wall
x = t(2.0); push = np.clip(x / .05, 0, 1) * np.clip((.78 - x) / .02, 0, 1); judder = np.clip(np.sin(2 * np.pi * np.cumsum(24 + 14 * x) / SR) + .3, 0, 1)
save("wreck5", press(close(1.5 * push * judder * (band(grain(x), 70, 620) + .55 * band(grain(x), 620, 3400)) + 1.8 * heavy(x, .78, 1.3, 78) + .9 * buckle(x, .79, .42) + .55 * shards(x, .8, 1.1, 80, 500, 5600)), 11), .97)
# Its claws, through whatever is in the way: long, short, and twice over
x = t(1.5); save("rake1", close(claws(x, 0, 1.15, 640), .6, .16), .85)
x = t(1.0); save("rake2", close(claws(x, 0, .62, 820) + .5 * heavy(x, .6, .7), .6, .16), .85)
x = t(1.6); save("rake3", close(claws(x, 0, .45, 720) + 1.1 * claws(x, .58, .70, 560), .6, .16), .85)


# --- Version 19: the sprinklers, which stay on ---
# Heard for the rest of a run, so there is nothing in them to get tired of: no note, no
# hiss, no single drop that sticks out and gives the loop away. All of it goes round in
# circles, so the ends meet. The three lengths share no factor.
wet = np.random.default_rng(1919)


def around(y, h):
    """Convolution that goes round, so a loop stays one."""
    return np.fft.irfft(np.fft.rfft(y) * np.fft.rfft(h, len(y)), len(y))


def drops(n, rate, lo, hi, spread, room, fade):
    """Drops on a hard floor: so many a second, each a grain of noise a few thousandths long,
    and a little of the room after it. Every size has a grain and a room of its own, or the
    same few would colour the whole of it and ring."""
    y = np.zeros(n); k = np.arange(int(SR * 6 / fade)) / SR
    for i in range(96):  # the small ones are higher, shorter and lighter
        f = lo * (hi / lo) ** ((i + wet.random()) / 96)
        hits = np.zeros(n); m = max(1, int(rate * n / SR / 96))
        np.add.at(hits, wet.integers(0, n, m), np.exp(wet.normal(0, spread, m)) * wet.choice((-1, 1), m))
        grain = wet.normal(0, 1, len(k)) * np.exp(-k * f * .55) * np.minimum(1, k * 6000); grain /= np.sqrt((grain ** 2).sum())
        after = wet.normal(0, 1, len(k)) * np.exp(-k * fade); after /= np.sqrt((after ** 2).sum())
        y += around(hits, grain + room * after) * (lo / f) ** .25
    return y / np.std(y)


def toned(y, curve):
    """Smooth the spectrum onto a curve, [hertz, decibels], so that no part of it rings."""
    f = np.fft.rfft(y); hz = np.fft.rfftfreq(len(y), 1 / SR); hz[0] = hz[1]
    mid = np.geomspace(40, SR / 2, 49)
    power = [np.mean(np.abs(f[(hz >= m / 1.09) & (hz < m * 1.09)]) ** 2) for m in mid]
    want = np.interp(np.log(hz), np.log([c[0] for c in curve]), [c[1] for c in curve])
    have = np.interp(np.log(hz), np.log(mid), 10 * np.log10(power))
    y = np.fft.irfft(f * 10 ** ((want - have) / 20), len(y))
    return y / np.std(y)


def level(y):
    """Even out the loudness over a tenth of a second and more, all the way round."""
    k = np.hanning(SR // 4); k /= k.sum()
    return y / np.sqrt(around(y ** 2, np.roll(np.pad(k, (0, len(y) - len(k))), -len(k) // 2)))


def save_wide(name, left, right, rms):
    """Two sides, kept at a loudness and not a peak: these are mixed against each other."""
    y = np.stack([left / np.std(left), right / np.std(right)], 1) * rms
    y = np.tanh(y / .9) * .9  # the odd one that reaches this far
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((y * 32767).astype("<i2").tobytes())


# The whole building of it, from everywhere: dark, and slowly drifting
n = SR * 17; x = t(17)
sides = [toned(drops(n, 9000, 300, 3200, .4, 3, 4.6),
               ((40, -30), (90, -12), (200, -1), (450, 0), (1000, -4), (2000, -10), (4000, -19), (7000, -32), (11025, -50))) for s in range(2)]
save_wide("rain_wash", *[level(y) * (1 + .10 * np.sin(2 * np.pi * (2 * x / 17 + .3 * s)) + .06 * np.sin(2 * np.pi * (5 * x / 17 + .1 + .4 * s))) for s, y in enumerate(sides)], .13)
# The floor around you: many small drops, with a little of the room
n = SR * 13
sides = [toned(drops(n, 2600, 500, 5200, .25, .5, 12), ((40, -40), (120, -22), (300, -8), (700, -1), (1300, 0), (2200, -4), (3500, -10), (5500, -17), (8000, -29), (11025, -44))) for s in range(2)]
save_wide("rain_floor", *[level(y) for y in sides], .13)
# A head near by, dripping more than it sprays. It has a place, so one side is enough
n = SR * 11
y = toned(drops(n, 260, 600, 4200, .25, .55, 14), ((40, -40), (150, -20), (400, -5), (900, 0), (1800, -3), (3200, -9), (5500, -18), (8000, -29), (11025, -43)))
save("rain_drip", np.tanh(level(y) / 3.2), .6, True)

# --- Version 20: the radar in your hands. A tick with a little body, as its pitch says something ---
rng = np.random.default_rng(2020)
x = t(.085)
save("radar_tick", np.sin(2 * np.pi * (880 * x + 2.2 * (1 - np.exp(-x * 120)))) * np.exp(-x * 62) + .35 * sine(1760, x) * np.exp(-x * 110)
     + .30 * band(rng.normal(0, 1, len(x)), 1800, 6000) * np.exp(-x * 420), .8)
x = t(2)  # whole cycles, so it loops. The coil, and the beam going over and back
save("radar_hum", (sine(110, x) + .5 * sine(221, x) + .22 * sine(442, x) * (1 + .6 * sine(2.5, x))) * (1 + .18 * sine(2.5, x))
     + .12 * band(rng.normal(0, 1, len(x)), 900, 2600) * (1 + .7 * sine(2.5, x)), .5, True)
# --- Version 20: being thrown down and killed. Its own dice, for these and nothing after them ---
rng = np.random.default_rng(2020)
white = lambda x: rng.normal(0, 1, len(x))


def blow(x, at, f, fall, g=1.0):
    """Something heavy landing: a note that drops as it dies away, felt more than heard."""
    n = np.maximum(0, x - at)
    return g * (x >= at) * np.sin(2 * np.pi * (f * n + f * .9 / 30 * (1 - np.exp(-n * 30)))) * np.exp(-n * fall) * np.minimum(1, n * 900)


def crunch(x, at, lo, hi, fall, g=1.0):
    n = np.maximum(0, x - at)
    return g * (x >= at) * band(white(x) * drift(x, 260, .9), lo, hi) * np.exp(-n * fall)


# Seized: cloth, and the air going out of you. Short and dull; everything else stops with it
x = t(.30)
save("kill_seize", np.tanh(1.5 * (blow(x, 0, 62, 15) + crunch(x, .004, 200, 1500, 30, 2.4) + crunch(x, .05, 300, 1100, 18, 1.2))), .8)

# The floor: a low boom with bone in front of it, a second knock as your head bounces, grit
x = t(1.5)
y = 1.5 * blow(x, 0, 41, 5.5) + 1.0 * blow(x, 0, 74, 12) + 4.5 * crunch(x, 0, 160, 3200, 34) + 2.5 * crunch(x, .006, 90, 600, 13)
y += .55 * blow(x, .17, 58, 16) + 1.6 * crunch(x, .17, 200, 1900, 45)
y += .10 * spittle(x, 50) * np.exp(-x * 5)
save("kill_slam", hall(np.tanh(1.7 * y), .8, .14)[:int(SR * 1.5)], .95)

# Hauled along or turned over, by something that does not notice your weight
x = t(.34)
save("kill_haul", np.tanh(1.3 * (band(white(x) * drift(x, 60, .8), 150, 1600) * 1.6 * np.sin(np.pi * np.clip(x / .22, 0, 1)) ** 1.5 + blow(x, .17, 55, 18, .7) + crunch(x, .17, 200, 1800, 35, 1.8))), .85)

# Its breath on you: two short sniffs, and then one long one going in, wet and very close
x = t(1.25); y = np.zeros(len(x))
for at, long, g in ((.02, .15, .55), (.24, .17, .7), (.55, .58, 1.0)):
    n = np.clip((x - at) / long, 0, 1); shape = np.sin(np.pi * n) ** 1.2 * n ** .4
    y += g * shape * (band(white(x), 260, 2100) * (.55 + .45 * np.sin(2 * np.pi * 27 * x + 2 * np.sin(9 * x))) + .8 * band(white(x), 50, 190))
y += .05 * spittle(x, 30) + .45 * voice(x, glide(x, (0, 34), (1.25, 47)), ((0, *SHUT), (1.25, *SHUT)), .5, 17, .7, jitter=.08, double=.5, edge=.05) * np.clip(x / 1.2, 0, 1) ** 2
y = y / np.sqrt(np.mean(y ** 2)) * .6
save("kill_breath", y / (1 + np.abs(y) ** 1.5) ** (1 / 1.5), .8)

# The strike: all of its weight behind one roar, cut off as the jaws meet. Then only the low end of it
x = t(1.6)
shape = ((0, *SHUT), (.05, *TORN), (.14, *ROAR), (.24, *SHUT), (1.6, *SHUT))
roar = voice(x, glide(x, (0, 120), (.08, 330), (.2, 190), (1.6, 60)), shape, 1.1, 41, .75, jitter=.06, shimmer=.45, double=.5, edge=.09)
roar += 1.2 * voice(x, glide(x, (0, 58), (.1, 84), (.3, 52), (1.6, 38)), shape, .5, 29, .6, jitter=.06, double=.55, edge=.07)
roar = np.tanh(roar / np.sqrt(np.mean(roar[:int(.2 * SR)] ** 2)) * .9) * np.clip(x / .012, 0, 1) * np.where(x < .17, 1, np.exp(-(x - .17) * 16))
y = 1.0 * roar / np.abs(roar).max() + 1.2 * blow(x, 0, 52, 8) + 1.7 * blow(x, .125, 38, 4.5) + 1.1 * crunch(x, .125, 110, 2900, 30) + .7 * crunch(x, .20, 200, 1900, 42) + .5 * crunch(x, .33, 150, 1500, 55)
y += .22 * spittle(x, 70) * np.exp(-np.maximum(0, x - .1) * 4)
save("kill_strike", y / (1 + np.abs(y) ** 1.5) ** (1 / 1.5), .95)

# --- Version 20: the hush between the last panel and the alarm ---
last = np.random.default_rng(2020)
# What is still in the pipes: one drop at a time, and the empty building after it
for i, (low, high) in enumerate(((620, 1180), (480, 930), (760, 1320))):
    x = t(1.1); y = .5 * band(last.normal(0, 1, len(x)), 1200, 5000) * np.exp(-x * 420)
    n = np.maximum(0, x - .018)  # the bubble it drags under, closing
    y += (x > .018) * np.sin(2 * np.pi * np.cumsum(low + (high - low) * (1 - np.exp(-n * 34))) / SR) * np.exp(-n * 42) * np.minimum(1, n * 900)
    tail = last.normal(0, 1, len(x)) * np.exp(-x * 5.5); tail = band(tail, 250, 3200)
    echo = np.fft.irfft(np.fft.rfft(y, 2 * len(x)) * np.fft.rfft(tail, 2 * len(x)), 2 * len(x))[:len(x)]
    save(f"last_drop{i + 1}", y + .30 * echo / np.abs(echo).max(), .7)
# The mains coming back: a hum that climbs for as long as the lamps take (HUSH_TIME less
# HUSH_DARK), and everything closing at once at the end of it
x = t(4.4); top = 2.6; up = np.clip(x / top, 0, 1)
turn = 2 * np.pi * np.cumsum(28 + 32 * up ** 1.6) / SR
y = sum(np.sin(turn * k + k) / k ** .8 * up ** (1 + .25 * k) for k in (1, 2, 3, 4, 6, 8)) * .30
y += .30 * band(last.normal(0, 1, len(x)), 90, 700) * up ** 3
y *= np.where(x < top, 1, np.exp(-np.maximum(0, x - top) * 2.2)) * np.minimum(1, x * 3)
n = np.maximum(0, x - top); hit = x > top
y += hit * (1.5 * np.sin(2 * np.pi * (44 * n + 2.2 * (1 - np.exp(-n * 16)))) * np.exp(-n * 3.2)
            + .9 * band(last.normal(0, 1, len(x)), 60, 900) * np.exp(-n * 9) + .5 * band(last.normal(0, 1, len(x)), 900, 4200) * np.exp(-n * 45))
save("power_up", np.tanh(y * 1.1), .9)

# --- Version 20: what gives it away, and your own lungs ---
lungs = np.random.default_rng(2020)
rng, before20 = lungs, rng  # its voice is made with whatever dice `rng` is


def air(x, lo, hi, curve):
    """Breath through a mouth: noise, louder and softer along a curve of (second, loudness)."""
    return band(lungs.normal(0, 1, len(x)), lo, hi) * np.interp(x, *zip(*curve))


def weight(x, at, g=1.0):
    """A heavy hand put down on a hard floor: no clang, a dull give, and the nails after it."""
    n = np.maximum(0, x - at); on = x >= at
    y = on * (1.0 * np.sin(2 * np.pi * (52 * n + 1.2 * (1 - np.exp(-n * 30)))) * np.exp(-n * 17) + .9 * band(lungs.normal(0, 1, len(x)), 60, 340) * np.exp(-n * 30) * 2)
    for i in range(4):
        m = np.maximum(0, x - at - .018 - .021 * i - lungs.uniform(0, .008))
        y += .5 * (m > 0) * band(lungs.normal(0, 1, len(x)), 900, 3600) * np.exp(-m * 170)
    return g * y


# Close by: it shifts its weight, and breathes through too many teeth
for i, (steps, low) in enumerate(((((0, 1), (.52, .8)), 58), (((.05, .9), (.34, .5), (.80, 1)), 51), (((.0, .7), (.66, 1)), 64))):
    x = t(1.9)
    y = sum(weight(x, at, g) for at, g in steps) * 1.0
    y += .55 * air(x, 240, 1500, ((0, 0), (.55, 0), (.95, 1), (1.25, .5), (1.8, 0)))
    y += .8 * swell(x, .7, .9, 4) * voice(x, glide(x, (0, low), (1.9, low * .78)), ((0, *SHUT), (1.9, *SHUT)), .9, 17, .8, jitter=.08, double=.5)
    save(f"near{i + 1}", hall(y, .7, .2)[:int(2.3 * SR)], .8)
# Stalking, and too close to keep it in any longer: one wet, slow breath, and a nail
x = t(1.8)
y = air(x, 300, 2400, ((0, 0), (.5, 1), (.72, .12), (.9, .8), (1.7, 0))) + .7 * swell(x, .5, .6, 4) * voice(x, glide(x, (0, 74), (1.8, 49)), ((0, *SHUT), (1.8, *SHUT)), 1.0, 13, .9, jitter=.1, double=.5)
save("poise", hall(y + .35 * spittle(x, 30) * np.exp(-x) + .8 * weight(x, .74, .5), .6, .15), .75)
# You: in, and held; out again with care; and not in time
x = t(.6); save("breath_in", air(x, 700, 4200, ((0, 0), (.32, 1), (.42, .5), (.47, 0), (.6, 0))), .6)
x = t(1.1); save("breath_out", air(x, 350, 2600, ((0, 0), (.12, 1), (.5, .5), (1.1, 0))), .6)
x = t(1.9); save("gasp", air(x, 450, 4200, ((0, .7), (.04, 1), (.16, .3), (.2, 0), (.24, .2), (.62, 1), (.70, 0), (.95, .8), (1.2, .1), (1.3, .5), (1.55, .1), (1.9, 0))), .9)
# A shoulder against the wall, slowly
x = t(.35); save("thud", np.sin(2 * np.pi * 70 * x) * np.exp(-x * 24) + 1.6 * band(lungs.normal(0, 1, len(x)), 60, 420) * np.exp(-x * 26) + .25 * band(lungs.normal(0, 1, len(x)), 500, 2500) * np.exp(-x * 14), .7)
rng = before20

# --- Version 21: what it does while it strikes. Its own dice ---
# The strike itself is over in a tenth of a second and nearly all bass. This is its voice:
# a snarl tearing open into a screech, in the range where ears are keenest, on into the
# dark, where it breaks and runs out in its chest
before21 = rng
rng = np.random.default_rng(2121)
x = t(1.5); hold = swell(x, .010, .62, 5.5) * (1 - .30 * np.exp(-((x - .36) / .035) ** 2))
shape = ((0, *ROAR), (.06, *TORN), (.5, *TORN), (.75, *ROAR), (1.5, *SHUT))
high = glide(x, (0, 310), (.07, 690), (.30, 820), (.37, 600), (.52, 900), (.72, 520), (1.5, 170))
low = glide(x, (0, 96), (.10, 142), (.5, 118), (.8, 82), (1.5, 44))
y = 1.25 * voice(x, high, shape, 1.3, 47, .75, jitter=.06, shimmer=.45, double=.45, edge=.09)
y += .8 * voice(x, high * 1.19 * drift(x, 4, .07), shape, 1.7, 61, .85, jitter=.085, shimmer=.5, double=.35)
y += 1.0 * voice(x, low, shape, .7, 29, .65, jitter=.06, shimmer=.4, double=.55, edge=.08)
save("kill_screech", press(hall(band(np.tanh(.6 * hold * (y + .3 * spittle(x, 90))), 60, 8500), .6, .12)[:int(1.7 * SR)], 8), .95)
rng = before21

# --- Version 22: the maintenance tunnels. Their own dice ---
before22, before22_drops = rng, wet
rng = wet = np.random.default_rng(2222)
fuzzy = lambda x, lo, hi: band(rng.normal(0, 1, len(x)), lo, hi)
# A steel pipe a good metre wide answers in lumps, not in notes: where they lie (Hz), and how strongly
BORE = ((58, 1.0), (91, .9), (137, .8), (196, .7), (274, .55), (371, .45), (523, .33), (760, .22), (1130, .13))


def pipe(y, seconds=1.1, share=.5, top=2600):
    """Inside sheet steel: the walls slap back at once, the long way down it dies slowly and darkly."""
    y = y * np.clip((len(y) - np.arange(len(y))) / (SR * .06), 0, 1)
    k = np.arange(int(SR * seconds)) / SR
    tail = .55 * band(rng.normal(0, 1, len(k)), 70, top) * np.exp(-k * 11 / seconds)
    for f, g in BORE:  # each lump is a narrow band of noise, so nothing rings
        tail += .5 * g * band(rng.normal(0, 1, len(k)), f * .93, f * 1.07) * np.exp(-k * (5.5 + f / 160) / seconds)
    tail *= np.minimum(1, k * 400)
    for d, g in ((.0036, 1), (.0061, -.8), (.0095, .6), (.0148, -.45), (.0233, .35)):
        tail[int(d * SR)] += g * 2.5
    size = len(y) + len(k)
    echo = np.fft.irfft(np.fft.rfft(y, size) * np.fft.rfft(tail, size), size)
    return np.concatenate([y, np.zeros(len(k))]) / np.abs(y).max() + share * echo / np.abs(echo).max()


def sheet(x, at, f, fall, g=1.0, hard=.5):
    """A weight on sheet steel: it gives, and booms lower as it comes to rest. hard: how much of a slap."""
    n = np.maximum(0, x - at); on = (x >= at) * np.minimum(1, n * 700)
    bend = f * n + f * .5 / 26 * (1 - np.exp(-n * 26))
    y = np.sin(2 * np.pi * bend) * np.exp(-n * fall) + .45 * np.sin(2 * np.pi * 1.71 * bend + 1) * np.exp(-n * fall * 1.5)
    y += .8 * fuzzy(x, 50, 420) * np.exp(-n * fall * 2)
    return g * on * (y + hard * fuzzy(x, 350, 3000) * np.exp(-n * 75))


def hump(x, at, long, lean=.4):
    """Comes and goes once between `at` and `at + long`; leans towards its beginning below .5."""
    n = np.clip((x - at) / long, 0, 1)
    return np.sin(np.pi * n ** (np.log(.5) / np.log(lean))) ** 1.5


def lay(y, bit, at, g=1.0):
    """Puts a piece into a loop, whatever runs past the end going on at the beginning."""
    np.add.at(y, (int(at * SR) + np.arange(len(bit))) % len(y), g * bit)


def soft(y, drive=1.0):
    """Louder, without a corner anywhere that would sound like a machine."""
    y = drive * y / np.sqrt(np.mean(y ** 2)) * .3
    return y / (1 + np.abs(y) ** 2.2) ** (1 / 2.2)


def lean(y, db, below=130):
    """Takes that much off the deep end, which small speakers cannot give and which only eats room."""
    hz = np.fft.rfftfreq(len(y), 1 / SR)
    return np.fft.irfft(np.fft.rfft(y) * 10 ** (-db / 20 / (1 + (hz / below) ** 4)), len(y))


def dull(y, f):
    """Everything above `f` further and further away, without an edge that would ring."""
    return np.fft.irfft(np.fft.rfft(y) / (1 + (np.fft.rfftfreq(len(y), 1 / SR) / f) ** 5), len(y))


def heard(y, db, most=.93):
    """To one loudness as ears have it (A-weighted, over all of it). What would go past `most` is turned
    down for a moment, and not cut off. Returns the sound, and the peak to save it with."""
    f2 = np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 1) ** 2
    ear = 1.2589 * 12194 ** 2 * f2 ** 2 / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2))
    wide = 264; fade = np.hanning(wide + 3)[1:-1]; fade /= fade.sum()
    whole, up = y, 1.0
    for i in range(8):  # turning down takes a little off each time, so again from the beginning, with more
        y = whole * up
        top = np.lib.stride_tricks.sliding_window_view(np.pad(np.abs(y), wide, "wrap"), wide + 1).max(1)
        y = y * np.convolve(np.minimum(1, most / (top + 1e-9)) ** .75, fade, "valid")[:len(y)]
        up *= 10 ** (db / 20) / np.sqrt(np.mean(np.fft.irfft(np.fft.rfft(y) * ear, len(y)) ** 2))
    y = y * min(1, .96 / np.abs(y).max())
    return y, np.abs(y).max()


def hinge(x, at, long, f, g=1.0):
    """Dry iron turning on iron: it sticks, lets go, and sticks again."""
    n = np.clip((x - at) / long, 0, 1)
    turn = 2 * np.pi * np.cumsum(f * (1 + .35 * np.sin(np.pi * n)) * drift(x, 11, .16)) / SR
    stick = np.clip(np.sin(2 * np.pi * np.cumsum(19 * drift(x, 7, .4)) / SR) + .2, 0, 1) ** 1.3
    groan = np.tanh(1.6 * (np.sin(turn) + .6 * np.sin(2.03 * turn) + .4 * np.sin(3.4 * turn))) + 1.3 * fuzzy(x, f * 1.5, f * 9)
    return g * np.sin(np.pi * n) ** .6 * stick * groan


# The lid comes up: a hand on the grip, its weight leaving the frame, the hinge, and it lies open
x = t(1.35)
y = .7 * sheet(x, 0, 190, 34, 1, 1.2) + 1.0 * sheet(x, .15, 96, 15, 1, .8) + .8 * hinge(x, .2, .72, 205) + .35 * fuzzy(x, 250, 1700) * hump(x, .16, .5)
y += 1.5 * sheet(x, .98, 74, 11, 1, .9) + .5 * sheet(x, 1.06, 118, 19)
save("hatch_lift", *heard(lean(pipe(y, 1.0, .5)[:int(SR * 2.0)], 5) * np.clip((2.0 - t(2.0)) / .4, 0, 1), -23))
# And shut: a short complaint, a great deal of steel meeting its frame, and the shaft swallowing it
x = t(1.3)
y = .55 * hinge(x, 0, .27, 260) + 2.4 * sheet(x, .25, 61, 6.5, 1, 2.6) + 1.9 * sheet(x, .254, 211, 10, 1, 1.6) + .9 * sheet(x, .257, 463, 13, 1, 1) + .8 * sheet(x, .36, 83, 13, 1, .8) + .35 * sheet(x, .45, 101, 20)
y = pipe(y, 1.9, .85, 1500)
for d, g in ((.054, .45), (.108, .28), (.163, .17)):  # nine metres down, and back up
    y[int(d * SR):] += g * band(y, 40, 900)[:-int(d * SR)] * np.abs(y).max()
save("hatch_drop", *heard(lean(y[:int(SR * 2.9)], 13) * np.clip((2.9 - t(2.9)) / .9, 0, 1), -22, .85))

# You, on hands and knees: a palm, cloth drawn over the steel, a knee. It booms under you
pace = ((.0, .21, 104, 77), (.01, .24, 96, 82), (.0, .19, 110, 73), (.015, .22, 100, 79))
for i, (palm, knee, high, low) in enumerate(pace):
    x = t(.5)
    y = .55 * sheet(x, palm, high, 21, 1, 1.0) + 1.0 * sheet(x, knee, low, 14, 1, .45) + .2 * sheet(x, knee + .09, 140, 30, 1, .7)
    y += (.34 * fuzzy(x, 500, 3600) + .30 * fuzzy(x, 160, 700)) * hump(x, palm + .03, .30, .55) * drift(x, 42, .6)
    save(f"crawl{i + 1}", *heard(lean(pipe(y, .55, .42)[:int(SR * .85)], 8) * np.clip((.85 - t(.85)) / .3, 0, 1), -23.5))
# The same with water over the steel: less boom, a hand pushing through, and drops off the sleeve
for i, (palm, knee, high, low) in enumerate(pace):
    x = t(.9)
    y = .35 * sheet(x, palm, high, 26, 1, .3) + .6 * sheet(x, knee, low, 18, 1, .15)
    push = water(.9, .45, .62, .5, 90, 2100, 3); push = push / np.abs(push).max()
    y += 1.0 * push + .5 * np.roll(push, int(knee * SR)) * (x > knee)
    save(f"crawl_wet{i + 1}", *heard(pipe(y, .5, .3, 3200)[:int(SR * 1.1)] * np.clip((1.1 - t(1.1)) / .3, 0, 1), -21))

# It, on sheet steel made for a man on his knees: the blow, the wall folding, and the whole
# bore booming after. Enough of it between 400 and 3000 Hz to come through any water
kept22, ruin = ruin, rng  # the sheet steel of version 17, with these dice
for i, blows in enumerate((((0, 1.0, 47), (.21, .5, 66)), ((0, .8, 55), (.13, 1.0, 43)), ((0, 1.0, 40), (.17, .45, 70), (.33, .6, 52)))):
    x = t(1.1); y = np.zeros(len(x))
    for at, g, f in blows:
        y += g * (2.0 * sheet(x, at, f, 8, 1, 1.5) + .8 * sheet(x, at + .004, f * 2.6, 13) + 1.5 * buckle(x, at + .008, .30) + .35 * shards(x, at + .02, .4, 50, 700, 4200))
    y += .5 * claws(x, blows[-1][0] + .06, .30, 560) * np.exp(-x * 2)
    save(f"duct_bang{i + 1}", *heard(lean(pipe(y, 1.5, .8, 2200)[:int(SR * 2.3)], 15, 120) * np.clip((2.3 - t(2.3)) / .8, 0, 1), -18.5, .8))

# It coming through: too big for the bore, so it never stops touching it. Limbs, claws that
# catch and slip, its back along the roof, the steel popping out behind it, and its breath
long = 9; n = SR * long; y = np.zeros(n)
at = 0.0; k = 0
while at < long - .1:  # four limbs, and no beat to them
    x = t(.5); g = rng.uniform(.5, 1)
    lay(y, 1.3 * sheet(x, .004, rng.uniform(46, 82), 13, 1, 1.0) + .55 * buckle(x, .006, .2) * rng.uniform(.3, 1), at, g)
    x = t(.3)
    lay(y, claws(x, .0, rng.uniform(.12, .24), rng.uniform(480, 760)), at + rng.uniform(.02, .07), .24 * g)
    at += rng.uniform(.11, .17) if k % 4 else rng.uniform(.24, .36); k += 1
scrub = band(rng.normal(0, 1, n), 130, 900) + .7 * band(rng.normal(0, 1, n), 900, 3300)
catch = band(rng.normal(0, 1, n), 0, 13); catch = np.clip(.45 + catch / np.std(catch) * .35, .08, 1.6)
y += .5 * scrub / np.std(scrub) * .3 * catch
for at in (.3, 2.5, 4.9, 7.0):  # in and out, through a throat with no room to open
    x = t(1.9); hold = hump(x, 0, 1.75, .42); low = rng.uniform(62, 78)
    breath = voice(x, glide(x, (0, low), (.7, low * 1.35), (1.9, low * .7)), ((0, *SHUT), (.7, *ROAR), (1.9, *SHUT)), 1.1, 23, .8, jitter=.08, double=.5, edge=.07)
    lay(y, hold * breath, at, .34)
y /= np.std(y)
k = np.arange(int(SR * .8)) / SR  # the bore round it: pipe() again, going round
tail = band(rng.normal(0, 1, len(k)), 70, 2400) * np.exp(-k * 14)
for f, g in BORE:
    tail += .5 * g * band(rng.normal(0, 1, len(k)), f * .9, f * 1.1) * np.exp(-k * 11)
echo = around(y, tail); y = y + .5 * echo / np.std(echo)
swing = np.sqrt(around(y ** 2, np.hanning(SR) / np.hanning(SR).sum())); y = y / (swing + .3 * swing.mean())
y, most = heard(lean(y, 13, 110), -16.5, .8)
save("duct_rush", y, most, True)
ruin = kept22

# Down there with nobody: air that hardly moves, something turning far off, and the steel ticking.
# Whole numbers of cycles, and every piece goes round, so the ends meet
n = SR * 16; x = t(16)
sides = []
ticks = [(rng.uniform(0, 16), rng.uniform(.15, 1) ** 1.5, rng.uniform(600, 1900), rng.uniform(.2, .8)) for i in range(19)]
knocks = [(1.9, .6), (6.2, 1.0), (6.9, .5), (12.6, .8)]
for s in range(2):
    y = toned(rng.normal(0, 1, n), ((30, -24), (48, -6), (75, 0), (120, -3), (200, -8), (330, -14), (600, -23), (1200, -34), (2500, -46), (11025, -70)))
    y *= 1 + .22 * np.sin(2 * np.pi * (x / 16 + .5 * s)) + .12 * np.sin(2 * np.pi * (3 * x / 16 + .2 + .3 * s))
    far = .30 * np.sin(2 * np.pi * 49 * x + 1.5 * np.sin(2 * np.pi * x / 8) + s) + .18 * np.sin(2 * np.pi * 73.5 * x + 2 * np.sin(2 * np.pi * x / 16 + 1) + s)
    y += far * (1 + .4 * np.sin(2 * np.pi * 2 * x / 16))
    for at, g, f, side in ticks:  # cooling, or the weight of the building
        k = t(.25); bit = band(rng.normal(0, 1, len(k)), f, f * 2.1) * np.exp(-k * 90) + .5 * sheet(k, .0, f * .22, 40, 1, 0)
        lay(y, bit, at, 1.1 * g * (side if s else 1 - side))
    for at, g in knocks:
        k = t(1.2); lay(y, band(sheet(k, .01, 57, 7, 1, .2), 30, 320), at + .003 * s, .9 * g)
    sides.append(y)
save_wide("duct_hum", *sides, .13)

# Water finding its way in: it runs along the steel, drops, and swallows air. Nothing in it
# above 2500 Hz to speak of, as that is where claws are
n = SR * 14; sides = []
for s in range(2):
    y = level(toned(drops(n, 5200, 240, 2600, .5, 2.2, 7), ((40, -24), (90, -12), (170, -4), (330, 0), (700, -2), (1200, -8), (2000, -17), (3500, -30), (7000, -46), (11025, -60))))
    for i in range(150):
        k = t(.16); f = 210 * 4 ** (rng.random() ** 1.4)
        lay(y, np.sin(2 * np.pi * f * k * (1 + rng.uniform(.8, 2.6) * k)) * np.exp(-k * (24 + f * .035)) * np.minimum(1, k * 500), rng.uniform(0, 14), rng.uniform(.4, 1.5))
    sides.append(y * (1 + .12 * np.sin(2 * np.pi * (3 * t(14) / 14 + .5 * s))))
save_wide("duct_water", *sides, .13)

# Your head goes under: the splash is cut off by the water closing over your ears
x = t(1.5); shut = np.exp(-np.maximum(0, x - .10) * 16)
y = (1.0 * fuzzy(x, 900, 5200) + .9 * fuzzy(x, 250, 1200)) * np.minimum(1, x * 60) * shut
n = np.maximum(0, x - .09)
y += 1.1 * np.sin(2 * np.pi * (74 * n + 105 * (1 - np.exp(-n * 9)) / 9)) * np.exp(-n * 5) * np.minimum(1, n * 50)
y += .75 * dull(bubbles(x, 150 * np.exp(-np.maximum(0, x - .12) * 3.2) * (x > .08), 160, 900, 1.6), 800) + .5 * fuzzy(x, 40, 230) * hump(x, .05, 1.4, .25)
save("submerge", soft(y, .9) * np.clip((1.5 - x) / .5, 0, 1), .8)
# The air going, and hands on the steel. All of it heard through water, each time with less in it
x = t(3.0); y = np.zeros(len(x))
for at, long, g in ((.05, .75, 1.0), (.95, .60, .7), (1.75, .5, .42)):
    gone = hump(x, at, long, .3)
    y += g * (1.5 * bubbles(x, 130 * gone, 170, 1000, 1.5) + .5 * gone * voice(x, glide(x, (0, 190), (3, 135)), ((0, 330, 820, 1500, 2300), (3, 300, 700, 1400, 2200)), .3, 19, .35, jitter=.03, double=.15))
for at, g in ((.30, 1), (.52, .8), (1.12, .8), (1.40, .5), (2.05, .35)):
    y += 1.3 * g * band(sheet(x, at, 88, 13, 1, .2), 40, 500)
y += .35 * fuzzy(x, 40, 200) * hump(x, 0, 3, .35) + .6 * bubbles(x, 9 * (x > 2.1), 240, 700, 1.5)
save("drown", soft(dull(y, 700), .85) * np.clip((3.0 - x) / .7, 0, 1), .8)
# Up again: a whoop of air dragged in over water, three coughs, each weaker, and a breath
x = t(2.5); y = np.zeros(len(x))
mouth = ((0, 560, 1250, 2500, 3500), (.5, 760, 1400, 2650, 3600), (2.5, 620, 1200, 2500, 3400))
y += .8 * hump(x, 0, .50, .62) * (gullet(x, rng.normal(0, 1, len(x)), mouth) + .25 * voice(x, glide(x, (0, 260), (.45, 430), (2.5, 430)), mouth, .6, 25, .3, jitter=.05, double=.2))
for at, g, f in ((.62, 1, 235), (1.02, .8, 215), (1.36, .5, 190)):
    n = np.maximum(0, x - at); on = (x >= at) * np.minimum(1, n * 220)
    burst = gullet(x, rng.normal(0, 1, len(x)), mouth) * (np.exp(-n * 26) + .30 * hump(x, at + .03, .24, .3))
    y += g * on * (1.5 * burst + .8 * hump(x, at + .02, .22, .3) * voice(x, glide(x, (at, f), (at + .25, f * .62)), mouth, .7, 31, .5, jitter=.06, shimmer=.35, double=.3) + .5 * fuzzy(x, 80, 300) * np.exp(-n * 30))
y += .42 * hump(x, 1.72, .62, .45) * gullet(x, rng.normal(0, 1, len(x)), mouth) + .10 * spittle(x, 45) * np.exp(-np.maximum(0, x - 1.4) * 3)
save("cough", soft(pipe(band(y, 90, 7000), .45, .16)[:int(SR * 2.6)], .8) * np.clip((2.6 - t(2.6)) / .3, 0, 1), .8)
rng, wet = before22, before22_drops

# An achievement: a plate is stamped, and a small bell on the same bench rings with it. It is
# heard over a game about listening, so it is short, and nothing in there sounds like it
stamp = np.random.default_rng(2626)
x = t(1.3); y = np.zeros(len(x))
n = stamp.normal(0, 1, len(x))
y += 1.0 * np.sin(2 * np.pi * (92 * x + 1.6 * (1 - np.exp(-x * 60)))) * np.exp(-x * 34) + .8 * band(n, 500, 2600) * np.exp(-x * 120)
for f, g, fall in ((784, .30, 4.2), (1569, .14, 6.0), (2163, .10, 8.5), (3290, .05, 13)):
    k = np.maximum(0, x - .07)
    y += g * np.sin(2 * np.pi * f * k) * np.exp(-k * fall) * np.minimum(1, k * 700)
save("feat", y * np.clip((1.3 - x) / .3, 0, 1), .6)

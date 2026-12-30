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
x = t(1.6); f = 700 + 500 * np.sin(np.pi * x / 1.6) + 60 * sine(31, x)
save("screech", np.tanh(3 * (sweep(f) + 0.7 * sweep(f * 1.51) + 0.6 * band(noise(x), 800, 5000))) * np.minimum(1, x * 25) * np.exp(-x * 1.3), 0.95)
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


def throat(x, f, grit=70):
    """A torn, rattling voice: detuned pitches chopped up by a rough flutter."""
    flutter = 0.55 + 0.45 * np.sign(sine(grit + 25 * sine(3.1, x), x))
    voice = sweep(f) + 0.8 * sweep(f * 1.06) + 0.7 * sweep(f * 1.49) + 0.6 * sweep(f * 0.5)
    return voice * flutter + 0.9 * band(noise(x), 700, 6500) * flutter


for i in range(6): noise(t(1.5))  # the screams moved to the end of this file; this keeps every later sound as it was
x = t(1.3); cracks = sum(np.exp(-np.abs(x - d) * 130) * (x >= d) * g for d, g in ((0, 1), (.07, .7), (.12, .9), (.31, .6), (.36, .8), (.62, .5)))
save("bite", np.tanh(3 * (band(noise(x), 300, 5000) * cracks + 0.8 * sine(58, x) * np.exp(-x * 9) + 0.35 * band(noise(x), 150, 900) * np.exp(-x * 2.6) * (0.6 + 0.4 * sine(11, x)))), 0.95)
x = t(0.22); save("snap", band(noise(x), 900, 5500) * (np.exp(-x * 90) + 0.6 * np.exp(-np.abs(x - .045) * 200) * (x > .045)) + 0.5 * sine(130, x) * np.exp(-x * 40), 0.9)
x = t(1.6); save("breath", band(noise(x), 350, 2600) * (np.clip(np.sin(np.pi * x / 0.7), 0, 1) ** 2 * (x < 0.7) + 0.7 * np.clip(np.sin(np.pi * (x - 0.8) / 0.75), 0, 1) ** 2 * (x > 0.8)), 0.6, True)
for i, (base, lean, long) in enumerate(((900, -500, .45), (520, 600, .6), (1300, -900, .3)), 1):
    x = t(long); save(f"far_screech{i}", ring(np.tanh(3 * throat(x, base + lean * x / long + 60 * sine(29, x), 45)) * np.sin(np.pi * x / long) ** .5, 2.2, 2200), 0.85)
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


x = t(0.75); at, ticks = 0.0, 0
for i in range(9):  # a rattle that slows down, like something thinking
    ticks = ticks + clack(x, at, 1350 + 90 * (i % 3), 0.55 + 0.45 * np.sin(np.pi * (i + 1) / 10)); at += 0.032 + 0.0065 * i
save("clicks", ring(np.tanh(2 * ticks), 0.9, 4200), 0.85)
x = t(0.16); save("click", ring(np.tanh(2.5 * (clack(x, 0, 1700) + clack(x, 0.045, 1500, .8) + clack(x, 0.085, 1850, .6))), 0.5, 4500), 0.9)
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


def scream(x, f, mouth, rough=75, tear=0.6):
    """Vocal cords pushed until they tear: jittering harmonics, broken up by a rasp, through a mouth."""
    ph = np.cumsum(f * (1 + wobble(x, 24, 0.05) + wobble(x, 190, 0.035))) / SR
    cords = sum(np.sin(2 * np.pi * ph * k + k * k) / k ** 0.75 * (f * k < 9500) for k in range(1, 22))
    cords = cords + tear * sum(np.sin(np.pi * ph * k) / k ** 0.5 * (f * k < 15000) for k in (1, 3, 5, 7, 9))  # the voice cracks an octave down
    rasp = np.clip(1 + tear * np.sin(2 * np.pi * np.cumsum(rough * (1 + wobble(x, 40, 0.35))) / SR) + wobble(x, 130, 0.5), 0.1, 2.5)
    return formants(np.tanh(1.1 * (cords + 1.6 * tear * noise(x)) * rasp), mouth)


AH, EE = ((950, 170, 1), (1500, 220, .8), (2900, 350, .75), (3900, 500, .4)), ((520, 130, .5), (2350, 260, 1), (3200, 320, .9), (4600, 600, .4))
unit = lambda x: x / np.sqrt(np.mean(x ** 2))
x = t(1.1); hold = np.minimum(1, x * 180) * np.exp(-np.maximum(0, x - .45) * 5)  # straight in, no build-up
save("grab", np.tanh(1.5 * (.75 * hold * unit(scream(x, 560 + 520 * np.minimum(1, x * 7) + 90 * x, AH, 68, .7))
     + .4 * hold * unit(scream(x, 205 + 60 * x, AH, 37, .9)) + 2.6 * sine(52, x) * np.exp(-x * 9) + 1.6 * band(noise(x), 60, 900) * np.exp(-x * 22))), 0.93)
x = t(1.6); hold = np.minimum(1, x * 250) * np.exp(-np.maximum(0, x - .85) * 5)
mouth = np.clip(x / .5, 0, 1)  # it opens as it screams
f = 980 + 640 * np.minimum(1, x * 9) - 330 * np.clip((x - .3) / .8, 0, 1)
high = (1 - mouth) * unit(scream(x, f, EE, 82, .65)) + mouth * unit(scream(x, f * 1.03, AH, 71, .8))
pig = unit(scream(x, 1750 + 700 * np.sin(np.pi * np.clip(x / .7, 0, 1)) + 130 * sine(27, x), EE, 118, .5))
low = unit(scream(x, 150 + 75 * np.exp(-x * 4), AH, 29, 1))
save("jumpscare", np.tanh(1.5 * (hold * (.8 * high + .5 * pig * (1 - .5 * mouth) + .55 * low) + .45 * hold * unit(band(noise(x), 2200, 7500)) * (.6 + .4 * np.sign(sine(43, x)))
     + 1.7 * sine(41, x) * np.exp(-x * 3))), 0.95)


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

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
x = t(0.45); save("splash", band(noise(x), 300, 3500) * np.exp(-x * 11) + 0.5 * sweep(500 - 600 * x) * np.exp(-x * 16), 0.8)
x = t(0.35); save("chirp", sine(np.where(x < 0.12, 1250, 1650), x) * np.exp(-((x % 0.12) * 12)) * (x < 0.3), 0.6)
x = t(2.2); save("caught", sine(46, x) * np.exp(-x * 1.8) + 0.35 * band(noise(x), 40, 260) * np.exp(-x * 2.5), 0.7)
x = t(0.4); save("flicker", band(noise(x), 90, 2500) * ((x * 25) % 1 < 0.4) * np.exp(-x * 5), 0.6)
x = t(1.5); save("blast_door", (0.7 * band(noise(x), 40, 400) + 0.4 * saw(33, x) + 0.25 * band(noise(x), 1200, 2600) * (0.5 + 0.5 * sine(9, x))) * (x < 0.9) + 1.6 * (x >= 0.9) * (sine(52, x) + 0.6 * band(noise(x), 80, 2500)) * np.exp(-np.maximum(0, x - 0.9) * 9), 0.9)
x = t(1.0); save("door_hit", sine(61, x) * np.exp(-x * 7) + 0.5 * sine(187, x) * np.exp(-x * 5) + 0.35 * sine(293, x) * np.exp(-x * 6) + band(noise(x), 60, 1500) * np.exp(-x * 22), 0.95)

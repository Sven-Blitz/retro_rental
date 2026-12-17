"""Render the original After Closing loop. Requires Python 3 and ffmpeg."""

from array import array
from math import exp, sin, tau
from pathlib import Path
import io
import subprocess
import sys
import wave

RATE = 24000
BEAT = 0.65
LENGTH = round(32 * BEAT * RATE)
ROOT = Path(__file__).resolve().parents[1]
samples = [0.0] * LENGTH


def note(pitch, start, beats, amplitude, voice):
    hz = 440 * 2 ** ((pitch - 69) / 12)
    offset = round(start * BEAT * RATE)
    duration = round(beats * BEAT * RATE)
    for i in range(duration):
        t = i / RATE
        envelope = min(t / 0.065, 1.0, (duration - i) / (RATE * 0.12))
        phase = tau * hz * t
        if voice == "keys":
            wave_value = (sin(phase) + 0.21 * sin(phase * 2.005) + 0.07 * sin(phase * 3)) * exp(-1.6 * t)
        elif voice == "pad":
            wave_value = 0.62 * sin(phase) + 0.38 * sin(phase * 1.003 + 0.42)
            envelope *= min(t / 0.45, (duration - i) / (RATE * 0.45), 1.0)
        else:
            wave_value = (sin(phase) + 0.18 * sin(phase * 2)) * exp(-1.8 * t)
        samples[(offset + i) % LENGTH] += amplitude * envelope * wave_value


# Warm electric keys, soft bass, and a quiet tape-synth pad. Eight bars.
chords = [
    (45, (60, 64, 67, 71)), (41, (60, 64, 65, 69)),
    (48, (59, 62, 64, 67)), (43, (59, 62, 65, 69)),
    (45, (60, 64, 67, 71)), (41, (60, 64, 67, 69)),
    (50, (60, 64, 65, 69)), (43, (59, 62, 65, 68)),
]
for bar, (root, chord) in enumerate(chords):
    start = bar * 4
    for pitch in chord:
        note(pitch, start - 0.22, 4.5, 0.018, "pad")
    for at, pitch in ((0, root), (2.55, root + 7)):
        note(pitch, start + at, 1.5, 0.115, "bass")
    for at, voice in ((0.25, 0), (0.85, 2), (1.50, 3), (2.4, 1), (3.12, 2)):
        note(chord[voice] + (12 if voice == 3 else 0), start + at, 1.42, 0.065, "keys")
    if bar in (1, 3, 5, 7):
        note(chord[0] + 12, start + 3.66, 1.30, 0.045, "keys")

# Circular echo keeps the tail continuous at the loop point.
dry = samples[:]
delay = round(RATE * 0.31)
for i in range(LENGTH):
    samples[i] += 0.17 * dry[(i - delay) % LENGTH] + 0.07 * dry[(i - 2 * delay) % LENGTH]
peak = max(map(abs, samples))
pcm = array("h", (round(x / peak * 0.52 * 32767) for x in samples))
if sys.byteorder != "little":
    pcm.byteswap()
buffer = io.BytesIO()
with wave.open(buffer, "wb") as wav:
    wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
    wav.writeframes(pcm.tobytes())
subprocess.run(
    ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "wav", "-i", "pipe:0",
     "-c:a", "libvorbis", "-q:a", "3", str(ROOT / "assets" / "after_closing.ogg")],
    input=buffer.getvalue(), check=True,
)

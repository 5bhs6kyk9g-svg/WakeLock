#!/usr/bin/env python3
"""Generate the silent / near-silent alarm sound candidates as CAF (and one WAV).

All files: 16-bit little-endian linear PCM, mono, 44.1 kHz, 29 s (system sounds are
expected to stay under 30 s). Run:  python3 scripts/make_sounds.py WakeLock/Sounds
"""
import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 44100
SECONDS = 29
N = RATE * SECONDS
FULL = 32767


def caf_bytes(samples):
    pcm = struct.pack("<%dh" % len(samples), *samples)
    out = bytearray()
    out += b"caff" + struct.pack(">HH", 1, 0)                       # file header
    # 'desc' chunk (CAFAudioDescription, big-endian)
    desc = struct.pack(">d4sIIIII", float(RATE), b"lpcm",
                       2,      # kCAFLinearPCMFormatFlagIsLittleEndian (signed int)
                       2, 1, 1, 16)  # bytesPerPacket, framesPerPacket, channels, bits
    out += b"desc" + struct.pack(">q", len(desc)) + desc
    # 'data' chunk: 4-byte edit count + samples
    out += b"data" + struct.pack(">q", 4 + len(pcm)) + struct.pack(">I", 0) + pcm
    return bytes(out)


def db(x):
    return 10 ** (x / 20.0)


def main(dest):
    dest = Path(dest)
    dest.mkdir(parents=True, exist_ok=True)
    rnd = random.Random(1234)

    variants = {
        # 1. Digital silence.
        "silence.caf": [0] * N,
        # 1b. 6 s digital silence: longer than the 5 s spacing, far below the 30 s fallback rule.
        "silence_6s.caf": [0] * (RATE * 6),
        # 2. +/-1 LSB random dither (~ -90 dBFS): non-zero data, inaudible.
        "dither_lsb.caf": [rnd.choice((-1, 0, 1)) for _ in range(N)],
        # 3. White noise at -60 dBFS: inaudible from another room, maybe faintly up close.
        "noise_-60dBFS.caf": [int(rnd.uniform(-1, 1) * FULL * db(-60)) for _ in range(N)],
        # 4. 30 Hz sine at -30 dBFS: below what an iPhone speaker can reproduce.
        "subbass_30Hz_-30dBFS.caf": [int(math.sin(2 * math.pi * 30 * i / RATE) * FULL * db(-30))
                                      for i in range(N)],
    }
    for name, s in variants.items():
        (dest / name).write_bytes(caf_bytes(s))

    # 5. Same digital silence as WAV in case CAF handling is the problem.
    with wave.open(str(dest / "silence.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"\x00\x00" * N)

    for p in sorted(dest.iterdir()):
        print(f"{p.name:28s} {p.stat().st_size:>9d} bytes")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "WakeLock/Sounds")

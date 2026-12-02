#!/usr/bin/env python3
"""Generate silence.caf, the only alarm sound WakeLock ships.

16-bit little-endian linear PCM, mono, 44.1 kHz, 29 s of digital silence (system sounds are
expected to stay under 30 s). Device-verified: silent, haptics only. Run:
    python3 scripts/make_sounds.py WakeLock/Sounds
"""
import struct
import sys
from pathlib import Path

RATE = 44100
SECONDS = 29
N = RATE * SECONDS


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


def main(dest):
    dest = Path(dest)
    dest.mkdir(parents=True, exist_ok=True)
    path = dest / "silence.caf"
    path.write_bytes(caf_bytes([0] * N))
    print(f"{path.name:28s} {path.stat().st_size:>9d} bytes")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "WakeLock/Sounds")

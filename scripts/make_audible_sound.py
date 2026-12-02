#!/usr/bin/env python3
"""Generate WakeLock's ONE audible alarm sound (used only by Audible / Escalation commitments).

A firm but not harsh three-pip pattern (880 Hz + 1320 Hz), repeated, -12 dBFS peak, 4.8 s
(alarms are 5 s apart and AlarmKit custom sounds don't loop). This is deliberately NOT the
system default sound. Run:  python3 scripts/make_audible_sound.py WakeLock/Sounds
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from make_sounds import caf_bytes, RATE, FULL, db  # noqa: E402

def main(dest):
    n = int(RATE * 4.8)
    out = [0] * n
    amp = FULL * db(-12)
    for group in (0.0, 1.6, 3.2):               # three groups of three pips
        for k in range(3):
            t0 = group + k * 0.22
            for i in range(int(t0 * RATE), min(n, int((t0 + 0.14) * RATE))):
                t = i / RATE - t0
                env = min(1.0, t / 0.01, (0.14 - t) / 0.02)   # 10 ms attack, 20 ms release
                v = 0.6 * math.sin(2 * math.pi * 880 * t) + 0.4 * math.sin(2 * math.pi * 1320 * t)
                out[i] = int(v * amp * env)
    Path(dest).mkdir(parents=True, exist_ok=True)
    (Path(dest) / "alert_audible.caf").write_bytes(caf_bytes(out))

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "WakeLock/Sounds")

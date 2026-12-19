#!/usr/bin/env python3
"""Prints the default microphone's level as 0..1, about 25 lines a second, until stopped.

Used by the notch's dictation visual (island/DictationState.qml) while Handy is recording.
Reads a separate capture stream with parec, so it never touches Handy's own."""
import math, signal, struct, subprocess, sys

proc = subprocess.Popen(
    ["parec", "--format=s16le", "--rate=16000", "--channels=1", "--latency-msec=40"],
    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)

def stop(*_):
    proc.terminate()
    sys.exit(0)

signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

CHUNK = 1280   # 40 ms of 16 kHz mono s16
while True:
    data = proc.stdout.read(CHUNK)
    if not data or len(data) < 2:
        break
    n = len(data) // 2
    samples = struct.unpack("<%dh" % n, data[:n * 2])
    rms = math.sqrt(sum(s * s for s in samples) / n) / 32768.0
    db = 20 * math.log10(rms + 1e-6)
    level = max(0.0, min(1.0, (db + 58) / 40))   # -58 dB (silence) .. -18 dB (loud) -> 0..1
    print("%.3f" % level, flush=True)
proc.terminate()

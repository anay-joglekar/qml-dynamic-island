#!/usr/bin/env python3
"""Prints the level of six frequency bands (0..1, space separated) of the audio that is playing,
about 20 lines a second, until stopped.

Used by the media visualiser (bar/MediaState.qml) while a track plays and the player or the
new-track signal is on screen.

    sink-level.py [KEY ...]

With keys (the shown player's names: its identity, desktop entry, app key) it listens to that player's
own audio stream(s) only, so the bars follow the player on screen and not whatever else is making
sound. Streams are matched by application name, binary, icon or node name against the keys and looked
at again every second and a half (tracks and tabs come and go). Several matching streams (a browser's
tabs) are mixed. A player with no live stream (paused, a site that says "playing" but makes no sound, a
remote player on a phone) gets silence: the bars rest, and never show another app's audio. Without
keys it listens to the whole default output.

Reads PipeWire / PulseAudio monitors with parec: what is being played, never the microphone. Nothing is
stored."""
import ctypes, json, math, re, signal, subprocess, sys, threading, time
import numpy as np

RATE = 16000
CHUNK = 800                                  # 50 ms of 16 kHz mono s16
TICK = CHUNK / RATE


def norm(s):
    return re.sub(r"[^a-z0-9]", "", str(s).lower())


KEYS = [k for k in (norm(a) for a in sys.argv[1:]) if len(k) >= 3]
libc = ctypes.CDLL("libc.so.6")


def die_with_parent():
    libc.prctl(1, signal.SIGTERM)            # PR_SET_PDEATHSIG: parec ends with this script, even if it is killed


class Source:
    """One parec: a single stream (`--monitor-stream`) or the default output's monitor."""
    def __init__(self, stream):
        self.stream = stream
        target = ["-d", "@DEFAULT_MONITOR@"] if stream is None else ["--monitor-stream=%d" % stream]
        self.proc = subprocess.Popen(
            ["parec"] + target + ["--format=s16le", "--rate=%d" % RATE, "--channels=1", "--latency-msec=40"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, preexec_fn=die_with_parent)
        self.latest = None
        self.at = 0.0
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        while True:
            data = self.proc.stdout.read(CHUNK * 2)
            if not data or len(data) < CHUNK * 2:
                return
            self.latest, self.at = data, time.monotonic()

    def samples(self):
        if self.latest is None or time.monotonic() - self.at > 0.25:
            return None                      # nothing recent: ended, or a paused stream sends nothing
        return np.frombuffer(self.latest, dtype=np.int16).astype(np.float32) / 32768.0

    def stop(self):
        self.proc.terminate()
        try:
            self.proc.wait(timeout=1)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()
        self.proc.stdout.close()


def wanted():
    """What to listen to: a list of stream indexes (maybe empty: the player has no live stream), or None for the whole output
    (no keys). Returns False when the stream list could not be read (keep what is running)."""
    if not KEYS:
        return None
    try:
        items = json.loads(subprocess.run(["pactl", "--format=json", "list", "sink-inputs"],
                                          capture_output=True, timeout=3).stdout)
    except Exception:
        return False
    live = []
    for s in items:
        if s.get("corked"):
            continue
        p = s.get("properties", {})
        names = [norm(p.get(k, "")) for k in ("application.name", "application.process.binary", "application.icon_name", "node.name")]
        if any(n and (k in n or n in k) for k in KEYS for n in names):
            live.append(s["index"])
    return live


sources = {}


def stop(*_):
    for s in sources.values():
        s.stop()
    sys.exit(0)


signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)


def sync_sources():
    want = wanted()
    if want is False:
        return
    keys = {None} if want is None else set(want)
    for k in list(sources):
        if k not in keys:
            sources.pop(k).stop()
    for k in keys:
        if k not in sources:
            sources[k] = Source(k)


edges = [60, 160, 400, 1000, 2500, 5000, 7800]      # six log-spaced bands
freqs = np.fft.rfftfreq(CHUNK, 1.0 / RATE)
idx = [np.where((freqs >= edges[i]) & (freqs < edges[i + 1]))[0] for i in range(6)]
window = np.hanning(CHUNK)
ref = -50.0                                          # loudest band recently, dB: the bars are relative to it
floor_db = -90.0                                     # below this the output is silent

next_sync = 0.0
next_tick = time.monotonic()
while True:
    now = time.monotonic()
    if now >= next_sync:
        sync_sources()
        next_sync = now + 1.5
    next_tick += TICK
    time.sleep(max(0.0, next_tick - time.monotonic()))
    if next_tick < time.monotonic() - 0.5:
        next_tick = time.monotonic()                 # fell far behind (suspended): do not burst
    mix = None
    for s in list(sources.values()):
        x = s.samples()
        if x is not None:
            mix = x if mix is None else mix + x
    if mix is None:
        print("0 0 0 0 0 0", flush=True)
        continue
    mix = np.clip(mix, -1.0, 1.0)
    spec = np.abs(np.fft.rfft(mix * window)) / CHUNK
    db = np.array([20 * math.log10(float(np.sqrt(np.mean(spec[i] ** 2))) + 1e-9) if len(i) else floor_db for i in idx])
    peak = float(db.max())
    if peak < -75:                                   # silence
        print("0 0 0 0 0 0", flush=True)
        continue
    ref = max(peak, ref - 0.4)                       # follow the loud parts, fall back slowly
    lv = np.clip((db - (ref - 34)) / 34, 0, 1)
    print(" ".join("%.2f" % v for v in lv), flush=True)

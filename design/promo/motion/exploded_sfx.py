"""Tiếng động cho video (chồng lên bài hát): gió vút khi lao vào notch và khi quẹt cảnh, tiếng tách khi bấm Allow.
Mốc thời gian tính theo nhịp 134,83 BPM (The Last Point) của GuideCut.tsx. Chạy: python3 motion/guide_sfx.py out.wav"""
import array, math, random, sys, wave

RATE = 48000
DUR = 8.4
N = int(DUR * RATE)
L = [0.0] * N; R = [0.0] * N
rng = random.Random(7)
BAR = 4 * 60 / 134.83   # giây

def add(t, xs, g, pan=0.0):
    i0 = int(t * RATE)
    for j, x in enumerate(xs):
        i = i0 + j
        if 0 <= i < N:
            L[i] += x * g * (1 - pan) ; R[i] += x * g * (1 + pan)

def whoosh(t, dur, g, sweep=1.0):
    """nhiễu lọc, tần số lọc mở dần rồi đóng: tiếng gió vút"""
    n = int(dur * RATE); y = 0.0; out = []
    for i in range(n):
        u = i / n
        a = 0.02 + 0.25 * sweep * math.sin(math.pi * u) ** 2
        y += a * (rng.uniform(-1, 1) - y)
        out.append(y * math.sin(math.pi * u) ** 1.5)
    add(t, out, g)

def click(t, g):
    n = int(0.03 * RATE)
    add(t, [rng.uniform(-1, 1) * math.exp(-i / (0.004 * RATE)) for i in range(n)], g)
    n = int(0.08 * RATE)
    add(t, [math.sin(2 * math.pi * 2200 * i / RATE) * math.exp(-i / (0.012 * RATE)) for i in range(n)], g * 0.5)

BEAT = BAR / 4
whoosh(BAR - 0.05, 0.7, 0.7)                 # xoay chéo, tách lớp
click(2 * BAR + (38.75 - 38.3) / 0.5, 0.9)  # bấm Allow
whoosh(3 * BAR - 0.25, 0.5, 0.6, 0.6)        # sập lại
click(3 * BAR + 2 * BEAT + 0.38, 0.5)        # đóng vào notch
peak = max(max(abs(x) for x in L), max(abs(x) for x in R)) or 1
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
    buf = array.array('h', [0]) * (2 * N)
    for i in range(N):
        buf[2 * i] = int(30000 * L[i] / peak); buf[2 * i + 1] = int(30000 * R[i] / peak)
    w.writeframes(buf.tobytes())

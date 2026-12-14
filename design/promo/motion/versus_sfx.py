"""Tiếng động cho clip thử "notch thường vs Roost" (chồng lên bài hát): gió vút khi lao vào notch và khi quẹt cảnh, tiếng tách khi bấm Allow.
Mốc thời gian tính theo nhịp 134,83 BPM (The Last Point) của GuideCut.tsx. Chạy: python3 motion/guide_sfx.py out.wav"""
import array, math, random, sys, wave

RATE = 48000
DUR = 11.4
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
F = 1 / 30
HIT = 12 * F

def thud(t, g):
    """tiếng cộc khi đồ đập vào notch thường: sin trầm tụt tần số, tắt nhanh"""
    n = int(0.22 * RATE); ph = 0.0; out = []
    for i in range(n):
        fr = 150 - 80 * i / n; ph += 2 * math.pi * fr / RATE
        out.append(math.sin(ph) * math.exp(-i / (0.05 * RATE)))
    add(t, out, g)
    click(t, g * 0.25)

def pop(t, g):
    """tiếng bụp nhẹ khi đồ hiện ra"""
    n = int(0.09 * RATE); ph = 0.0; out = []
    for i in range(n):
        fr = 500 + 700 * i / n; ph += 2 * math.pi * fr / RATE
        out.append(math.sin(ph) * math.exp(-i / (0.025 * RATE)))
    add(t, out, g)

# (lúc hiện, ném trái, ném phải, mở bảng, đóng bảng), giây
for show, left, right, op, shut in [
    (BAR + 4 * F, BAR + 1.5 * BEAT, 2 * BAR - HIT - 2 * F, 2 * BAR, 4 * BAR - 14 * F),
    (4 * BAR + 4 * F, 4 * BAR + 1.5 * BEAT, 4 * BAR + 4 * BEAT - HIT - 2 * F, 4 * BAR + 4 * BEAT, 6 * BAR - 14 * F)]:
    pop(show, 0.35); pop(show + 3 * F, 0.3)
    whoosh(left, 0.32, 0.3, 0.8); thud(left + HIT, 0.9)
    whoosh(right, 0.32, 0.3, 0.8); click(right + HIT + 2 * F, 0.45)
    whoosh(op - 0.06, 0.4, 0.5)
    click(shut + 0.38, 0.4)
peak = max(max(abs(x) for x in L), max(abs(x) for x in R)) or 1
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
    buf = array.array('h', [0]) * (2 * N)
    for i in range(N):
        buf[2 * i] = int(30000 * L[i] / peak); buf[2 * i + 1] = int(30000 * R[i] / peak)
    w.writeframes(buf.tobytes())

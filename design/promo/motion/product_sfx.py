"""Tiếng động cho video ra mắt sản phẩm (Product.tsx) (chồng lên bài hát): gió vút khi lao vào notch và khi quẹt cảnh, tiếng tách khi bấm Allow.
Mốc thời gian tính theo nhịp 134,83 BPM (The Last Point) của GuideCut.tsx. Chạy: python3 motion/guide_sfx.py out.wav"""
import array, math, random, sys, wave

RATE = 48000
DUR = 68.2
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

def tick(t, g):
    n = int(0.012 * RATE)
    add(t, [rng.uniform(-1, 1) * math.exp(-i / (0.0015 * RATE)) for i in range(n)], g)

def opn(t): whoosh(t - 0.08, 0.42, 0.5)
def shut(t): click(t + 0.38, 0.38)

# mở đầu: mười hai icon chạm notch (đơn vị thời gian của Intro: 60 đơn vị một ô nhịp)
for i in range(12):
    click((84 + i * 3.2) * BAR / 60, 0.22)
whoosh(62 * BAR / 60, 1.2, 0.35, 0.7)
S = lambda b: b * BAR
# nhạc (ô 2)
t0 = S(2); opn(t0); whoosh(t0 + BAR - 0.2, 0.5, 0.3, 0.6); shut(t0 + 2 * BAR - 12 * F)
# tệp (ô 4)
t0 = S(4)
for i in range(3): pop(t0 + i * 2 * F, 0.28)
for h in (2, 2.5, 3):
    whoosh(t0 + h * BEAT - HIT, 0.32, 0.25, 0.8); click(t0 + h * BEAT + 2 * F, 0.45)
opn(t0 + 4 * BEAT); whoosh(t0 + 5.5 * BEAT, 0.35, 0.3); click(t0 + 5.5 * BEAT + 0.4, 0.3); shut(t0 + 2 * BAR - 12 * F)
# giao diện (ô 6)
t0 = S(6); opn(t0)
for h in (2, 3.5, 5):
    whoosh(t0 + h * BEAT - 0.05, 0.22, 0.25, 0.7); click(t0 + h * BEAT + 0.16, 0.4)
shut(t0 + 2 * BAR - 12 * F)
# script (ô 8): gõ phím, Enter, thẻ thả xuống
t0 = S(8)
for j in range(42):
    tick(t0 + 3 * F + j * (BAR - 11 * F) / 42 + rng.uniform(-0.01, 0.01), 0.35)
click(t0 + BAR - 2 * F, 0.7); opn(t0 + BAR); shut(t0 + 2 * BAR - 12 * F)
# máy (ô 10)
t0 = S(10); opn(t0); whoosh(t0 + 2 * BEAT, 0.45, 0.35)
for i in range(6): pop(t0 + 2 * BEAT + i * 2 * F, 0.18)
whoosh(t0 + 2 * BAR - 22 * F, 0.45, 0.35); shut(t0 + 2 * BAR - 12 * F)
# duyệt quyền (ô 12, ba ô)
t0 = S(12); opn(t0); whoosh(t0 + BAR - 0.05, 0.7, 0.6); click(t0 + 1.5 * BAR + 27 * F, 0.9)
whoosh(t0 + 3 * BAR - 3 * BEAT, 0.45, 0.45); shut(t0 + 3 * BAR - 1.5 * BEAT)
# hạn mức (ô 15)
t0 = S(15); opn(t0); pop(t0 + 2 * BEAT, 0.35); pop(t0 + 2 * BEAT + 3 * F, 0.3)
whoosh(t0 + 2 * BAR - 22 * F, 0.45, 0.3); shut(t0 + 2 * BAR - 12 * F)
# mèo (ô 17)
t0 = S(17)
for i in range(3): pop(t0 + (4 + i * 4) * F, 0.35)
for i in range(3): click(t0 + 2 * BAR - 20 * F + (i * 2 + 10) * F, 0.3)
# lưới (ô 19, bảy ô): ô hiện nhẹ, rồi bị nuốt
t0 = S(19)
for i in range(9): pop(t0 + i * BEAT * 0.75, 0.18)
for i in range(9):
    whoosh(t0 + 5.5 * BAR + i * BEAT / 2, 0.4, 0.14, 0.7); click(t0 + 5.5 * BAR + i * BEAT / 2 + 14 * F, 0.25)
# cắt nhanh (ô 26, sáu ô)
t0 = S(26)
for i in range(16):
    t = t0 + (i * 2 * BEAT if i < 8 else 4 * BAR + (i - 8) * BEAT)
    click(t, 0.32 if i < 8 else 0.28); whoosh(t - 0.05, 0.16, 0.12, 0.6)
# tháp (ô 32)
t0 = S(32); whoosh(t0 - 0.12, 0.35, 0.45)
for i in range(8): click(t0 + 20 * F + i * BEAT / 3 + 0.12, 0.3)
whoosh(t0 + 2 * BAR - 3 * BEAT, 0.5, 0.55)
# drop 2: biểu tượng Roost
whoosh(S(34) - 0.6, 0.8, 0.9); click(S(34) + 0.05, 0.7)
peak = max(max(abs(x) for x in L), max(abs(x) for x in R)) or 1
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
    buf = array.array('h', [0]) * (2 * N)
    for i in range(N):
        buf[2 * i] = int(30000 * L[i] / peak); buf[2 * i + 1] = int(30000 * R[i] / peak)
    w.writeframes(buf.tobytes())

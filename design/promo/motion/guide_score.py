"""Nhạc nền tự tổng hợp cho GuideCut: 120 BPM, 24 ô nhịp (48 s), êm kiểu điện ảnh: pad, piano điện, kick trầm thưa, không clap / hat.
python3 motion/guide_score.py public/guide-score.wav  (rồi ffmpeg đổi sang m4a)"""
import array, math, random, sys, wave

RATE = 44100
BPM = 120
BEAT = 60 / BPM
BAR = 4 * BEAT
BARS = 24
N = round(BARS * BAR * RATE)
L = array.array('f', [0.0]) * N
R = array.array('f', [0.0]) * N
rng = random.Random(7)
TAU = math.tau

def hz(m): return 440 * 2 ** ((m - 69) / 12)

def add(start, samples, gain=1.0, pan=0.0):
    i0 = round(start * RATE)
    lg, rg = gain * math.sqrt((1 - pan) / 2), gain * math.sqrt((1 + pan) / 2)
    for i, v in enumerate(samples):
        j = i0 + i
        if j >= N: break
        L[j] += v * lg; R[j] += v * rg

def kick(t, g=1.0):
    n = round(0.35 * RATE)
    add(t, [math.sin(TAU * (50 * (i / RATE) + 3.2 * (1 - math.exp(-30 * i / RATE)))) * math.exp(-i / RATE * 9) for i in range(n)], 0.9 * g)

def noise_hit(t, dur, decay, g, pan=0.0, hp=True):
    n = round(dur * RATE); prev = 0.0; out = []
    for i in range(n):
        x = rng.uniform(-1, 1); v = x - prev if hp else x; prev = x
        out.append(v * math.exp(-i / RATE * decay))
    add(t, out, g, pan)

def clap(t):
    for k, d in enumerate((0, 0.011, 0.022)): noise_hit(t + d, 0.18, 28 if k == 2 else 90, 0.22)

def hat(t, g=0.07, pan=0.25): noise_hit(t, 0.05, 120, g, pan)

def tone(t, dur, m, g, kind='pluck', pan=0.0, cutoff=1.0):
    f = hz(m); n = round(dur * RATE); out = []; y = 0.0
    a = min(1.0, cutoff)
    for i in range(n):
        u = i / RATE; p = TAU * f * u
        if kind == 'pluck':
            v = (math.sin(p) + 0.35 * math.sin(2 * p) + 0.12 * math.sin(3 * p)) * math.exp(-u * 7)
        elif kind == 'bass':
            v = (math.sin(p) + 0.25 * math.sin(2 * p)) * min(1, u / 0.005) * math.exp(-u * 3.5)
        elif kind == 'pad':
            v = (math.sin(p) + 0.5 * math.sin(p * 1.003) + 0.3 * math.sin(2 * p * 0.998)) * min(1, u / 0.4, (dur - u) / 0.5)
        else:
            v = math.sin(p) * math.exp(-u * 3)
        y += a * (v - y)
        out.append(y * min(1, (dur - u) / 0.01))
    add(t, out, g, pan)

def riser(t, dur, g):
    n = round(dur * RATE); out = []; prev = 0.0
    for i in range(n):
        u = i / n; x = rng.uniform(-1, 1); v = x - prev * (1 - u); prev = x
        out.append(v * u ** 2)
    add(t, out, g)

def impact(t):
    kick(t, 1.4)
    tone(t, 2.5, 33, 0.5, 'sub')
    n = round(2.5 * RATE); out = []
    for i in range(n): out.append(rng.uniform(-1, 1) * math.exp(-i / RATE * 2.2))
    add(t, out, 0.12)

def keys(t, dur, m, g, pan=0.0):
    """Piano điện: sin + bội âm nhẹ, tấn công mềm, tắt dần."""
    f = hz(m); n = round(dur * RATE); out = []
    for i in range(n):
        u = i / RATE; p = TAU * f * u
        v = (math.sin(p) + 0.18 * math.sin(2 * p) + 0.05 * math.sin(3 * p)) * min(1, u / 0.012) * math.exp(-u * 1.6) * min(1, (dur - u) / 0.05)
        out.append(v)
    add(t, out, g, pan)

def soft_kick(t, g=0.55):
    n = round(0.5 * RATE)
    add(t, [math.sin(TAU * (45 * (i / RATE) + 1.6 * (1 - math.exp(-22 * i / RATE)))) * math.exp(-i / RATE * 6) for i in range(n)], g)

def swell(t, dur, g):
    """Gió thổi lên rồi tắt: nhiễu lọc thấp, mềm hơn riser."""
    n = round(dur * RATE); out = []; y = 0.0
    for i in range(n):
        u = i / n; y += 0.04 * (rng.uniform(-1, 1) - y)
        out.append(y * math.sin(math.pi * u) ** 2)
    add(t, out, g)

# F C Am G (Fa trưởng, sáng và êm)
PROG = [(41, (57, 60, 64, 65)), (48, (55, 60, 64, 67)), (45, (57, 60, 64, 69)), (43, (55, 59, 62, 67))]
DROP, END = 2, 21   # nhịp vào phần chính, nhịp vào CTA

for bar in range(BARS):
    t0 = bar * BAR
    root, chord = PROG[bar % 4]
    if bar < END:
        for m in chord[:3]: tone(t0, BAR + 0.6, m, 0.045, 'pad', pan=(m % 3 - 1) * 0.5, cutoff=0.06 if bar < DROP else 0.1)
        # piano: hợp âm nửa nhịp, nốt cao nhẹ ở phách 3
        keys(t0, BAR * 0.9, chord[0], 0.07, -0.2); keys(t0, BAR * 0.9, chord[2], 0.06, 0.2)
        keys(t0 + 2 * BEAT, BAR * 0.45, chord[3] + 12, 0.05, 0.3)
    if DROP <= bar < END:
        tone(t0, BAR, root - 12, 0.12, 'pad', cutoff=0.05)          # bass dài, không giật
        soft_kick(t0, .44)
        if bar in (6, 12, 15, 19): soft_kick(t0 + 2 * BEAT, .29)
        for s8 in range(8):                                          # arp 8 nốt rất nhẹ
            arp = [chord[0], chord[2], chord[1] + 12, chord[3]]
            tone(t0 + s8 * BEAT / 2, 0.5, arp[s8 % 4] + 12, 0.025, 'pluck', pan=0.4 if s8 % 2 else -0.4, cutoff=0.18)
    if bar == DROP - 1: swell(t0 + BEAT, 3 * BEAT, 0.25)
    if bar == END:
        soft_kick(t0, 0.8)
        for m in (53, 57, 60, 64, 69): tone(t0, 3 * BAR, m, 0.05, 'pad', cutoff=0.08)
        keys(t0, 3 * BAR, 65, 0.07); keys(t0 + BEAT, 3 * BAR, 72, 0.05)

# Mở đầu: gió cuốn các icon vào notch, mỗi icon chạm notch là một nốt nhỏ đi lên.
swell(1.55,1.6,.22)
for i,pitch in enumerate((72,74,76,79,81,84,86,88,91,93,96,98)):
    keys(2.47+i*.0867,.35,pitch,.03,-.5+i*.09)
# Gió vút khi máy quay lao vào notch (3,3 s) và ba cú quẹt ngang (20, 24, 32 s).
swell(3.2, .9, .32)
for t in (19.55, 23.55, 31.55):
    swell(t, .6, .22)
# Nhạc lùi quanh cú bấm Allow (6,73 s) để nghe tiếng tách.
for center in (6.73,):
    for i in range(round((center-.26)*RATE), round((center+.20)*RATE)):
        u = (i/RATE - center)/(.26 if i/RATE<center else .20)
        gain = .3 + .7*min(1,abs(u))**1.5
        L[i] *= gain
        R[i] *= gain
noise_hit(6.73, 0.03, 260, 0.12)
keys(6.73, 0.8, 88, 0.06)
# Test qua.
keys(18.6, 1.2, 84, 0.07); keys(18.7, 1.2, 91, 0.05)
# Ba tên giao diện lăn qua.
for t,n in [(38.0,72),(39.33,76),(40.67,79)]:
    keys(t,.33,n,.05)
for i in range(N-RATE,N):
    L[i] *= (N-i)/RATE
    R[i] *= (N-i)/RATE

peak = max(max(abs(x) for x in L), max(abs(x) for x in R)) or 1
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
    buf = array.array('h', [0]) * (2 * N)
    for i in range(N):
        buf[2 * i] = int(32000 * L[i] / peak); buf[2 * i + 1] = int(32000 * R[i] / peak)
    w.writeframes(buf.tobytes())

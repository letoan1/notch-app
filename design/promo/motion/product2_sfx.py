"""Tiếng động cho bản ra mắt thứ hai (Product.tsx + Scenes2.tsx) (chồng lên bài hát): gió vút khi lao vào notch và khi quẹt cảnh, tiếng tách khi bấm Allow.
Mốc thời gian tính theo phách của bài Stylish Funk (100 BPM, src/Product.tsx). Chạy: python3 motion/product2_sfx.py out.wav"""
import array, math, random, sys, wave

RATE = 48000
DUR = 62.8
N = int(DUR * RATE)
L = [0.0] * N; R = [0.0] * N
rng = random.Random(7)
BAR = 4 * 60 / 100   # giây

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


def chime(t, g, notes=(880, 1320)):
    """hai nốt sáng ngắn: Face ID nhận ra"""
    for j, f0 in enumerate(notes):
        n = int(0.5 * RATE)
        add(t + j * 0.07, [(math.sin(2 * math.pi * f0 * i / RATE) + 0.3 * math.sin(4 * math.pi * f0 * i / RATE)) * math.exp(-i / (0.12 * RATE)) for i in range(n)], g)

B = lambda b: b * BEAT   # phách tính từ đầu video
E6 = 6 * BEAT
# mở đầu: mười hai icon chạm notch (Intro tính 60 đơn vị một ô nhịp)
for i in range(12):
    click((84 + i * 3.2) * BAR / 60, 0.22)
whoosh(62 * BAR / 60, 1.4, 0.35, 0.7)
# nhạc (phách 8): notch mở đúng drop, thẻ bước ra ở phách sau, về
t0 = B(8); opn(t0); whoosh(t0 + BEAT - 0.05, 0.55, 0.32, 0.6); whoosh(t0 + E6 - 26 * F, 0.45, 0.28); shut(t0 + E6 - 10 * F)
# tệp (phách 14)
t0 = B(14)
for i in range(3): pop(t0 + i * 2 * F, 0.28)
for h in (1.5, 2, 2.5):
    whoosh(t0 + h * BEAT - HIT, 0.32, 0.25, 0.8); click(t0 + h * BEAT + 2 * F, 0.45)
opn(t0 + 3 * BEAT); whoosh(t0 + 4 * BEAT, 0.35, 0.3); click(t0 + 4 * BEAT + 0.4, 0.3); shut(t0 + E6 - 12 * F)
# TeamLink (phách 20): bong bóng bay vào, notch mở, tin mới, gõ trả lời, gửi
t0 = B(20); hit = BEAT
pop(t0 + 0.02, 0.3); whoosh(t0 + hit - HIT, 0.32, 0.25, 0.8); click(t0 + hit + 2 * F, 0.45); opn(t0 + hit + 3 * F)
pop(t0 + 2 * BEAT, 0.3)
for j in range(14): tick(t0 + 2.7 * BEAT + j * (1.05 * BEAT / 14) + rng.uniform(-0.008, 0.008), 0.32)
whoosh(t0 + 4 * BEAT - 0.05, 0.25, 0.25, 0.7); pop(t0 + 4 * BEAT, 0.32); shut(t0 + E6 - 12 * F)
# giao diện (phách 26): thẻ lật trên nửa phách
t0 = B(26); opn(t0)
for h in (1.5, 2.5, 3.5):
    whoosh(t0 + h * BEAT - 0.05, 0.22, 0.25, 0.7); click(t0 + h * BEAT + 0.12, 0.4)
shut(t0 + E6 - 12 * F)
# script (phách 32): 42 phím, Enter đúng phách 3
t0 = B(32); enter = 3 * BEAT
for j in range(42):
    tick(t0 + 3 * F + j * (enter - 11 * F) / 42 + rng.uniform(-0.008, 0.008), 0.35)
click(t0 + enter - 2 * F, 0.7); opn(t0 + enter); shut(t0 + E6 - 12 * F)
# máy (phách 38)
t0 = B(38); lift = 1.5 * BEAT
opn(t0); whoosh(t0 + lift - 0.05, 0.45, 0.35)
for i in range(6): pop(t0 + lift + i * 2 * F, 0.18)
whoosh(t0 + E6 - 22 * F, 0.45, 0.35); shut(t0 + E6 - 12 * F)
# duyệt quyền (phách 44, mười hai phách): tách lớp ở phách 3, ba nhãn ở phách 4,5 / 5,5 / 6,5, bấm Allow ở phách 7, gộp lại, đóng
t0 = B(44); E = 12 * BEAT
opn(t0); whoosh(t0 + 3 * BEAT - 0.05, 0.7, 0.6); click(t0 + 5.5 * BEAT + 27 * F, 0.9)
for j in range(3): pop(t0 + (4.5 + j) * BEAT, 0.22)
whoosh(t0 + E - 3 * BEAT, 0.45, 0.45); shut(t0 + E - 1.5 * BEAT)
# hạn mức (phách 56): vòng bay ra ở phách 1, số chạy, về notch
t0 = B(56); r0 = BEAT
opn(t0); whoosh(t0 + r0 - 0.05, 0.4, 0.35); pop(t0 + r0, 0.35); pop(t0 + r0 + 3 * F, 0.3); shut(t0 + r0 + 4 * F - 0.3)
for j in range(12): tick(t0 + r0 + 6 * F + j * (26 * F / 12) * (1 + j / 14), 0.22)
whoosh(t0 + E6 - 22 * F, 0.45, 0.3); click(t0 + E6 - 12 * F, 0.3); click(t0 + E6 - 10 * F, 0.25)
# mèo (phách 62): chuột lượn, rồi từng phím mèo gõ (cat_render: khung 60 fps, bắt đầu 126, mỗi phím 4,5 = một nốt móc ba)
t0 = B(62); pop(t0 + 0.05, 0.25); whoosh(t0 + 0.2, 1.4, 0.12, 0.5)
for j in range(20): click(t0 + (126 + j * 4.5) / 60, 0.2 + rng.uniform(0, 0.08))
# mở khoá (phách 68): chùm chấm phóng ra từ notch thành khuôn mặt, quét, nhận ra ở phách 2 (chấm xanh),
# chấm chảy xuống ô mật khẩu theo nốt móc ba từ phách 3, mở khoá ở phách 4 (màn hình khoá cuộn lên chui vào notch), chào
t0 = B(68); whoosh(t0, 0.35, 0.18, 0.5); whoosh(t0 + 6 * F, 0.9, 0.24, 1.4)
for j in range(16): tick(t0 + (6 + j * 1.3) * F, 0.06 + 0.04 * rng.random())
whoosh(t0 + 22 * F, 0.5, 0.14, 1.2); chime(t0 + 2 * BEAT, 0.32)
whoosh(t0 + 2.4 * BEAT, 0.6, 0.12, 0.5)
for j in range(8): pop(t0 + 3 * BEAT + j * BEAT / 8, 0.16); tick(t0 + 3 * BEAT + j * BEAT / 8, 0.24)
whoosh(t0 + 4 * BEAT - 0.02, 0.5, 0.32, 0.5); click(t0 + 4 * BEAT + 13 * F, 0.42); chime(t0 + 4 * BEAT + 14 * F, 0.16, (660, 990))
whoosh(t0 + 4 * BEAT + 12 * F, 0.4, 0.16, 0.6); whoosh(t0 + E6 - 13 * F, 0.4, 0.2)
# tính năng đổ ra (phách 74, tám phách): 26 chip theo nốt móc ba, chạm đáy tiếng tách nhỏ
t0 = B(74)
for i in range(26):
    tl = t0 + BEAT / 2 + i * BEAT / 8
    pop(tl, 0.13); click(tl + 9.5 * F, 0.1)
whoosh(t0 + 8 * BEAT - 11 * F, 0.45, 0.4, 0.8)
# tổng kết (phách 82, 12 phách): bức tường nổ ra từ notch (gió lớn, tiếng bật, lách tách khi các ô chạm chỗ);
# chữ ở phách 5, 6, 7; phách 9,3 chữ rút về notch; từ phách 9,4 các hàng trôi nhanh dần rồi bị hút vào notch
t0 = B(82)
whoosh(t0, 0.7, 0.5, 1.3); pop(t0 + 2 * F, 0.36); thud(t0 + 2 * F, 0.22)
for j in range(14): tick(t0 + (12 + j * 1.6) * F, 0.1 + 0.03 * (j % 3))
for j in range(3): pop(t0 + (5 + j) * BEAT, 0.42); click(t0 + (5 + j) * BEAT, 0.3)
whoosh(t0 + 9.3 * BEAT, 0.35, 0.2, 0.9)
whoosh(t0 + 9.2 * BEAT, 1.5, 0.45, 0.85)
for j in range(16): click(t0 + 9.4 * BEAT + (14 + j * 2.4) * F, 0.12)
# kết (phách 94, đúng hợp âm cuối): biểu tượng rơi ra, sóng sáng, 26 icon bắn khỏi notch cùng lúc rồi xoáy chậm dần thành hai vòng, gõ địa chỉ
t0 = B(94)
whoosh(t0 - 0.4, 0.6, 0.6); click(t0 + 0.05, 0.55); chime(t0 + 0.08, 0.12, (1320, 1760))
for j in range(26): pop(t0 + (2 + j * 0.35) * F, 0.05 + 0.03 * rng.random())
whoosh(t0 + 2 * F, 1.6, 0.32, 1.3); whoosh(t0 + 14 * F, 1.2, 0.12, 0.6)
pop(t0 + 3.6 * BEAT, 0.3)
for j in range(13): tick(t0 + 3.6 * BEAT + (4 + j * 14 / 13) * F, 0.28)
peak = max(max(abs(x) for x in L), max(abs(x) for x in R)) or 1
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
    buf = array.array('h', [0]) * (2 * N)
    for i in range(N):
        buf[2 * i] = int(30000 * L[i] / peak); buf[2 * i + 1] = int(30000 * R[i] / peak)
    w.writeframes(buf.tobytes())

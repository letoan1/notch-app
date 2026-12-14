"""Render the original 14.4 s stereo cue and the spot effects for SignalFilm."""
import array
import math
import random
import sys
import wave

rate = 44100
count = round(14.4 * rate)
left, right = [array.array('f', [0]) * count for _ in range(2)]
rng = random.Random(1084)
tau = math.tau

def note(start, duration, midi, gain, sound, pan=0):
    hz = 440 * 2**((midi - 69) / 12)
    first = round(start * rate)
    previous = 0
    lp = math.sqrt((1-pan)/2)
    rp = math.sqrt((1+pan)/2)
    for i in range(min(round(duration * rate), count-first)):
        u = i/rate
        p = tau*hz*u
        env = min(1, u/.003, (duration-u)/.012)
        if sound == 'kick':
            v = math.sin(tau*(48*u+2.5*(1-math.exp(-35*u))))*math.exp(-u*16)
        elif sound == 'sub':
            v = (math.sin(p)+.18*math.sin(2*p))*math.exp(-u*3)
        elif sound in ('tick','air','snap'):
            v0 = rng.uniform(-1,1)
            noise = v0-previous
            previous = v0
            if sound=='air':
                v = noise*(u/duration)**2*math.sin(math.pi*u/duration)
            elif sound=='tick':
                v = noise*math.exp(-u*100)
            else:
                v = (noise*.7+math.sin(2.6*p)*.44)*math.exp(-u*42)
        elif sound == 'glass':
            v = (math.sin(p)+.24*math.sin(2.71*p)*math.exp(-u*12)+.19*math.sin(4.01*p))*math.exp(-u*6)
        else:
            v = (math.sin(p+.68*math.sin(2*p)*math.exp(-u*8))+.18*math.sin(2.006*p))*math.exp(-u*3.3)
        left[first+i] += gain*lp*env*v
        right[first+i] += gain*rp*env*v

for b in range(25):
    t = .48*b
    root = (50,46,53,48)[(b//6)%4]
    if 4.23 < t < 4.95: continue
    if b%4 in (0,2):
        note(t,.24,0,.56,'kick')
        note(t+.012,.42,root-12,.43,'sub')
    if b%4 in (1,3): note(t+.005,.15,69,.21,'snap',-.13)
    note(t+.24,.065,0,.095,'tick',.33)
    if b%4 in (0,3):
        for j,interval in enumerate([0,7,12,16]):
            note(t+.048+j*.017,.85,root+interval,.109,'chime',(j-1.5)*.33)
    if b%4==2:
        note(t+.36,.24,root-5,.19,'sub')
for start in (1.68,5.58,9.20,11.46):
    note(start,.32,0,.18,'air',-.12)
for f, chord in [(0,[76,83]),(60,[78]),(137,[83,90]),(180,[71]),(235,[76,83]),(288,[81,85,88]),(357,[62,69,76,81,85])]:
    for j,pitch in enumerate(chord):
        note(f/30+j*.055,1.14,pitch,.215 if j==0 else .149,'glass',(j%3-1)*.34)
        note(f/30+j*.055+.19,.86,pitch,.042,'glass',.56)
note(136/30,.048,91,.3,'snap')
for j,pitch in enumerate([50,57,62,69]):
    note(11.96+j*.029,1.68,pitch,.14,'chime',(j-1.5)*.30)
samples = array.array('h')
for i,(l,r) in enumerate(zip(left,right)):
    fade = min(1,(count-i)/2800)
    samples.extend([round(31500*math.tanh(1.64*s)*fade) for s in (l,r)])
with wave.open(sys.argv[1],'wb') as dest:
    dest.setparams((2,2,rate,0,'NONE','none'))
    dest.writeframes(samples.tobytes())

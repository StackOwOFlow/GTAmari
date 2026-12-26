#!/usr/bin/env python3
"""Makes mod/music.wav, our own tune: a bright, swinging samba with "la la" voices, bars and claps. 32 bars that loop.
   python3 tools/make-music.py   (needs numpy; the same file every time)"""
import numpy as np, wave
R, BPM = 32000, 132
B = 60 / BPM                       # s a beat
N = int(round(128 * B * R))        # 32 bars of 4
mix = np.zeros((N, 2)); rng = np.random.default_rng(7)
hz = lambda m: 440 * 2 ** ((m - 69) / 12)

def put(sig, beat, loud=1., pan=0.):
    beat = beat + (0.12 if abs(beat * 2 % 2 - 1) < 1e-6 else 0)          # swing on the off-beats
    i = (int(beat * B * R) + np.arange(len(sig))) % N                    # tails go round to the start: no gap
    np.add.at(mix, (i, 0), sig * loud * (1 - max(0, pan))); np.add.at(mix, (i, 1), sig * loud * (1 + min(0, pan)))
def t(s): return np.arange(int(s * R)) / R
def bar(m, s=.5):
    x = t(s); f = hz(m)
    return (np.sin(2*np.pi*f*x)*np.exp(-6*x) + .35*np.sin(2*np.pi*3.93*f*x)*np.exp(-22*x) + .1*np.sin(2*np.pi*9.2*f*x)*np.exp(-60*x)) * np.minimum(1, x*400)
def bass(m, s):
    x = t(s); f = hz(m)
    return (np.sin(2*np.pi*f*x) + .4*np.sin(4*np.pi*f*x)*np.exp(-6*x) + .15*np.sin(6*np.pi*f*x)*np.exp(-12*x)) * np.minimum(1, x*200) * np.exp(-2.2*x) * np.minimum(1, (s - x)*60)
def voice(m, s, detune=0.):                                              # "la": two formants over a soft buzz
    x = t(s); f = hz(m + detune) * (1 + .007*np.sin(2*np.pi*5.6*x)*np.minimum(1, x*4)) * (1 - .05*np.exp(-x*45))
    ph = 2*np.pi*np.cumsum(f)/R; out = np.zeros_like(x); f0 = hz(m)
    for k in range(1, 26):
        h = k*f0
        if h > 7000: break
        a = (np.exp(-((h-780)/260)**2) + .6*np.exp(-((h-1250)/300)**2) + .18*np.exp(-((h-2800)/500)**2) + .05) / k**.35
        out += a*np.sin(k*ph)
    return out * np.minimum(1, x*45) * np.minimum(1, np.maximum(0, s - x)*22) * (.72 + .28*np.exp(-5*x))
def horn(m, s):
    x = t(s); ph = 2*np.pi*hz(m)*x
    return sum(np.sin(k*ph)/k*np.exp(-x*(1.5+k*.9)) for k in range(1, 9)) * np.minimum(1, x*90) * np.minimum(1, (s-x)*50)
def noise(s, decay, hp):
    n = rng.standard_normal(int(s*R)); x = t(s)
    if hp: n = np.diff(n, prepend=0); n = np.diff(n, prepend=0)*.5
    return n*np.exp(-decay*x)
def kick():
    x = t(.25); return np.sin(2*np.pi*(48*x + 5*(1-np.exp(-28*x))))*np.exp(-11*x)
def clap(): return noise(.16, 32, True)*.6 + np.roll(noise(.16, 45, True), 300)*.5

# chords: root for the bass, notes for the stabs
C = {'C6': (48, [64,67,69,74]), 'A7': (45, [61,64,67,73]), 'Dm': (50, [62,65,69,72]), 'G7': (43, [59,62,65,69]), 'Em': (52, [62,64,67,71]),
     'F': (53, [64,65,69,72]), 'Fm': (53, [63,65,68,72]), 'D7': (50, [60,62,66,69])}
A = ['C6','Em','F','G7','C6','A7','Dm','G7']; A2 = ['C6','Em','F','Fm','C6','D7','G7','C6']
Bp = ['F','Fm','Em','A7','Dm','G7','C6','G7']
form = A + A2 + Bp + A2
# melody: (beat in the phrase, note, beats)
a = [(0,76,1),(1,79,.5),(1.5,81,1),(3,79,1), (4,74,1),(5,76,.5),(5.5,71,2), (8,72,.5),(8.5,74,.5),(9,77,1),(10,81,1),(11,77,.5),(11.5,79,2),
     (16,76,.5),(16.5,76,.5),(17,79,1),(18,84,1.5), (20,81,.5),(20.5,79,.5),(21,76,1),(22,73,1.5), (24,74,1),(25,77,.5),(25.5,76,1),(27,74,1),(28,71,1),(29,74,.5),(29.5,79,2)]
a2 = a[:12] + [(12,80,1),(13,77,.5),(13.5,72,2), (16,76,.5),(16.5,79,.5),(17,84,1),(18,83,.5),(18.5,79,1.2), (20,78,1),(21,81,.5),(21.5,78,1.5), (24,79,.5),(24.5,77,.5),(25,74,.5),(25.5,71,1),(27,74,.5),(27.5,72,3)]
b = [(0,81,2),(2,84,1),(3,81,1), (4,80,2),(6,77,1.5), (8,79,1.5),(9.5,76,.5),(10,71,1.5), (12,73,1),(13,76,1),(14,79,1.5),
     (16,77,.5),(16.5,77,.5),(17,81,1),(18,77,1), (20,79,.5),(20.5,79,.5),(21,83,1),(22,79,1), (24,84,3), (28,79,.5),(28.5,81,.5),(29,83,.5),(29.5,86,1.5)]
for part, (tune, off) in enumerate([(a,0),(a2,32),(b,64),(a2,96)]):
    for at, m, s in tune:
        for d, pan in ((-.06,-.5),(.05,.5),(0,0)): put(voice(m-12, s*B*.95, d), off+at, .055, pan)      # a small choir
        if part in (1, 3): put(voice(m-12 + (-3 if m % 12 in (0,4,7,9) else -4), s*B*.9, .03), off+at, .035, .4)
        put(bar(m+ (12 if part == 3 else 0)), off+at, .13, -.25)
for i, c in enumerate(form):
    root, notes = C[c]; o = i*4
    for at, m, s in ((0,root,1.4),(1.5,root+7,.5),(2,root+7 if root < 50 else root-5,1.4),(3.5,root+12 if root < 48 else root,.5)): put(bass(m-12, s*B), o+at, .42)
    for at in ((.5,1.5,3) if i % 2 == 0 else (0,1.5,2.5)):
        for n in notes: put(bar(n, .25), o+at, .05, .45)
        if 16 <= i < 24 or i >= 28:
            for n in notes[1:]: put(horn(n, .22), o+at, .04, -.4)
    put(kick(), o, .5); put(kick(), o+1.5, .3); put(kick(), o+2, .5); put(kick(), o+3.5, .3)
    put(clap(), o+1, .16, .1); put(clap(), o+3, .16, -.1)
    for q in range(8): put(noise(.06, 70, True), o+q/2, .09 if q % 2 else .05, .3)
    if i % 8 == 7:
        for q, m in enumerate((79,81,83,86,88,91)): put(bar(m, .3), o+2+q/3, .1, -.4+q*.16)
mix = np.tanh(mix*1.15); mix *= .85/np.abs(mix).max()
with wave.open('mod/music.wav', 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((mix*32767).astype('<i2').tobytes())
print('mod/music.wav', round(N/R, 1), 's')

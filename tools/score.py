"""Original score and arcade sound design. Run from project root with numpy, scipy, soundfile."""
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt
import soundfile as sf

SR=32000
out=Path('audio')
for d in ('music','effects'): (out/d).mkdir(parents=True,exist_ok=True)
rng=np.random.default_rng(374)
def time(sec): return np.arange(round(sec*SR))/SR
def wave(hz,t): return np.sin(2*np.pi*hz*t)
def hiss(t,lo=250,hi=4000):
    return sosfilt(butter(2,[lo,hi],fs=SR,btype='bandpass',output='sos'),rng.normal(size=t.size))
def bend(t,start,end,rate):
    return np.sin(2*np.pi*(end*t+(start-end)*(1-np.exp(-t*rate))/rate))
def ramp(t,attack,decay):
    return np.minimum(1,t/attack)*np.exp(-decay*t)*np.minimum(1,(t[-1]-t)/.014)
def fx(name,s):
    s=np.tanh(s)
    sf.write(out/'effects'/f'{name}.wav',s*.55/max(abs(s)),SR)

# Transients, resonant tails and glissandi, each with a separate envelope.
for name,f,g,k,n,sec,atk in [
 ('sword_swing',1500,270,11,1.8,.29,.069),('dash',190,900,8,2,.34,.112),
 ('enemy_hit',530,62,47,.75,.19,.004),('crit_hit',1540,117,43,1.2,.36,.006),
 ('player_hurt',360,73,11,.52,.45,.006),('enemy_death',400,44,16,.47,.45,.032),
 ('boss_death',207,30,3,1.2,2.4,.05),('player_death',675,49,3,.36,1.5,.009),
 ('enemy_shoot',850,222,22,.12,.22,.006),('fire_shield',250,560,5,1.1,.64,.18),
 ('skill_fire',270,73,7,1.3,.73,.027),('skill_ice',2300,760,12,.47,.64,.007),
 ('skill_wind',790,172,4,2.4,.85,.29),('skill_earth',126,36,13,.92,.72,.01),
 ('explosion',158,40,25,1.45,.9,.008),('door_open',105,330,6,.83,.49,.08),
 ('door_close',252,52,10,1.05,.44,.038),('glitch',1700,180,13,.24,.31,.001)]:
    t=time(sec)
    z=bend(t,f,g,k)+.38*bend(t,f*1.52,g*1.51,k)
    if name in ['boss_death','player_hurt','explosion','glitch','skill_wind']:
        z*=.6+.4*wave(31 if name=='glitch' else 12,t)
    if name in ['sword_swing','dash','skill_wind']:z*=.2
    s=z*ramp(t,atk,5/sec)+n*hiss(t,100,min(9400,1900+3*f))*ramp(t,atk,6/sec)
    s+=.42*hiss(t,5600,12000)*ramp(t,.001,75)
    if name.startswith('door'):s+=np.roll(bend(t,510,63,38)*ramp(t,.001,45),int(SR*sec*.62))
    fx(name,s)
for name,step,tail,notes in [
 ('coin',.064,.32,[79,86]),('item_pickup',.062,.69,[64,71,78,83]),
 ('heal',.066,.64,[67,71,74,79]),('chest_open',.093,.61,[50,57,65,69]),
 ('door_unlock',.061,.47,[59,66,71]),('level_up',.097,.9,[62,66,69,76,74,81]),
 ('ui_click',.03,.15,[72,79]),('ui_hover',.01,.094,[76]),('ui_error',.085,.25,[57,52])]:
    t=time(tail)
    s=np.zeros(len(t)+round(len(notes)*step*SR))
    for j,key in enumerate(notes):
        f=440*2**((key-69)/12)
        i=round(j*step*SR)
        s[i:i+len(t)]+=(wave(f,t)+.3*wave(f*2.003,t)+.12*wave(f*3,t))*ramp(t,.003,6/tail)
    fx(name,s)

# Scores: tempo, tonic, 8-bar harmonic bass motion in semitones, lead phrase
# (scale degrees in eighth notes, dot = rest), kick pattern, arp figure.
scores={
 'menu':(80,38,[0,-4,3,-2,0,-4,5,-2],'7..4..2.3...4...0..2.41.2.......',[0,10],[0,2,4,6,7,6,4,2]),
 'floor1':(94,40,[0,0,-4,-2,0,3,-4,-2],'4..7.8..4.3.2...0..2.4..6.5.4.2.',[0,6,10],[0,4,2,7,4,6,2,4]),
 'floor2':(112,33,[0,5,3,-2,0,7,3,5],'2.4.6..7.9..7.6.4..3.2.1..0.2...',[0,3,8,11],[7,4,6,2,4,0,2,4]),
 'floor3':(125,36,[0,1,0,-2,-4,-2,3,1],'7.78..4.5.43..2.1..42.1.0...4...',[0,4,8,12],[0,7,1,7,4,7,2,7]),
 'endless':(101,35,[0,-2,5,3,0,-4,3,5],'0...7.6..4..2.3.5..7..9.8...6...',[0,5,8,14],[4,2,0,6,4,7,6,9]),
 'boss1':(132,38,[0,0,3,1,0,0,-2,1],'0.007.54.3.21.1.0.047..5.4.312..',[0,2,6,8,11,14],[0,0,7,0,4,0,3,1]),
 'boss2':(149,34,[0,3,5,7,0,-2,-4,-2],'7.29.2.87..63.2.4.67.9.8..76.43.',[0,6,9,10,15],[7,2,4,0,6,2,4,6]),
 'boss3':(164,36,[0,1,0,6,0,-2,-4,1],'007.0.81.0.47.8.557.4.32.1.01.4.',[0,4,7,8,10,12,15],[0,7,0,8,0,4,3,1])
}
def render(name,spec):
    bpm,key,progression,theme,kicks,arp=spec
    beat=60/bpm
    boss=name.startswith('boss')
    dark=name in ('boss1','boss3','floor3')
    scale=[0,1 if dark else 2,3,5,7,8,10]
    def pitch(degree):return 12*(degree//7)+scale[degree%7]
    n=round(SR*128*beat)
    mix=np.zeros((n,2))
    delay=np.zeros_like(mix)
    def add(at,data,pan=0,send=0):
        i=round(at*beat*SR)%n
        a=data[:,None]*np.array([1-pan,1+pan])
        cut=min(n-i,len(a))
        mix[i:i+cut]+=a[:cut]
        mix[:len(a)-cut]+=a[cut:]
        if send:
            delay[i:i+cut]+=a[:cut]*send
            delay[:len(a)-cut]+=a[cut:]*send
    def synth(at,semi,dur,voice,amp,pan=0):
        t=time(dur*beat)
        f=440*2**((key+semi-69)/12)
        x=2*np.pi*f*t
        if voice=='pad':
            a=(np.sin(x)+np.sin(x*1.005)+.32*np.sin(2*x))*.48
            a*=np.minimum(1,t/.35)*np.minimum(1,(t[-1]-t)/.55)
            add(at,a*amp,pan,.24)
        if voice=='low':
            a=np.sin(x+.65*np.sin(x))+.29*np.sin(2*x)+.12*np.sin(3*x)
            if boss:a=np.tanh(2*a+.35*np.sin(4*x))
            add(at,a*amp*ramp(t,.007,1.6))
        if voice=='bell':
            a=np.sin(x+.64*np.sin(x*3.003)*np.exp(-11*t))
            add(at,a*amp*ramp(t,.005,6.6),pan,.55)
        if voice=='lead':
            a=np.sin(x+.038*wave(5,t)+(.95 if boss else .3)*np.sin(x*2))
            a+=.28*np.sin(x*1.006)+.13*np.sin(3*x)
            add(at,a*amp*ramp(t,.012,3.8 if boss else 2.8),pan,.45)
    t=time(.41)
    kick=bend(t,198,49,36)*ramp(t,.002,11)+hiss(t,2400,8200)*ramp(t,.001,110)*.3
    snare=(hiss(t,850,8900)*.58+bend(t,270,170,41)*np.exp(-16*t))*ramp(t,.001,17)
    hat=hiss(t,6800,13800)*ramp(t,.001,59)
    for bar in range(32):
        at=bar*4
        section=bar//8
        root=progression[bar%8]
        if section==2:root=progression[(bar+4)%8]
        degree=min(range(-5,9),key=lambda j:abs(root-pitch(j)))
        breakdown=section==2 and bar%8<4
        for j in [0,2,4,8]:
            synth(at,12+pitch(degree+j),5,'pad',.066 if j<8 else .028,.39 if j in (2,8) else -.39)
        for k in range(8):
            pos=at+k/2
            if (section!=0 or bar%4<2 or boss) and (not breakdown or k%2==0):
                synth(pos,24+pitch(degree+arp[k]),1.25,'bell',.078 if k%2 else .104,(-1)**k*.42)
            if boss and not breakdown or k in (0,3,4,6):
                synth(pos,root+(12 if k in (3,7) else 0),.44 if boss else .63,'low',.255)
            note=theme[(bar%4)*8+k]
            if note!='.' and (section in (1,3) or boss or bar<4 or breakdown):
                d=int(note)+(2 if section==3 and bar%8<4 else 0)
                synth(pos,24+pitch(d),.76 if boss else 1.32,'lead',.157,.08)
                if section==3 and k%2==0:synth(pos,24+pitch(d-2),.9,'lead',.061,-.28)
        if not breakdown and (name!='menu' or section in (1,3)):
            for k in kicks:add(at+k/4,kick*.52)
            for k in ([4,12] if boss or name in ('floor2','floor3') else [8]):add(at+k/4,snare*.31,-.1)
            for k in range(0,16,1 if boss or section==3 else 2):
                add(at+k/4,hat*(.095 if k%4==2 else .041),.34)
            if bar%8==7:
                for k in [12,14,15]: add(at+k/4,snare*.21)
    for count in range(1,6):
        mix+=np.roll(delay[:,::(-1 if count%2 else 1)],round(SR*beat*.75*count),axis=0)*(.61**count)
    mix=np.tanh(mix*1.5)
    mix=(mix*.79/np.max(np.abs(mix))).astype('float32')
    with sf.SoundFile(out/'music'/f'{name}.ogg','w',SR,2,subtype='VORBIS') as stream:
        for i in range(0,n,8192): stream.write(mix[i:i+8192])
    print(name,round(n/SR,1),'sec',flush=True)
for name,spec in scores.items(): render(name,spec)


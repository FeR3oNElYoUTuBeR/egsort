import numpy as np, wave, os
SR=44100
rng=np.random.default_rng(7)

def w(path, x, peak=0.85):
    x=np.asarray(x,dtype=np.float64)
    m=np.max(np.abs(x)) or 1.0
    x=x/m*peak
    d=(x*32767).astype('<i2')
    with wave.open(path,'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(SR); f.writeframes(d.tobytes())

def t(d): return np.arange(int(SR*d))/SR

def bp(x, lo, hi):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR)
    m=(f>=lo)&(f<=hi)
    X=X*m
    return np.fft.irfft(X, n=len(x))

def env(n, a=0.002, d=0.05):
    e=np.ones(n)
    na=max(1,int(a*SR)); nd=max(1,int(d*SR))
    e[:na]=np.linspace(0,1,na)
    if nd<n: e[n-nd:]=np.linspace(1,0,nd)**1.6
    return e

# ---- hit: meaty impact ----
d=0.45; n=int(SR*d); tt=t(d)
noise=rng.standard_normal(n)
body=bp(noise,90,900)*np.exp(-tt*26)
thump=np.sin(2*np.pi*(72-18*tt)*tt)*np.exp(-tt*13)
crack=bp(rng.standard_normal(n),1500,5200)*np.exp(-tt*70)*0.5
hit=(body*0.9+thump*0.85+crack*0.45)*env(n,0.001,0.10)
w("/tmp/vortx/assets/audio/hit.wav", hit, 0.92)

# ---- block: hard, bright, short ----
d=0.30; n=int(SR*d); tt=t(d)
clk=bp(rng.standard_normal(n),900,4200)*np.exp(-tt*60)
ring=np.sin(2*np.pi*320*tt)*np.exp(-tt*40)*0.25
block=(clk+ring)*env(n,0.0008,0.06)
w("/tmp/vortx/assets/audio/block.wav", block, 0.8)

# ---- whiff: air whoosh ----
d=0.34; n=int(SR*d); tt=t(d)
nz=rng.standard_normal(n)
sweep=np.zeros(n)
seg=2048
for i in range(0,n-seg,seg//2):
    lo=380+2200*(i/n); hi=lo+900
    sweep[i:i+seg]+=bp(nz[i:i+seg],lo,hi)
amp=np.sin(np.pi*np.clip(tt/d,0,1))**1.5
whiff=sweep*amp*0.9
w("/tmp/vortx/assets/audio/whiff.wav", whiff, 0.55)

# ---- ko: big low boom ----
d=1.5; n=int(SR*d); tt=t(d)
boom=np.sin(2*np.pi*(52-16*tt)*tt)*np.exp(-tt*4.2)
sub=np.sin(2*np.pi*31*tt)*np.exp(-tt*3.0)*0.7
noise=bp(rng.standard_normal(n),120,2200)*np.exp(-tt*11)*0.55
ko=(boom+sub+noise)*env(n,0.003,0.5)
w("/tmp/vortx/assets/audio/ko.wav", ko, 0.95)

# ---- bgm: 16 s tense percussive loop, 100 bpm ----
bpm=100.0; beat=60.0/bpm; bars=8; d=beat*4*bars; n=int(SR*d)
mix=np.zeros(n)
def add(sig, at):
    i=int(at*SR)
    j=min(n, i+len(sig))
    if j>i: mix[i:j]+=sig[:j-i]
kd=lambda: np.sin(2*np.pi*(60-30*t(0.18))*t(0.18))*np.exp(-t(0.18)*16)
sn=lambda: bp(rng.standard_normal(int(SR*0.12)),900,5000)*np.exp(-t(0.12)*30)*0.5
hh=lambda: bp(rng.standard_normal(int(SR*0.05)),6000,12000)*np.exp(-t(0.05)*90)*0.28
for b in range(bars*4):
    at=b*beat
    if b%4 in (0,2): add(kd(),at)
    if b%4 in (1,3): add(sn(),at)
    add(hh(),at+beat*0.5)
    add(hh(),at)
# drone
tt=np.arange(n)/SR
drone=(np.sin(2*np.pi*55*tt)+0.5*np.sin(2*np.pi*82.5*tt))*0.10
mix=mix+drone*(0.6+0.4*np.sin(2*np.pi*tt/(beat*8)))
mix=mix/np.max(np.abs(mix))*0.7
w("/tmp/vortx/assets/audio/bgm.wav", mix, 0.45)

for f in ("hit","block","whiff","ko","bgm"):
    p=f"/tmp/vortx/assets/audio/{f}.wav"
    with wave.open(p) as fh:
        print(f, fh.getnframes()/fh.getframerate(), "s", os.path.getsize(p), "bytes")

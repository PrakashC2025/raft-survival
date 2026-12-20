import numpy as np, wave, sys
SR=22050
rng=np.random.default_rng(20261220)
def onepole_lp(x,cut):
    y=np.zeros_like(x);a=0.0
    cut=np.broadcast_to(cut,x.shape)
    for i in range(len(x)):
        k=1-np.exp(-2*np.pi*cut[i]/SR); a+=k*(x[i]-a); y[i]=a
    return y
def save(path,x,peak=.80):
    x=x/np.max(np.abs(x))*peak
    d=(np.clip(x,-1,1)*32767).astype('<i2')
    w=wave.open(path,'wb');w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(d.tobytes());w.close()
def env(n,attack,decay):
    t=np.arange(n)/SR
    return np.minimum(1,t/attack)*np.exp(-np.maximum(0,t-attack)/decay)
# Fire catching on a rag: a soft whoosh that brightens, a low fwump and dry crackles.
n=int(SR*.95);t=np.arange(n)/SR
noise=rng.standard_normal(n)
sweep=300+1500*np.minimum(1,t/.18)*np.exp(-t/.9)
whoosh=onepole_lp(noise,sweep)-onepole_lp(noise,120)
whoosh*=env(n,.07,.30)
fwump=np.sin(2*np.pi*(95-30*t)*t)*env(n,.012,.11)*0.9
crack=np.zeros(n)
for at in rng.uniform(.08,.85,14):
    i=int(at*SR);m=int(SR*.006)
    if i+m<n:crack[i:i+m]+=rng.standard_normal(m)*np.exp(-np.arange(m)/(m/4))*rng.uniform(.3,1.0)
crack=onepole_lp(crack-onepole_lp(crack,700),3200)
save(sys.argv[1]+'/fire_catch.wav',onepole_lp(onepole_lp(whoosh*1.0+fwump*.45+crack*1.6*np.exp(-t/.6),2400),2400))
# Flame smothered: short cloth thump then a fading steam-like hiss.
n=int(SR*.7);t=np.arange(n)/SR
noise=rng.standard_normal(n)
hiss=onepole_lp(noise-onepole_lp(noise,1800),7000)*env(n,.03,.22)
thump=onepole_lp(rng.standard_normal(n),400)*env(n,.005,.05)
save(sys.argv[1]+'/fire_snuff.wav',hiss*.8+thump*2.2,peak=.65)
print("ok")
# Small outboard motor: a 48 Hz two-stroke buzz with rough firing and water churn.
# Built 0.4 s long and cross-faded so the 2 s loop has no click.
n=int(SR*2.4);t=np.arange(n)/SR
f0=48.0
wob=1+0.012*np.sin(2*np.pi*.7*t)
phase=2*np.pi*f0*np.cumsum(wob)/SR
buzz=sum(np.sin(k*phase+rng.uniform(0,6.28))/k**0.9 for k in range(1,16))
fire=(1+0.35*onepole_lp(rng.standard_normal(n),60))
buzz=onepole_lp(onepole_lp(buzz*fire,1200),1800)
churn=onepole_lp(onepole_lp(rng.standard_normal(n),600),900)
x=buzz*0.8+churn*0.9
L=int(SR*2.0);F=n-L
fade=np.linspace(0,1,F)
loop=x[:L].copy();loop[:F]=x[:F]*fade+x[L:]*(1-fade)
save(sys.argv[1]+'/motor_loop.wav',loop,peak=.7)

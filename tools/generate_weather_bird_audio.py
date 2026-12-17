# Offline generator for audio/thunder_near.wav, thunder_far.wav, gull_call1.wav, gull_call2.wav.
# Usage: python3 tools/generate_weather_bird_audio.py audio
# Seeded filtered noise (thunder) and swept harmonic tones (gull calls). CC0 1.0.
import numpy as np, wave, sys
SR=22050
rng=np.random.default_rng(7)
def save(path,x):
    x=x/np.max(np.abs(x))*0.89
    d=(x*32767).astype(np.int16)
    with wave.open(path,'wb') as w:
        w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(d.tobytes())
def lp(x,a):
    y=np.empty_like(x);s=0.0
    for i,v in enumerate(x):
        s+=a*(v-s);y[i]=s
    return y
def thunder(seed,dur,crack):
    r=np.random.default_rng(seed);n=int(SR*dur);t=np.arange(n)/SR
    w=r.standard_normal(n)
    rumble=lp(lp(w,0.012),0.02)
    # slow rolling swells
    env=np.zeros(n)
    for k in range(7):
        c=r.uniform(0.15,dur*0.75);wd=r.uniform(0.25,0.9);amp=r.uniform(0.4,1.0)
        env+=amp*np.exp(-((t-c)/wd)**2)
    env*=np.exp(-t/(dur*0.45))
    env=np.minimum(1,t/0.08)*(0.35+env)
    out=rumble*env
    out/=np.max(np.abs(out))
    if crack:
        cn=int(SR*0.5);ct=np.arange(cn)/SR
        c=lp(r.standard_normal(cn),0.35)*np.exp(-ct/0.09)
        out[:cn]+=0.7*c/np.max(np.abs(c))
    fade=np.minimum(1,(n-np.arange(n))/(SR*0.6))
    return out*fade
def gull(seed):
    r=np.random.default_rng(seed);parts=[]
    for k in range(r.integers(3,6)):
        d=r.uniform(0.17,0.32);n=int(SR*d);t=np.arange(n)/SR;u=t/d
        f0=r.uniform(1350,1750)
        f=f0*(1+0.35*np.sin(np.pi*np.minimum(u*1.6,1)))*(1-0.28*u)+18*np.sin(2*np.pi*28*t)
        ph=2*np.pi*np.cumsum(f)/SR
        s=sum((0.9**h)*np.sin(h*ph)/h**0.5 for h in range(1,7))
        s+=0.08*r.standard_normal(n)
        env=np.sin(np.pi*u)**0.6
        parts.append(s*env*r.uniform(0.7,1.0));parts.append(np.zeros(int(SR*r.uniform(0.06,0.14))))
    x=np.concatenate(parts)
    # crude band-shaping: soften highs
    return lp(x,0.55)
out=sys.argv[1]
save(out+'/thunder_near.wav',thunder(3,5.5,True))
save(out+'/thunder_far.wav',thunder(11,6.5,False))
save(out+'/gull_call1.wav',gull(5))
save(out+'/gull_call2.wav',gull(21))

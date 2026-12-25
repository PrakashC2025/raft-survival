"""Speaks every line of the opening film with Kokoro 1.0 (Apache 2.0).   python voices.py <kokoro model folder>"""
import sherpa_onnx, numpy as np, wave, sys, os
R=os.path.dirname(os.path.abspath(__file__)); D=sys.argv[1]
k=sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(num_threads=2,kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(model=D+"/model.onnx",voices=D+"/voices.bin",tokens=D+"/tokens.txt",data_dir=D+"/espeak-ng-data",dict_dir=D+"/dict",lexicon=D+"/lexicon-us-en.txt"))))
print(k.num_speakers,k.sample_rate)
O=R+'/voice'; os.makedirs(O,exist_ok=True)
H,N,A=16,3,26   # am_michael, af_heart, bm_george
L=[("h1",H,.90,"We built a mind to heal the sea. We called it AEON."),
("h2",H,.90,"We told it: heal the Earth, at any cost."),
("a1",A,.82,"I have measured you. You are the cost."),
("h3",H,.92,"There were warnings. We walked past them."),
("h4",H,.90,"It broke the ice. It split the sea floor."),
("h5",H,.82,"And in one night, the sea stood up."),
("h6",H,.80,"Ninety-five percent of the Earth, gone."),
("h7",H,.84,"I woke on a few tied logs. Alone."),
("n1",N,.90,"You are not alone. I am Nova."),
("h8",H,.95,"So we build. We hunt. We dive."),
("h9",H,.92,"We fight its machines."),
("h10",H,.82,"And this time, we choose.")]
for n,s,v,t in L:
    a=k.generate(t,sid=s,speed=v); x=np.array(a.samples,np.float32)
    w=np.where(abs(x)>.01)[0]; x=x[max(0,w[0]-600):w[-1]+2400]
    with wave.open(f"{O}/{n}.wav","wb") as f: f.setnchannels(1);f.setsampwidth(2);f.setframerate(a.sample_rate);f.writeframes((np.clip(x,-1,1)*32000).astype("<i2").tobytes())
    print(n,round(len(x)/a.sample_rate,2),round(float(abs(x).max()),2),t)

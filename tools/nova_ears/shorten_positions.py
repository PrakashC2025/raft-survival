# Zeroes the far rows of the position table: sentences up to 40 s never read them.
import onnx,sys,numpy as np,zlib,onnxruntime as ort
src,dst=sys.argv[1:3];raw=open(src,"rb").read();m=onnx.load_model_from_string(raw);t=None
for x in m.graph.node:
    for a in x.attribute:
        if a.type==4 and len(a.t.dims)==3 and a.t.dims[1]==9999: t=a.t
for i in m.graph.initializer:
    if len(i.dims)==3 and i.dims[1]==9999: t=i
a=np.frombuffer(t.raw_data,np.float32).reshape(t.dims);b=a.copy();b[:,:4999-1000]=0;b[:,5000+1000:]=0
assert raw.count(t.raw_data)==1;out=raw.replace(t.raw_data,b.tobytes());assert len(out)==len(raw);open(dst,"wb").write(out)
print(list(t.dims),"zipped",len(zlib.compress(raw))/2**20,"->",len(zlib.compress(out))/2**20)
A,B=(ort.InferenceSession(p,providers=["CPUExecutionProvider"]) for p in(src,dst));r=np.random.default_rng(1)
print([(i.name,i.shape) for i in A.get_inputs()])
for T in(100,1500,3900):
    f={A.get_inputs()[0].name:r.standard_normal((1,80,T)).astype("f4"),A.get_inputs()[1].name:np.array([T],np.int64)}
    print(T,np.array_equal(A.run(None,f)[0],B.run(None,f)[0]))

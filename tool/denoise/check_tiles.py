import json, time
from pathlib import Path
import numpy as np
import torch
import onnxruntime as ort
from network_scunet import SCUNet

torch.set_num_threads(4)
base=Path(__file__).parent
model=SCUNet(in_nc=3, config=[4]*7, dim=64).eval()
model.load_state_dict(torch.load(base/'scunet_color_real_psnr.pth', map_location='cpu', weights_only=True))
rng=np.random.default_rng(42)
y,x=np.mgrid[:384,:384]
clean=np.stack([.2+.4*x/384,.3+.1*np.sin(x/7),.2+.3*y/384]).astype('float32')
clean[:,100:200,100:200]=.7
noisy=np.clip(clean+rng.normal(0,.04,clean.shape),0,1).astype('float32')
opts=ort.SessionOptions(); opts.intra_op_num_threads=4
session=ort.InferenceSession(str(base.parents[1]/'android/app/src/main/assets/models/denoise/scunet_color_real_psnr.onnx'),opts)
with torch.no_grad(): reference=model(torch.from_numpy(noisy[None])).numpy()[0]
# Tile origins stay on the model's 64-pixel hierarchy. Keep 320-pixel
# inner regions, with 64-pixel overlap and a separable triangular window.
acc=np.zeros_like(clean); weight=np.zeros((384,384),np.float32)
w=np.minimum(1,np.minimum((np.arange(320)+1)/64,(320-np.arange(320))/64)).astype('float32')
for top in range(-64,384-32,256):
 for left in range(-64,384-32,256):
  patch=noisy[:,np.clip(np.arange(top,top+384),0,383)][:,:,np.clip(np.arange(left,left+384),0,383)]
  pred=session.run(None,{'input':patch[None]})[0][0]
  sy=max(0,top+32); ey=min(384,top+352); sx=max(0,left+32); ex=min(384,left+352)
  wy=w[sy-top-32:ey-top-32]; wx=w[sx-left-32:ex-left-32]
  ww=wy[:,None]*wx[None,:]
  acc[:,sy:ey,sx:ex]+=pred[:,sy-top:ey-top,sx-left:ex-left]*ww
  weight[sy:ey,sx:ex]+=ww
result=acc/weight[None]
assert weight.min()>0
report={'noisyMse':float(np.mean((noisy-clean)**2)), 'tiledMse':float(np.mean((result-clean)**2)),
 'fullMse':float(np.mean((reference-clean)**2)), 'tiledVsFullMae':float(np.mean(abs(result-reference))),
 'maxAdjacentTileEdgeJump':float(max(np.mean(abs(result[:,:,i]-result[:,:,i-1])) for i in [96,224,352]))}
assert report['tiledMse']<report['noisyMse']/5,report
(base/'tiles-validation.json').write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))

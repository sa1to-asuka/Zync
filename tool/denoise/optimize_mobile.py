"""Export a larger aligned tile and measure CPU cost per usable image area.

Uses the same official weights; no resize or quantization. Run with --weights.
Results are desktop CPU measurements, not Android timing/thermal claims.
"""
import argparse
import hashlib
import json
import time
from pathlib import Path
import numpy as np
import onnx
import onnxruntime as ort
import torch
from network_scunet import SCUNet

parser = argparse.ArgumentParser()
parser.add_argument('--weights', type=Path, required=True)
parser.add_argument('--output', type=Path, required=True)
args = parser.parse_args()
torch.set_num_threads(2)
torch.manual_seed(123)
model = SCUNet(in_nc=3, config=[4]*7, dim=64).eval()
model.load_state_dict(torch.load(args.weights, map_location='cpu', weights_only=True), strict=True)
args.output.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(42)
report = {}
for tile, stride in [(256, 128), (384, 256)]:
    path = args.output / f'scunet_{tile}.onnx'
    x = torch.rand(1, 3, tile, tile)
    with torch.no_grad():
        reference = model(x).numpy()
        torch.onnx.export(model, x, str(path), opset_version=17,
                          input_names=['input'], output_names=['output'], dynamo=False)
    onnx.checker.check_model(str(path))
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 2
    opts.inter_op_num_threads = 1
    opts.add_session_config_entry('session.intra_op.allow_spinning', '0')
    opts.add_session_config_entry('session.inter_op.allow_spinning', '0')
    session = ort.InferenceSession(str(path), opts, providers=['CPUExecutionProvider'])
    actual = session.run(None, {'input': x.numpy()})[0]
    error = float(abs(actual-reference).max())
    assert error < .0001, error
    samples = []
    for _ in range(3):
        start = time.perf_counter()
        session.run(None, {'input': x.numpy()})
        samples.append(time.perf_counter()-start)
    report[str(tile)] = dict(secondsPerTile=float(np.median(samples)), stride=stride,
        secondsPerMegapixel=float(np.median(samples)*1e6/stride**2),
        pytorchMaxError=error, sha256=hashlib.sha256(path.read_bytes()).hexdigest())
    del session
    print(json.dumps(report[str(tile)]), flush=True)

# Compare the new tiled result with a whole-image reference, including seams.
size = 512
y, x = np.mgrid[:size, :size]
clean = np.stack([.2+.4*x/size, .3+.1*np.sin(x/7), .2+.3*y/size]).astype('float32')
clean[:, 100:200, 100:200] = .7
noisy = np.clip(clean+rng.normal(0,.04,clean.shape),0,1).astype('float32')
with torch.no_grad():
    full = model(torch.from_numpy(noisy[None])).numpy()[0]
session = ort.InferenceSession(str(args.output/'scunet_384.onnx'),opts,providers=['CPUExecutionProvider'])
acc = np.zeros_like(clean)
weights = np.zeros((size,size),np.float32)
core = 320
w = np.minimum(1,np.minimum((np.arange(core)+1)/64,(core-np.arange(core))/64)).astype('float32')
for top in range(-64,size-32,256):
    for left in range(-64,size-32,256):
        patch = noisy[:,np.clip(np.arange(top,top+384),0,size-1)][:,:,np.clip(np.arange(left,left+384),0,size-1)]
        pred = session.run(None, {'input':patch[None]})[0][0]
        sy,ey=max(0,top+32),min(size,top+352)
        sx,ex=max(0,left+32),min(size,left+352)
        ww=w[sy-top-32:ey-top-32,None]*w[None,sx-left-32:ex-left-32]
        acc[:,sy:ey,sx:ex]+=pred[:,sy-top:ey-top,sx-left:ex-left]*ww
        weights[sy:ey,sx:ex]+=ww
assert weights.min()>0
result=acc/weights[None]
validation=dict(noisyMse=float(np.mean((noisy-clean)**2)), tiledMse=float(np.mean((result-clean)**2)),
    fullMse=float(np.mean((full-clean)**2)), tiledVsFullMae=float(np.mean(abs(result-full))),
    seamJump=float(np.mean(abs(result[:,:,224]-result[:,:,223]))))
assert validation['tiledMse'] < validation['noisyMse']/5
assert validation['tiledVsFullMae'] < .01
report['validation']=validation
report['desktopSpeedup']=report['256']['secondsPerMegapixel']/report['384']['secondsPerMegapixel']
(args.output/'optimization-validation.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report,indent=2),flush=True)

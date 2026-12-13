import json
import hashlib
import time
from pathlib import Path
import numpy as np
import torch
import onnx
import onnxruntime as ort
from network_scunet import SCUNet

base = Path(__file__).parent
out = base.parents[1] / 'android/app/src/main/assets/models/denoise'
out.mkdir(parents=True, exist_ok=True)
torch.set_num_threads(2)
torch.manual_seed(123)
model = SCUNet(in_nc=3, config=[4, 4, 4, 4, 4, 4, 4], dim=64).eval()
model.load_state_dict(torch.load(base / 'scunet_color_real_psnr.pth', map_location='cpu', weights_only=True), strict=True)
x = torch.rand(1, 3, 384, 384)
path = out / 'scunet_color_real_psnr.onnx'
print('Exporting', flush=True)
with torch.no_grad():
    reference = model(x).numpy()
    torch.onnx.export(model, x, str(path), opset_version=17, input_names=['input'], output_names=['output'], dynamo=False)
onnx.checker.check_model(str(path))
opts = ort.SessionOptions()
opts.intra_op_num_threads = 2
opts.add_session_config_entry('session.intra_op.allow_spinning', '0')
opts.add_session_config_entry('session.inter_op.allow_spinning', '0')
session = ort.InferenceSession(str(path), opts, providers=['CPUExecutionProvider'])
start = time.perf_counter()
actual = session.run(None, {'input': x.numpy()})[0]
error = float(np.max(np.abs(actual - reference)))
assert error < 0.0001, error
rng = np.random.default_rng(4)
clean = np.full((1, 3, 384, 384), 0.4, dtype=np.float32)
noisy = np.clip(clean + rng.normal(0, 0.04, clean.shape).astype(np.float32), 0, 1)
y = session.run(None, {'input': noisy})[0]
before = float(np.mean((noisy - clean) ** 2))
after = float(np.mean((y - clean) ** 2))
assert after < before, (before, after)
metadata = {
    'id': 'scunet-color-real-psnr', 'source': 'https://github.com/cszn/SCUNet',
    'weights': 'https://github.com/cszn/KAIR/releases/download/v1.0/scunet_color_real_psnr.pth',
    'license': 'Apache-2.0', 'input': 'RGB float32 NCHW [0,1]',
    'tile': 384, 'halo': 32, 'core': 320, 'stride': 256, 'overlap': 64, 'gridAlignment': 64,
    'parameters': sum(p.numel() for p in model.parameters()),
    'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
    'pytorchMaxError': error, 'flatPatchMseBefore': before, 'flatPatchMseAfter': after,
    'cpuTwoTilesSeconds': time.perf_counter() - start,
}
(out / 'manifest.json').write_text(json.dumps(metadata, indent=2), encoding='utf-8')
print(json.dumps(metadata, indent=2), flush=True)

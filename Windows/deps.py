"""Fetch the pinned build inputs or verify cached copies, without installing globally."""
import hashlib
import os
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
cache = root/'Build/Windows'

def fetch(path, url, digest):
    path.parent.mkdir(parents=True,exist_ok=True)
    if not path.exists():
        with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
            candidate=Path(tmp)/path.name
            subprocess.run(['curl','--fail','--location','--retry','3','--max-time','360',
                            '--proto','=https','-o',candidate,url],check=True)
            if hashlib.sha256(candidate.read_bytes()).hexdigest()!=digest:
                raise ValueError(f'Unexpected digest for {url}')
            os.replace(candidate,path)
    if hashlib.sha256(path.read_bytes()).hexdigest()!=digest:
        raise ValueError(f'Cached file failed checksum verification: {path}')
    print('OK',path.name)

def prepare():
    fetch(cache/'zig.whl',
      'https://files.pythonhosted.org/packages/16/a8/6989b2d0f61f6b33ec7f711b48089fc9d1a53787ce657e81b0b941d22f59/ziglang-0.14.1-py3-none-macosx_12_0_arm64.whl',
      'eae7d46746b8e80a4d1a8369b09f7a6aace973ee39207b1b63cfb6bb086e84dc')
    fetch(cache/'webview.nupkg',
      'https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.3537.50/microsoft.web.webview2.1.0.3537.50.nupkg',
      '5ea526bbd728adda0da4d31219267e96460494a427e4894c4e09d9f320f4b9aa')
    fetch(cache/'vision.tgz','https://registry.npmjs.org/@mediapipe/tasks-vision/-/tasks-vision-1.4.0.tgz',
      '90c7f13f997d961821da79409f9bfa4c943641e5786d2142da26970a74adfae1')
    fetch(root/'Build/ml/face_landmarker.task',
      'https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task',
      '64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff')
    fetch(cache/'hand_landmarker.task',
      'https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/1/hand_landmarker.task',
      'fbc2a30080c3c557093b5ddfc334698132eb341044ccee322ccf8bcf3607cde1')
    if not (cache/'ziglang/zig').is_file():
        subprocess.run(['unzip','-qo','zig.whl'],cwd=cache,check=True)
    subprocess.run(['unzip','-qo','webview.nupkg','build/native/include/*','build/native/x64/*',
                    'LICENSE.txt','-d','sdk'],cwd=cache,check=True)
    subprocess.run(['tar','-xzf','vision.tgz'],cwd=cache,check=True)

if __name__=='__main__':
    prepare()

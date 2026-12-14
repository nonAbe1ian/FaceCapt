"""Assemble offline resources for both WebView2 and the local-file fallback."""
import base64
import json
from pathlib import Path
from shutil import copyfile

root = Path(__file__).resolve().parents[1]
cache = root / 'Build/Windows'
ui = root / 'Windows/ui'
model = root / 'Model/Denia'
vision = cache / 'package'


def encode(path):
    return base64.b64encode(path.read_bytes()).decode('ascii')


def assemble(dst):
    dst.mkdir(exist_ok=True, parents=True)
    for item in ui.iterdir():
        if item.suffix in ('.js', '.html', '.css') and item.name != 'worker.js':
            copyfile(item, dst / item.name)
    copyfile(root/'Resources/MoodStrip.png', dst/'MoodStrip.png')
    config = (cache/'config.json').read_text()
    assets = {'wasm':encode(cache/'rig.wasm'), 'moc':encode(model/'Denia.moc3'),
              'atlas':[encode(model/f'Denia.2048/texture_0{i}.png') for i in range(2)]}
    (dst/'character.js').write_text('const config='+config+', assets='+json.dumps(assets)+';\n')
    ml = dict(loader=encode(vision/'wasm/vision_wasm_internal.js'),
              binary=encode(vision/'wasm/vision_wasm_internal.wasm'),
              face=encode(root/'Build/ml/face_landmarker.task'),
              hand=encode(cache/'hand_landmarker.task'))
    worker = (vision/'vision_bundle.js').read_text()+'\n'+(ui/'worker.js').read_text()
    # Only request this file when capture is first started. Everything executes
    # as classic scripts, so a backup launch needs neither CORS nor a server.
    (dst/'vision.js').write_text('window.inferenceSource = new Blob([bytes.toString(), "\\nconst ml=", '+
        json.dumps(json.dumps(ml))+', ";\\n", '+json.dumps(worker)+'],{type:"text/javascript"});\n')


if __name__ == '__main__':
    assemble(cache / 'preview')

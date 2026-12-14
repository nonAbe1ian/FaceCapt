"""Wrap the app's existing PNG icon sizes in a Windows ICO directory."""
import struct
import subprocess
from pathlib import Path
from assets import root,cache

folder=root/'Build/FaceCapt.iconset'
if not (folder/'icon_256x256.png').exists():
    subprocess.run(['iconutil','-c','iconset',root/'Resources/FaceCapt.icns','-o',folder],check=True)
icons=[(s,(folder/f'icon_{s}x{s}.png').read_bytes()) for s in (16,32,128,256)]
with (cache/'FaceCapt.ico').open('wb') as f:
    f.write(struct.pack('<HHH',0,1,len(icons)))
    offset=6+len(icons)*16
    for size,data in icons:
        f.write(struct.pack('<BBBBHHII',size%256,size%256,0,0,1,32,len(data),offset))
        offset+=len(data)
    for _,data in icons:
        f.write(data)

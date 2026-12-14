"""Package just the runtime, never the build directory or development samples."""
import hashlib
import shutil
import tempfile
import zipfile
from assets import assemble,root,cache

dest=root/'Delivery/FaceCapt-2.3.0-Windows-x64.zip'
dest.parent.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=cache) as tmp:
    top=cache/tmp
    folder=top/'FaceCapt'
    runtime=folder/'Runtime'
    assemble(runtime)
    notices=runtime/'Notices'
    notices.mkdir()
    shutil.copyfile(cache/'FaceCapt.exe',folder/'FaceCapt.exe')
    shutil.copyfile(cache/'sdk/build/native/x64/WebView2Loader.dll',runtime/'WebView2Loader.dll')
    for src,name in [
        (root/'ThirdParty/Purism/LICENSE','Purism-LICENSE.txt'),
        (root/'ThirdParty/Purism/README.md','Purism.md'),
        (cache/'package/LICENSE','MediaPipe-LICENSE.txt'),
        (cache/'package/NOTICE','MediaPipe-NOTICE.txt'),
        (cache/'sdk/LICENSE.txt','WebView2-LICENSE.txt'),
        (root/'Windows/Notices.md','Sources.md')]:
        shutil.copyfile(src,notices/name)
    (folder/'使用说明.txt').write_text((root/'Windows/Guide.txt').read_text(),encoding='utf-8-sig',newline='\r\n')
    archive=top/dest.name
    with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
        for path in sorted(folder.rglob('*')):
            if path.is_file(): z.write(path,path.relative_to(top))
    with zipfile.ZipFile(archive) as z:
        if z.testzip() is not None: raise ValueError('Corrupt zip')
        z.extractall(top/'verify')
        for name in z.namelist():
            if (top/name).read_bytes()!=(top/'verify'/name).read_bytes(): raise ValueError(name)
    archive.replace(dest)
print(dest,hashlib.sha256(dest.read_bytes()).hexdigest())

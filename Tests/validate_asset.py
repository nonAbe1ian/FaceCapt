"""Inspect the PSD, PNG headers, layer metadata and Cubism references. No image editing."""
import json
from pathlib import Path
from struct import unpack
import sys
from psd_tools import PSDImage

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
layers = root / "Editable"
model = root / "Model" / "Denia"
def load(path):
    return json.loads(path.read_text(encoding="utf8"))
def png(path):
    with path.open("rb") as fp:
        buf = fp.read(26)
    assert buf[:8] == b"\x89PNG\r\n\x1a\n"
    assert buf[24] == 8 and buf[25] == 6, path
    return unpack(">II",buf[16:24])

stack = PSDImage.open(layers / "Denia.psd")
plan = load(layers/"layers.json")
manifest = load(model/"Denia.model3.json")
assert stack.size == (plan["width"], plan["height"]) and stack.depth == 8
assert plan["origin"] == "top-left" and plan["order"] == "back-to-front"
parts = plan["layers"]
assert len(stack) == len(parts) == len({p["id"] for p in parts})
assert len(parts) >= 70
refs = manifest["FileReferences"]
assert (model/refs["Moc"]).read_bytes()[:4] == b"MOC3"
for texture in refs["Textures"]:
    assert png(model/texture) == (2048,2048)
display=load(model/refs["DisplayInfo"])
physics=load(model/refs["Physics"])
axes={p["Id"] for p in display["Parameters"]}
assert len(axes)==len(display["Parameters"]) and len(axes)>=53
expressions=refs["Expressions"]
assert len(set(item["File"] for item in expressions)) == len(expressions) == 9
assert len(set(item["Name"] for item in expressions)) == 9
for e in expressions:
    content=load(model/e["File"])
    assert content["Type"]=="Live2D Expression"
    assert 0 < content["FadeInTime"] <= 1 and 0 < content["FadeOutTime"] <= 1
    parameters=content["Parameters"]
    assert parameters and len(set(p["Id"] for p in parameters))==len(parameters)
    for p in parameters:
        assert p["Id"] in axes and p["Id"]!="ParamMouthOpenY" and p["Blend"] in ("Multiply","Add")
        assert "Arm" not in p["Id"] and "Hand" not in p["Id"]
print(len(expressions),"expression files PASS")
groups={p["Id"] for p in display["Parts"]}
for g in manifest["Groups"]:
    assert set(g["Ids"]) <= axes
clip=None
for i,(l,p) in enumerate(zip(stack,parts)):
    assert l.name==p["id"] and p["z"]==i
    assert l.visible == p["visible"] and l.clipping==("clippedTo" in p), p["id"]
    if l.clipping:
        assert p["clippedTo"] == clip, (clip,p["id"])
    else:
        clip=p["id"]
    assert {e.id.value for e in l._record.channel_info} == {-1,0,1,2}
    x,y,w,h=[p[a] for a in ("x","y","width","height")]
    assert png(layers/p["file"])==(w,h),p["id"]
    assert l.bbox==(x,y,x+w,y+h),p["id"]
    assert set(p["parameters"])<=axes and p["part"] in groups, p["id"]
    assert p["parent"] in plan["deformers"]+["Canvas","Tilt"]
    assert any(l._channels[0].data),p["id"]
settings=physics["PhysicsSettings"]
meta=physics["Meta"]
assert meta["PhysicsSettingCount"]==len(settings)
assert [s["Id"] for s in settings]==[p["Id"] for p in meta["PhysicsDictionary"]]
for what,key in [("Input","TotalInputCount"),("Output","TotalOutputCount"),("Vertices","VertexCount")]:
    assert sum(len(s[what]) for s in settings)==meta[key]
outputs=set()
for s in settings:
    assert all(x["Source"]["Id"] in axes for x in s["Input"])
    for x in s["Output"]:
        dest=x["Destination"]["Id"]
        assert dest in axes and dest not in outputs and 0<x["VertexIndex"]<len(s["Vertices"])
        outputs.add(dest)
assert len(outputs)==26 and {"ParamAhoge","ParamAhogeTip"}<=outputs
print("PSD", stack.size, len(stack), "layers", sum(l.visible for l in stack), "visible",
      len(axes), "parameters",len(settings),"physics chains",len(outputs),"outputs PASS")

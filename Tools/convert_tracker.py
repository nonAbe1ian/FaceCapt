"""One-off build tool for Google's Face Landmarker v1 .task archive.
Only model tensors enter this program. The macOS application just uses Core ML.
See ThirdParty/MediaPipe for provenance and the Apache 2 license.
"""
import hashlib
from pathlib import Path
import zipfile

import coremltools as ct
from coremltools.converters.mil import Builder as mb
import numpy as np
import tflite as tf

TASK = Path("Build/ml/face_landmarker.task")
SHA256 = "64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff"
assert hashlib.sha256(TASK.read_bytes()).hexdigest() == SHA256
OPS = {v: k for k, v in vars(tf.BuiltinOperator).items() if isinstance(v, int)}
TYPES = {tf.TensorType.FLOAT16: np.float16, tf.TensorType.FLOAT32: np.float32,
         tf.TensorType.INT32: np.int32}
TARGET = ct.target.macOS14


def options(node, option_type):
    table = node.BuiltinOptions()
    obj = option_type()
    obj.Init(table.Bytes, table.Pos)
    return obj


class Graph:
    def __init__(self, component):
        with zipfile.ZipFile(TASK) as archive:
            self.model = tf.Model.GetRootAsModel(archive.read(component + ".tflite"))
        self.graph = self.model.Subgraphs(0)
        self.nodes = [self.graph.Operators(i) for i in range(self.graph.OperatorsLength())]

    def name(self, node):
        return OPS[self.model.OperatorCodes(node.OpcodeIndex()).BuiltinCode()]

    def constant(self, idx):
        item = self.graph.Tensors(idx)
        shape = tuple(item.ShapeAsNumpy()) if item.ShapeLength() else ()
        buf = self.model.Buffers(item.Buffer()).DataAsNumpy()
        array = buf.view(TYPES[item.Type()]).reshape(shape)
        return array.astype(np.float32) if item.Type() == tf.TensorType.FLOAT16 else array


def mesh_model():
    g = Graph("face_landmarks_detector")

    @mb.program(input_specs=[mb.TensorSpec(shape=(1, 3, 256, 256))], opset_version=TARGET)
    def program(face):
        v = {0: face}
        for node in g.nodes:
            key, out = g.name(node), node.Outputs(0)
            if out in (471, 474, 475):
                continue  # tongue-out head is not used by this rig
            if key == "DEQUANTIZE":
                v[out] = g.constant(node.Inputs(0))
                continue
            x = v[node.Inputs(0)]
            if key in ("CONV_2D", "DEPTHWISE_CONV_2D"):
                dw = key.startswith("DEPTH")
                op = options(node, tf.DepthwiseConv2DOptions if dw else tf.Conv2DOptions)
                assert op.FusedActivationFunction() == 0
                w = v[node.Inputs(1)].transpose((3, 0, 1, 2) if dw else (0, 3, 1, 2))
                y = mb.conv(x=x, weight=w.copy(), bias=v[node.Inputs(2)],
                            strides=[op.StrideH(), op.StrideW()],
                            pad_type="same" if op.Padding() == tf.Padding.SAME else "valid",
                            dilations=[op.DilationHFactor(), op.DilationWFactor()],
                            groups=w.shape[0] if dw else 1)
            elif key == "PRELU":
                y = mb.prelu(x=x, alpha=v[node.Inputs(1)].ravel())
            elif key == "ADD":
                y = mb.add(x=x, y=v[node.Inputs(1)])
            elif key == "MAX_POOL_2D":
                op = options(node, tf.Pool2DOptions)
                y = mb.max_pool(x=x, kernel_sizes=[op.FilterHeight(), op.FilterWidth()],
                                strides=[op.StrideH(), op.StrideW()],
                                pad_type="same" if op.Padding() == tf.Padding.SAME else "valid")
            elif key == "PAD":
                p = g.constant(node.Inputs(1))
                assert p.sum() == p[3, 1] == x.shape[1]
                y = mb.concat(values=[x, mb.mul(x=x, y=0.)], axis=1)
            else:
                raise ValueError(key)
            v[out] = y
        return (mb.reshape(x=v[473], shape=(1, 1434), name="landmarks"),
                mb.reshape(x=mb.sigmoid(x=v[472]), shape=(1, 1), name="presence"))

    return program, ct.ImageType(name="face", shape=(1, 3, 256, 256), scale=1 / 255.0,
                                 color_layout=ct.colorlayout.RGB)


def expression_model():
    g = Graph("face_blendshapes")
    w = {n.Outputs(0): g.constant(n.Inputs(0)) for n in g.nodes if g.name(n) == "DEQUANTIZE"}
    convs = [n for n in g.nodes if g.name(n) == "CONV_2D"]
    assert len(convs) == 19
    # The 1x1 TFLite convolutions are shared linear maps on the last axis.
    # Make the eight normalization layers explicit to avoid FP16 cancellation.
    def linear(x, index):
        node = convs[index]
        weights = w[node.Inputs(1)][:, 0, 0, :]
        bias = w[node.Inputs(2)]
        y = mb.linear(x=x, weight=weights, bias=bias)
        activation = options(node, tf.Conv2DOptions).FusedActivationFunction()
        assert activation in (0, 1)
        return mb.relu(x=y) if activation == 1 else y

    def swap(x):
        return mb.transpose(x=x, perm=[0, 2, 1])

    @mb.program(input_specs=[mb.TensorSpec(shape=(1, 146, 2))], opset_version=TARGET)
    def program(points):
        # Per-face centering and scaling are done in Swift before the FP16 step.
        x = linear(swap(points), 0)
        x = linear(swap(x), 1)
        x = mb.concat(values=[g.constant(49).reshape(1, 1, 64), x], axis=1)
        for i in range(8):
            normalized = mb.layer_norm(x=x, axes=[-1], gamma=g.constant(57-i),
                                       beta=np.zeros(64, dtype=np.float32), epsilon=float(g.constant(61)))
            y = swap(normalized) if i % 2 == 0 else normalized
            y = linear(linear(y, 2+i*2), 3+i*2)
            x = mb.add(x=x, y=swap(y) if i % 2 == 0 else y)
        token = mb.slice_by_index(x=x, begin=[0, 0, 0], end=[1, 1, 64])
        return mb.reshape(x=mb.sigmoid(x=linear(token, 18)), shape=(1, 52), name="scores")
    return program, ct.TensorType(name="points", shape=(1, 146, 2), dtype=np.float32)


def export(name, fn):
    program, input_type = fn()
    model = ct.convert(program, inputs=[input_type], minimum_deployment_target=TARGET,
                       compute_precision=ct.precision.FLOAT16, convert_to="mlprogram",
                       skip_model_load=True)
    model.author = "MediaPipe / Google"
    model.license = "Apache-2.0"
    model.short_description = f"{name} from face_landmarker float16/1, converted for FaceCapt."
    model.user_defined_metadata["source_sha256"] = SHA256
    model.save(f"Resources/{name}.mlpackage")


if __name__ == "__main__":
    export("FaceMesh", mesh_model)
    export("Expression", expression_model)

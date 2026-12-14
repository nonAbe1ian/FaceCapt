# VirtualCamera4Mac

[VirtualCamera4Mac v0.0.7](https://github.com/m96-chan/VirtualCamera4Mac/releases/tag/v0.0.7) by m96-chan, Apache-2.0. FaceCapt uses its CMIO device UID, format convention and sink ownership semantics. [Producer reference](https://github.com/m96-chan/VirtualCamera4Mac/blob/main/Sources/Producer/VirtualCameraSink.swift).

The supplied producer is a separate Swift implementation. Changes relative to the reference include stream-direction validation, a bounded Metal/IOSurface pool, backpressure, lifecycle and idle-pose handling. The signed and notarized extension remains in the unmodified companion app. It is installed separately and is never embedded in the FaceCapt application. Upstream zip SHA-256 `d8423ec46f861918a647a9ef8624aae2ef8e4d528ca4bc85d8cdfae3334de0b5`.

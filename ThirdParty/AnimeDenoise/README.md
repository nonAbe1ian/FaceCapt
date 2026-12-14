# gpt-anime-denoise

[Release v1.5.0](https://github.com/CXP-2024/gpt-anime-denoise/releases/tag/v1.5.0) by CXP-2024. MIT. The source archive includes the upstream denoise.py and requirements.txt for offline preparation of the painted textures. Upstream release ZIP SHA-256 `69744d8138a8cd1d46762f3f97d234a80932393380a9eac9d95c404999ddbe56`. No examples or model weights are included.

To reproduce the preparation, use the [Real-ESRGAN anime 6B weights](https://github.com/xinntao/Real-ESRGAN/releases/tag/v0.2.2.4) subject to [their license](https://github.com/xinntao/Real-ESRGAN/blob/master/LICENSE). The tool verifies SHA-256 `f872d837d3c90ed2e05227bed711af5671a6fd1c9f7d7e91c911a61f155e99da` before use. No denoising network is loaded at runtime.

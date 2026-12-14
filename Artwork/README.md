# 达妮娅 · 蓝铃午梦

这个目录收录模型生成器读取的八张处理后图像。三张头部图像提供基准、闭眼圆唇和笑眼张口差分。[其余五张](Extension/Processed)提供上身、衣物补画、手型、双手比心和袖子。立绘和动作差分使用 GPT Image 制作，并经过离线纹理处理。

运行 `Tools/make-model.sh --layers` 可生成图层和模型，详见[构建说明](../README.md#重制角色模型)。若要从自己的原始图像开始去噪，需另备 `Artwork/Original` 下同名的三张头部图像与 `Artwork/Extension` 下同名的五张扩画，再运行 `Tools/denoise.sh`。该步骤会替换工作目录里的八张处理后图像。

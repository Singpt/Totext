# 本地视频音频转文本使用说明

## 运行前提

- Linux 环境。
- Python 环境已安装 `faster-whisper`。
- 系统 PATH 中有 `ffmpeg`，或 Python 环境中安装 `imageio-ffmpeg` 作为兜底。
- 模型首次使用时需要联网下载；下载完成后可离线运行。

## 单个文件转写

在项目根目录执行：

```bash
HF_HOME=/tmp/totext_hf ./scripts/transcribe_batch.sh \
  --input /path/to/input.mp4 \
  --output-dir ./output \
  --model base \
  --language zh \
  --device cpu \
  --compute-type int8 \
  --beam-size 1
```

脚本会生成同名的 `.txt` 和 `.md` 文件，并在输出目录写入日志与汇总报告。

英文文件将 `--language zh` 改为 `--language en`；混合语言可省略该参数，让模型自动识别。

## 模型与硬件建议

- CPU：优先使用 `int8`，资源占用较低。
- NVIDIA GPU：可使用 CUDA，并根据显存选择模型和计算类型。
- `tiny`、`base` 适合快速处理；更大模型通常精度更好，但需要更多内存、显存和时间。
- 模型缓存目录由 `HF_HOME` 控制，建议使用持久化目录，避免重复下载。

## 隐私边界

音视频和转写内容只在本机处理，不上传到外部转写服务。首次下载模型属于外部网络访问，完成后可以断网使用。

## 当前已验证

项目样例 `data/data1.mp4` 已成功生成 TXT、Markdown、日志和汇总文件。

## 尚未覆盖

- 正式中英文对照验收样本及准确率指标。
- 超长文件、损坏文件和不支持格式的专项测试。
- 同名输出文件的覆盖策略。
- 中断恢复和失败重试。

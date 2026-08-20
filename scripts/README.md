# 本地转写脚本（最小可运行版）

## 目标
支持在 Linux（WSL）下离线处理音频/视频文件，生成：
- `文件名.txt`
- `文件名.md`

不上传原始内容；前置链路是：
`ffmpeg -> faster-whisper -> 输出`.

## 文件说明
- `transcribe_batch.sh`：Linux 入口（当前默认执行路径）
- `faster_whisper_runner.py`：转写执行器（使用 `faster-whisper` Python API）。

## 前置依赖
1. Linux 下可用 `ffmpeg`（在 PATH）
2. Python 3.9+，且可执行 `python3`
3. 安装依赖：`faster-whisper`
4. 若系统无 `ffmpeg`，可用 `imageio-ffmpeg` 兜底（脚本会自动检测）
4. 本地可用模型（首次会自动下载到默认缓存）

## 快速执行
### 1）先做环境预检（建议先执行）
```bash
cd /home/singpt/mypro/Totext
./scripts/check_prerequisites.sh
```

预检通过后会输出各项检测结果；任意失败返回码非 0。

#### 常见本地依赖安装命令（当前环境推荐）
```bash
UV_CACHE_DIR=/tmp/uvcache uv pip install --python /home/singpt/.venv/bin/python --no-cache-dir faster-whisper imageio-ffmpeg
```

说明：
- 若系统有 `ffmpeg`，会优先使用 PATH 中命令
- 若无 PATH 中 `ffmpeg`，脚本会尝试读取 `imageio-ffmpeg` 提供的内置二进制

### 2）开始转写（Linux 默认）
```bash
cd /home/singpt/mypro/Totext
./scripts/transcribe_batch.sh --input "/path/to/demo.mp4" --output-dir "/path/to/out" --model base --language auto --device cuda
```

目录批量（含子目录）：
```bash
./scripts/transcribe_batch.sh --input "/path/to/videos" --recurse
```

## 参数说明（当前版本）
#### Linux 版参数
- `--input`：文件或目录（必填）
- `--output-dir`：输出目录，不填则默认 `输入目录/totext_output` 或文件所在目录
- `--model`：模型名，默认 `base`
- `--language`：`auto|zh|en`
- `--device`：`cuda|cpu|auto`
- `--compute-type`：`float16`、`int8` 等
- `--beam-size`：转写精度/速度参数，默认 `5`
- `--compute-type` 在 CPU 下建议优先 `int8` 或 `float32`，默认 `float16` 仅建议 GPU 场景。
- `--recurse`：输入是目录时是否递归
- `--overwrite`：允许覆盖同名输出
- `--keep-temp`：保留 ffmpeg 临时 wav
- `--backend`：当前仅 `faster-whisper`（`whispercpp` 为后续扩展位）

### 常见故障排查
- 先跑：`./scripts/check_prerequisites.sh`
- 预检显示 `faster-whisper` 失败时，执行：`pip install faster-whisper`
- 如果 `ffmpeg` 失败，安装 FFmpeg 并确认 `ffmpeg` 已加入 PATH

## 约定与输出
- 成功文件输出：
  - `xxx.txt`
  - `xxx.md`
- 日志：`OutputDir/totext_batch.log`
- 失败项会记录到日志，并返回码非 0

## 下一步
- 若你要走 `whisper.cpp` 路线，可继续把 `-Backend` 的切换与参数映射补齐，当前版本先稳定 faster-whisper 路线。

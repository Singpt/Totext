# 本地转写脚本（最小可运行版）

## 目标
支持在 Windows 下离线处理音频/视频文件，生成：
- `文件名.txt`
- `文件名.md`

不上传原始内容；前置链路是：
`ffmpeg -> faster-whisper -> 输出`.

## 文件说明
- `transcribe_batch.ps1`：主脚本，支持目录/文件、批量、日志、失败重试记录。
- `faster_whisper_runner.py`：转写执行器（使用 `faster-whisper` Python API）。

## 前置依赖
1. Windows 下可用 `ffmpeg`（在 PATH）
2. Python 3.9+，且可执行 `python`
3. 安装依赖：`pip install faster-whisper`
4. 本地可用模型（首次会自动下载到默认缓存）

## 快速执行
### 1）先做环境预检（建议先执行）
```powershell
cd D:\your\project\Totext
powershell -ExecutionPolicy Bypass -File .\scripts\check_prerequisites.ps1
```

预检通过后会输出各项检测结果；任意失败返回码非 0。

### 2）开始转写
```powershell
cd D:\your\project\Totext
powershell -ExecutionPolicy Bypass -File .\scripts\transcribe_batch.ps1 `
  -InputPath "D:\videos\demo.mp4" `
  -OutputDir "D:\videos\out" `
  -Model "base" `
  -Language auto `
  -Device cuda
```

目录批量（含子目录）：
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\transcribe_batch.ps1 `
  -InputPath "D:\videos\待转写" `
  -Recurse
```

## 参数说明（当前版本）
- `-InputPath`：文件或目录（必填）
- `-OutputDir`：输出目录，不填则默认 `输入目录/totext_output` 或文件所在目录
- `-Model`：模型名，默认 `base`
- `-Language`：`auto|zh|en`
- `-Device`：`cuda|cpu|auto`
- `-ComputeType`：`float16`、`int8` 等
- `-BeamSize`：转写精度/速度参数，默认 `5`
- `-Recurse`：输入是目录时是否递归
- `-Overwrite`：允许覆盖同名输出
- `-KeepTemp`：保留 ffmpeg 临时 wav
- `-Backend`：当前仅 `faster-whisper`（`whispercpp` 为后续扩展位）

### 常见故障排查
- 先跑：`powershell -ExecutionPolicy Bypass -File .\scripts\check_prerequisites.ps1`
- 预检显示 `faster-whisper` 失败时，执行：`pip install faster-whisper`
- 如果 `ffmpeg` 失败，安装 FFmpeg 并确认 `ffmpeg` 已加入 PATH

## 约定与输出
- 成功文件输出：
  - `xxx.txt`
  - `xxx.md`
- 日志：`OutputDir\\totext_batch.log`
- 失败项会记录到日志，并返回码非 0

## 下一步
- 若你要走 `whisper.cpp` 路线，可继续把 `-Backend` 的切换与参数映射补齐，当前版本先稳定 faster-whisper 路线。

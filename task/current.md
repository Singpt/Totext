# 当前任务

## 目标
按“先检查前置条件，再执行”的方式推进自动化转写路线，先落地：
- `ffmpeg` 抽音频
- `whisper.cpp` / `faster-whisper` 本地转写
- `txt`/`md` 批处理脚本
- 仅面向 Linux（不做 Windows 版本），支持中文与英文

本阶段核心目标是把转写脚本做成可复用最小可交付（MVP），先不做 GUI 与 exe 打包。

核心原则：优先复用成熟轮子，不要重写同类能力。若存在可复用实现，优先封装调用而非重构流程。

## 已确认事实
- 已有初版脚本骨架（Python + Linux Shell），执行路径仅 Linux。
- 已确定约束：
  - 不将音视频上传到外部服务
  - 本地优先离线推理（API Key 仅作为可选能力，不作为默认路径）
  - 输出格式 `txt`、`md`
  - 先支持 Linux（当前执行平台）
  - 语言：中文、英文
- 宿主机资源核验完成：
  - CPU：`AMD Ryzen 7 8845H`，8 核 16 线程，最高约 `3801MHz`
  - Memory：`32GB`（报告约 `31.29GiB` 可用）
  - GPU：`NVIDIA GeForce RTX 4060 Laptop GPU`（`8188MiB`）
  - 硬盘：`KINGSTON OM8PGP41024N-A0`，NVMe，系统盘剩余约 `61.7GiB`
  - OS：`Windows 11 x64`（内部版本 `10.0.26200`）；本任务在 Linux 侧执行

## 合理推断
- 该配置适合先用 `faster-whisper` 的 `base/small` 做主链路；必要时再做 `medium`/`large` 的压测后决策。
- 在无现有代码前提下，先构建脚本最小闭环最省时：抽音频 + 转写 + 产出 `txt/md` + 日志。

## 关键前置条件检查（已执行）
- [x] 硬件可行性：通过
- [x] 需求边界理解：通过（离线、中文/英文、Linux、txt/md）
- [x] 项目基线确认：通过（已有脚本骨架，Linux 路线已接管）
- [x] ffmpeg 安装与 PATH：`ffmpeg` 可用（缺省 PATH 不存在时通过 `imageio-ffmpeg` 兜底）
- [x] `faster-whisper` 或 `whisper.cpp` 可执行链路验证：已在当前执行环境装好 `faster-whisper`
- [x] 模型文件下载与缓存目录权限（在 `HF_HOME=/tmp/totext_hf` 下已验证）

### 阶段 0 复用检查记录
- 本地仓库扫描命令：
  - `rg -n --files | rg -i "transcrib|whisper|asr|subtitle|speech|ffmpeg|extract|audio|video"`
- 命中结果：
  - `scripts/faster_whisper_runner.py`
  - `scripts/transcribe_batch.sh`
- 结论：当前仓库内无可直接复用的成熟现成转写引擎实现；保留当前轻量脚本链路，仍按“不造轮子，最小封装复用库能力”执行。

## 任务拆解（当前执行目标）
1. 复用评估（本地仓库与社区方案）：完成（无可直接接入成熟转写应用，保留轻量轮子封装方案）
2. 建立输入规范与任务边界（单文件/目录、支持后缀、失败退避）
3. 实现抽音频能力（音频标准化与临时文件生命周期）
4. 实现转写执行器接口（主后端可用轮子优先，保留兜底方案）
5. 输出模块（`txt` 与 `md`，含同名输出规则）
6. 建立失败日志与重试策略
7. 输出本地验证报告（中文 + 英文各 1 个样例）

## 高影响决策（待确认）
0. 第一阶段是否采用“先搜现成项目再开发”：已默认同意
1. 第一版默认引擎：`faster-whisper` 还是 `whisper.cpp`
2. 是否允许并行处理多个文件
3. `.md` 是否默认写入时间戳
4. 是否要求“无 Python 环境”兼容（若是，`whisper.cpp` 权重优先）
5. 模型更新策略：内置下载脚本 vs 用户手工下载后放置

## 当前 SOP
详见 [`docs/sop_transcription_batch.md`](docs/sop_transcription_batch.md)（Linux-only）。

## SOP 执行状态（当前）
- 当前阶段：阶段 D（结果归档与复盘）
- 已完成：
  - 阶段 0 复用扫描（未见可直接接入成熟转写应用）
  - 阶段 A 脚本与文档能力已落地
  - 阶段 A 依赖补齐（`faster-whisper`、`imageio-ffmpeg` 安装并可识别）
  - 阶段 B 预处理样例链路：`data1.mp4` 抽音频成功
  - 阶段 C 转写执行链路：`data1.mp4` 成功生成 `data1.txt/md`
- 已完成子项：
  - 新增 Linux 预检脚本：`scripts/check_prerequisites.sh`
  - 新增 Linux 批处理脚本：`scripts/transcribe_batch.sh`
  - 新增输出说明文档：`scripts/README.md`
- 未完成：
  - 阶段 D 结果归档与复盘（待补充质量标准与异常归档）

### 阶段 A 执行记录
- 本地目录：`/home/singpt/mypro/Totext`
- 预检结论：`已通过`（`ffmpeg`、`faster-whisper` 均可用）
- 说明：已锁定 Linux-only 执行方案；进入阶段 B/C

### 已执行（阶段 A）快照
- 2026-08-20：`./scripts/check_prerequisites.sh` 输出 `ffmpeg FAIL / faster-whisper FAIL`（`python3 PASS`），返回码 `1`
- 2026-08-20：`./scripts/transcribe_batch.sh --input /tmp/totext_test/input.txt --output-dir /tmp/totext_test/out` → `ffmpeg not found in PATH.`
- 2026-08-20：`UV_CACHE_DIR=/tmp/uvcache uv pip install --python /home/singpt/.venv/bin/python --no-cache-dir faster-whisper` → 安装 `faster-whisper==1.2.1` 成功
- 2026-08-20：`UV_CACHE_DIR=/tmp/uvcache uv pip install --python /home/singpt/.venv/bin/python --no-cache-dir imageio-ffmpeg` → 安装 `imageio-ffmpeg==0.6.0` 成功，提供本地 `ffmpeg` 二进制
- 2026-08-20：`HF_HOME=/tmp/totext_hf ./scripts/check_prerequisites.sh /tmp/totext_hf /tmp/totext_output` 输出 `ffmpeg PASS / faster-whisper PASS`，返回码 `0`，`SUMMARY=READY`
- 说明：当前执行环境缺少系统 `pip/ensurepip`，采用 uv + `imageio-ffmpeg` 兜底后，完成 Step A；
- 2026-08-20：`HF_HOME=/tmp/totext_hf ./scripts/transcribe_batch.sh --input /home/singpt/mypro/Totext/data/data1.mp4 --output-dir /tmp/totext_batch_out --model base --language zh --device cpu --beam-size 1 --compute-type int8` 首次尝试 `float16` 下载模型后失败；调整为 `int8` 后成功
- 2026-08-20：`/tmp/totext_batch_out/data1.txt` 与 `data1.md` 已成功生成

### 阶段 A 要执行的命令（你执行后返回输出）
```bash
./scripts/check_prerequisites.sh /tmp/totext_hf /tmp/totext_output
```

### 阶段 A 通过标准
- `SUMMARY=READY`
- ffmpeg、python3、faster-whisper、输出目录可写项为 `PASS`

## 验收目标（本阶段）
- 脚本能离线处理 `video|audio` 输入，并生成 `txt`/`md`
- 有清晰错误码、日志和重试记录
- 输出目录和命名规则可重复执行且可追溯
- 关键依赖、环境与假设在文档中明确

## 任务完成复盘规则（每完成一项后）
- 本任务清单：在 SOP 中标记已完成项
- 下一步：补齐未完成项并确认输入条件是否变化
- 风险登记：把异常、缺口和未决决策逐条列入 `未决问题` 节

## 未决问题（待你确认）
- 复用策略：若命中可复用实现，是否接受其许可/体积/更新成本并替换部分逻辑
- 输入文件的最大时长/体积阈值
- 允许的最大并发数（默认建议 1）
- `md` 是否保留逐段时间码
- 是否允许覆盖已存在输出文件（默认建议不覆盖并写入冲突文件名）
- 质检标准：中文/英文是否采用人工抽检比例或 WER 阈值

## 完成记录（更新中）
- 已完成：脚本与文档基础骨架落地
- 已完成：阶段0复用扫描确认
- 已完成：阶段A 本地脚本能力补齐
- 未完成：阶段B+阶段C+阶段D本机实测验证（样例未提供）
- 今日新增产物：
  - [`scripts/transcribe_batch.sh`](scripts/transcribe_batch.sh)
  - [`scripts/check_prerequisites.sh`](scripts/check_prerequisites.sh)
  - [`scripts/faster_whisper_runner.py`](scripts/faster_whisper_runner.py)
  - [`scripts/README.md`](scripts/README.md)
- 下轮动作：
  - 在 Linux 环境执行一次端到端示例（中文/英文各一条）
  - 先执行预检脚本 `scripts/check_prerequisites.sh`，通过后再跑 Linux 转写脚本
  - 根据你当前可用模型与显存结果，微调 `model`/`beam-size` 参数
  - 阶段 B/C：样例文件归档并写入摘要
## 本轮 SOP 执行记录

- 阶段 D 已完成：已将 `data1` 的转写结果和批处理日志归档到 `output/`。
- 已归档文件：`data1.txt`、`data1.md`、`totext_batch.log`、`totext_batch_summary.txt`。
- 已确认：样例 `data1.mp4` 可通过本地 `ffmpeg` + `faster-whisper` 完成中文转写，当前 CPU 配置使用 `int8` 可运行。
- 未完成：尚未建立正式测试样本集，尚未覆盖英文、长视频、批量多文件、异常输入和 GPU 路径。
- 下一步：阶段 E，完善可重复运行的验收与发布说明；如需继续开发，优先补测试样本和参数文档。
- 阶段 E 已完成：已整理 Linux-only 发布前使用说明、离线运行边界、模型与硬件建议及当前验收范围，见 `docs/usage.md`。
- 当前版本状态：核心样例链路可用，但仍不是完整发布版；准确率基线、异常输入、重名覆盖和断点恢复尚未验收。
- 后续若继续开发：先补固定中英文验收样本，再处理输出冲突和失败恢复策略。

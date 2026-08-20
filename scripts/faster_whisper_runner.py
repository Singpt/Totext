#!/usr/bin/env python3
"""Totext 本地转写运行器（v1）.

输入：
  --audio: wav 文件路径（脚本会传入标准化后的单声道16k采样音频）
  --model: faster-whisper 模型名或模型目录
  --language: zh / en / auto
输出：
  txt / md 文件
"""

from __future__ import annotations

import argparse
import os
from pathlib import Path


def parse_args():
    p = argparse.ArgumentParser()
    p.add_argument("--audio", required=True)
    p.add_argument("--model", default="base")
    p.add_argument("--language", default="auto", choices=["auto", "zh", "en"])
    p.add_argument("--device", default="cuda", choices=["cpu", "cuda", "auto"])
    p.add_argument("--compute-type", dest="compute_type", default="float16")
    p.add_argument("--beam-size", dest="beam_size", type=int, default=5)
    p.add_argument("--txt-output", required=True)
    p.add_argument("--md-output", required=True)
    p.add_argument("--source", required=True, help="原始输入文件路径（用于 md 元信息）")
    return p.parse_args()


def seconds_to_mmss(seconds: float) -> str:
    m, s = divmod(int(seconds), 60)
    return f"{m:02d}:{s:02d}"


def main():
    args = parse_args()

    try:
        from faster_whisper import WhisperModel
    except Exception as exc:
        raise RuntimeError("未安装 faster-whisper Python 包，请先 pip install faster-whisper") from exc

    if args.device == "auto":
        args.device = "cuda"

    model = WhisperModel(
        args.model,
        device=args.device,
        compute_type=args.compute_type,
    )

    segments, _ = model.transcribe(
        args.audio,
        language=None if args.language == "auto" else args.language,
        beam_size=args.beam_size,
        without_timestamps=False,
    )

    lines = []
    for seg in segments:
        text = (seg.text or "").strip()
        if not text:
            continue
        lines.append((seg.start, seg.end, text))

    txt_path = Path(args.txt_output)
    md_path = Path(args.md_output)
    txt_path.parent.mkdir(parents=True, exist_ok=True)
    md_path.parent.mkdir(parents=True, exist_ok=True)

    txt_path.write_text("\n".join(t for _, _, t in lines), encoding="utf-8")
    md_lines = [
        f"# 转写结果",
        "",
        f"- 源文件：{args.source}",
        f"- 模型：{args.model}",
        f"- 设备：{args.device}",
        f"- 语言：{args.language}",
        "",
        "## 分段文本",
        "",
    ]
    for start, end, text in lines:
        md_lines.append(f"- **{seconds_to_mmss(start)} ~ {seconds_to_mmss(end)}**  {text}")
    md_lines.append("")
    md_path.write_text("\n".join(md_lines), encoding="utf-8")


if __name__ == "__main__":
    main()

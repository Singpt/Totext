#!/usr/bin/env bash

set -euo pipefail

MODEL_CACHE_DIR="${1:-${HF_HOME:-${XDG_CACHE_HOME:-$HOME/.cache}/huggingface}}"
OUTPUT_DIR="${2:-$HOME/TotextBatchOutput}"

resolve_python_bin() {
  local candidates=()
  local py

  if [[ -n "${TOTEXT_PYTHON_BIN:-}" ]]; then
    candidates+=("$TOTEXT_PYTHON_BIN")
  fi
  if [[ -x "$HOME/.venv/bin/python" ]]; then
    candidates+=("$HOME/.venv/bin/python")
  fi
  if command -v python3 >/dev/null 2>&1; then
    candidates+=("$(command -v python3)")
  fi

  for py in "${candidates[@]}"; do
    if [[ -x "$py" ]]; then
      echo "$py"
      return 0
    fi
  done
  return 1
}

resolve_ffmpeg_path() {
  local fallback_ffmpeg

  if command -v ffmpeg >/dev/null 2>&1; then
    command -v ffmpeg
    return 0
  fi

  if [[ -n "${PYTHON_BIN:-}" ]]; then
    fallback_ffmpeg="$("$PYTHON_BIN" -c "from imageio_ffmpeg import get_ffmpeg_exe; print(get_ffmpeg_exe())" 2>/dev/null || true)"
    fallback_ffmpeg="$(echo "$fallback_ffmpeg" | tr -d '\r')"
    if [[ -x "$fallback_ffmpeg" ]]; then
      echo "$fallback_ffmpeg"
      return 0
    fi
  fi
  return 1
}

if [[ -n "${TOTEXT_PYTHON_BIN:-}" ]] && [[ -x "$TOTEXT_PYTHON_BIN" ]]; then
  PYTHON_BIN="$TOTEXT_PYTHON_BIN"
else
  PYTHON_BIN="$(resolve_python_bin || true)"
fi

pass=true

result() {
  local name="$1"
  local ok="$2"
  local info="${3:-}"
  if [[ "$ok" == "true" ]]; then
    if [[ -n "$info" ]]; then
      printf '%-24s PASS - %s\n' "$name" "$info"
    else
      printf '%-24s PASS\n' "$name"
    fi
  else
    if [[ -n "$info" ]]; then
      printf '%-24s FAIL - %s\n' "$name" "$info"
    else
      printf '%-24s FAIL\n' "$name"
    fi
    pass=false
  fi
}

ffmpeg_path="$(resolve_ffmpeg_path || true)"
result "ffmpeg in PATH" "$([[ -n "$ffmpeg_path" ]] && echo true || echo false)" "$ffmpeg_path"

if command -v python3 >/dev/null 2>&1; then
  python_path="$(command -v python3)"
else
  python_path=""
fi
result "python3 in PATH" "$([[ -n "$python_path" ]] && echo true || echo false)" "$python_path"

fw_ok=false
if [[ -n "${PYTHON_BIN:-}" ]]; then
  if "$PYTHON_BIN" -c "import faster_whisper; print('ok')" >/dev/null 2>&1; then
    fw_ok=true
  fi
fi
result "faster-whisper import" "$fw_ok"

cuda_ok=false
out=""
if [[ -n "${PYTHON_BIN:-}" ]]; then
  out="$("$PYTHON_BIN" -c "import torch; print('cuda' if torch.cuda.is_available() else 'cpu')" 2>/dev/null | tr -d '[:space:]' || true)"
  if [[ "$out" == "cuda" || "$out" == "cpu" ]]; then
    cuda_ok=true
  else
    out=""
  fi
fi
result "torch cuda check" "$cuda_ok" "$out"

nvidia_ok=true
nvidia_out="(nvidia-smi unavailable)"
if command -v nvidia-smi >/dev/null 2>&1; then
  nvidia_out="$(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader 2>/dev/null | head -n 1 | tr -d '\r' || true)"
  if [[ -z "$nvidia_out" ]]; then
    nvidia_out="(not detected in this env)"
  fi
fi
result "nvidia-smi" "$nvidia_ok" "$nvidia_out"

mkdir -p "$MODEL_CACHE_DIR"
if touch "$MODEL_CACHE_DIR/.totext_write_test" && rm -f "$MODEL_CACHE_DIR/.totext_write_test"; then
  model_cache_ok=true
else
  model_cache_ok=false
fi
result "model cache writable" "$model_cache_ok" "$MODEL_CACHE_DIR"

mkdir -p "$OUTPUT_DIR"
if touch "$OUTPUT_DIR/.totext_write_test" && rm -f "$OUTPUT_DIR/.totext_write_test"; then
  output_ok=true
else
  output_ok=false
fi
result "output dir writable" "$output_ok" "$OUTPUT_DIR"

if [[ "$pass" == true ]]; then
  printf 'SUMMARY=READY\n'
else
  printf 'SUMMARY=NOT_READY\n'
  exit 1
fi

#!/usr/bin/env bash

set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./scripts/transcribe_batch.sh --input <path> [options]

Core options:
  --input <path>          输入文件或目录（必填）
  --output-dir <path>     输出目录（默认：若输入是目录则为 input/totext_output，否则为输入文件目录）
  --model <name>          模型名，默认 base
  --language <auto|zh|en> 语言，默认 auto
  --device <cpu|cuda|auto> 设备，默认 cuda
  --compute-type <float16|float32|int8|int8_float16> 转写计算类型，默认 float16
  --beam-size <int>       beam size，默认 5
  --sample-rate <hz>      采样率，默认 16000
  --backend <faster-whisper|whispercpp> 当前仅支持 faster-whisper
  --recurse               目录输入时递归搜索
  --keep-temp             保留 ffmpeg 提取的中间 wav
  --overwrite             允许覆盖同名输出
  -h, --help             查看帮助

Example:
  ./scripts/transcribe_batch.sh --input "/data/media/demo.mp4" --output-dir "/data/out"
EOF
}

INPUT_PATH=""
OUTPUT_DIR=""
PYTHON_BIN=""
MODEL="base"
LANGUAGE="auto"
DEVICE="cuda"
COMPUTE_TYPE="float16"
BEAM_SIZE="5"
SAMPLE_RATE="16000"
RECURSE=false
KEEP_TEMP=false
OVERWRITE=false
BACKEND="faster-whisper"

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
      PYTHON_BIN="$py"
      return 0
    fi
  done
  return 1
}

resolve_ffmpeg_bin() {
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

while [[ $# -gt 0 ]]; do
  case "$1" in
    --input)
      INPUT_PATH="${2:?Missing value for --input}"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="${2:?Missing value for --output-dir}"
      shift 2
      ;;
    --model)
      MODEL="${2:?Missing value for --model}"
      shift 2
      ;;
    --language)
      LANGUAGE="${2:?Missing value for --language}"
      shift 2
      ;;
    --device)
      DEVICE="${2:?Missing value for --device}"
      shift 2
      ;;
    --compute-type)
      COMPUTE_TYPE="${2:?Missing value for --compute-type}"
      shift 2
      ;;
    --beam-size)
      BEAM_SIZE="${2:?Missing value for --beam-size}"
      shift 2
      ;;
    --sample-rate)
      SAMPLE_RATE="${2:?Missing value for --sample-rate}"
      shift 2
      ;;
    --backend)
      BACKEND="${2:?Missing value for --backend}"
      shift 2
      ;;
    --recurse)
      RECURSE=true
      shift
      ;;
    --keep-temp)
      KEEP_TEMP=true
      shift
      ;;
    --overwrite)
      OVERWRITE=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      if [[ -z "$INPUT_PATH" ]]; then
        INPUT_PATH="$1"
        shift
      else
        echo "Unknown argument: $1" >&2
        usage >&2
        exit 1
      fi
      ;;
  esac
done

if [[ -z "$INPUT_PATH" ]]; then
  echo "Input path is required (use --input)." >&2
  usage >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RUNNER="${SCRIPT_DIR}/faster_whisper_runner.py"

if [[ "$BACKEND" != "faster-whisper" ]]; then
  echo "Current backend supports only faster-whisper." >&2
  exit 1
fi

if ! resolve_python_bin; then
  echo "No usable python executable found." >&2
  exit 1
fi

if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
  echo "python executable not found: ${PYTHON_BIN}" >&2
  exit 1
fi

if ! "$PYTHON_BIN" -c "import faster_whisper" >/dev/null 2>&1; then
  echo "faster-whisper not available in python: ${PYTHON_BIN}" >&2
  exit 1
fi

FFMPEG_BIN="$(resolve_ffmpeg_bin || true)"
if [[ -z "$FFMPEG_BIN" ]]; then
  echo "ffmpeg not found in PATH." >&2
  exit 1
fi

if [[ ! -x "${FFMPEG_BIN}" ]]; then
  echo "ffmpeg is not executable: ${FFMPEG_BIN}" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 not found in PATH." >&2
  exit 1
fi

if [[ ! -f "$RUNNER" ]]; then
  echo "Runner script not found: $RUNNER" >&2
  exit 1
fi

if [[ -z "$OUTPUT_DIR" ]]; then
  if [[ -d "$INPUT_PATH" ]]; then
    OUTPUT_DIR="${INPUT_PATH%/}/totext_output"
  else
    OUTPUT_DIR="$(dirname "$INPUT_PATH")"
  fi
fi

mkdir -p "$OUTPUT_DIR"
LOG_FILE="${OUTPUT_DIR}/totext_batch.log"
touch "$LOG_FILE"

SUPPORTED_EXTENSIONS=(
  mp4 mkv mov flv avi rmvb webm m4v mpeg mpg ts
  wav mp3 m4a flac aac ogg opus amr aiff wma
)

is_supported_ext() {
  local ext="$1"
  for v in "${SUPPORTED_EXTENSIONS[@]}"; do
    if [[ "$ext" == "$v" ]]; then
      return 0
    fi
  done
  return 1
}

resolve_targets() {
  local input="$1"
  if [[ -d "$input" ]]; then
    if [[ "$RECURSE" == true ]]; then
      find "$input" -type f -print0
    else
      find "$input" -maxdepth 1 -type f -print0
    fi
  else
    if [[ -f "$input" ]]; then
      printf '%s\0' "$input"
    fi
  fi
}

get_unique_path() {
  local target="$1"
  if [[ "$OVERWRITE" == true || ! -e "$target" ]]; then
    printf '%s\n' "$target"
    return
  fi

  local dir name base ext idx candidate
  dir="$(dirname "$target")"
  name="$(basename "$target")"
  base="${name%.*}"
  if [[ "$name" == *.* ]]; then
    ext=".${name##*.}"
  else
    ext=""
  fi
  idx=1
  while true; do
    candidate="${dir}/${base}_${idx}${ext}"
    if [[ ! -e "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return
    fi
    idx=$((idx + 1))
  done
}

log_line() {
  local msg="$1"
  printf '[%s] %s\n' "$(date '+%F %T')" "$msg" | tee -a "$LOG_FILE"
}

temp_root="$(mktemp -d)"
cleanup() {
  if [[ "$KEEP_TEMP" == false && -n "${temp_root:-}" && -d "$temp_root" ]]; then
    rm -rf "$temp_root"
  fi
}
trap cleanup EXIT

mapfile -d '' -t raw_targets < <(resolve_targets "$INPUT_PATH")
if [[ "${#raw_targets[@]}" -eq 0 ]]; then
  echo "No file found under input: $INPUT_PATH" >&2
  exit 1
fi

targets=()
for path in "${raw_targets[@]}"; do
  ext="${path##*.}"
  ext="${ext,,}"
  if is_supported_ext "$ext"; then
    targets+=("$path")
  fi
done

if [[ "${#targets[@]}" -eq 0 ]]; then
  echo "No supported media file in input." >&2
  exit 1
fi

start_ts="$(date +%s)"
pass_count=0
fail_count=0
summary_file="${OUTPUT_DIR}/totext_batch_summary.txt"
> "$summary_file"

log_line "Input count: ${#targets[@]}, OutputDir: $OUTPUT_DIR, Model: $MODEL, Device: $DEVICE, Backend: $BACKEND"

for file in "${targets[@]}"; do
  base="$(basename "${file%.*}")"
  audio_file="${temp_root}/${base}_totext.wav"
  txt_target="${OUTPUT_DIR}/${base}.txt"
  md_target="${OUTPUT_DIR}/${base}.md"
  txt_out="$(get_unique_path "$txt_target")"
  md_out="$(get_unique_path "$md_target")"

  status="Success"
  item_error=""
  item_start="$(date +%s)"

  if "$FFMPEG_BIN" -y -i "$file" -vn -ac 1 -ar "$SAMPLE_RATE" -acodec pcm_s16le "$audio_file"; then
    :
  else
    status="Failed"
    item_error="ffmpeg failed for $file"
  fi

  if [[ "$status" == "Success" ]]; then
    if "$PYTHON_BIN" "$RUNNER" \
      --audio "$audio_file" \
      --model "$MODEL" \
      --language "$LANGUAGE" \
      --device "$DEVICE" \
      --compute-type "$COMPUTE_TYPE" \
      --beam-size "$BEAM_SIZE" \
      --txt-output "$txt_out" \
      --md-output "$md_out" \
      --source "$file"; then
      if [[ ! -s "$txt_out" || ! -s "$md_out" ]]; then
        status="Failed"
        item_error="output files missing after transcribe"
      fi
    else
      status="Failed"
      item_error="transcribe failed"
    fi
  fi

  elapsed=$(( $(date +%s) - item_start ))
  if [[ "$status" == "Success" ]]; then
    pass_count=$((pass_count + 1))
  else
    fail_count=$((fail_count + 1))
  fi

  printf '%s | %s | %ss | %s\n' "$file" "$status" "$elapsed" "$item_error" >> "$summary_file"
  log_line "${file} => ${status} ($elapsed s)"
done

total_count="${#targets[@]}"
duration=$(( $(date +%s) - start_ts ))
log_line "Done. Total: $total_count, Success: $pass_count, Failed: $fail_count, Duration: ${duration}s"

if [[ "$fail_count" -gt 0 ]]; then
  echo "Batch finished with failures. See $LOG_FILE and $summary_file"
  exit 1
fi

echo "Batch completed. Files: $pass_count success, $fail_count failed."
exit 0

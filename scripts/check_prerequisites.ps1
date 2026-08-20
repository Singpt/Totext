<#
环境前置检查脚本（阶段A）
检查项：ffmpeg、python、faster-whisper、GPU、磁盘空间、模型目录权限
#>

[CmdletBinding()]
param(
    [string]$ModelCacheDir = "",
    [string]$OutputDir = "$env:USERPROFILE\\TotextBatchOutput"
)

$ErrorActionPreference = "Stop"

function Write-Result {
    param([string]$Name, [bool]$Ok, [string]$Info = "")
    $status = if ($Ok) { "PASS" } else { "FAIL" }
    if ($Info -ne "") {
        Write-Host ("{0,-24} {1} - {2}" -f $Name, $status, $Info)
    } else {
        Write-Host ("{0,-24} {1}" -f $Name, $status)
    }
}

function Test-Command {
    param([string]$Command)
    return $null -ne (Get-Command $Command -ErrorAction SilentlyContinue)
}

$ffmpegPath = ""
function Resolve-FFmpegPath {
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    $link = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links\ffmpeg.exe"
    if (Test-Path $link) {
        return $link
    }
    return ""
}

$ffmpegPath = Resolve-FFmpegPath
$results = @{}
$allPass = $true

# 1) ffmpeg
$ffmpeg = -not [string]::IsNullOrWhiteSpace($ffmpegPath)
Write-Result "ffmpeg in PATH" $ffmpeg $ffmpegPath
$results["ffmpeg"] = $ffmpeg
$allPass = $allPass -and $ffmpeg

# 2) python
$python = Test-Command "python"
Write-Result "python in PATH" $python
$results["python"] = $python
$allPass = $allPass -and $python

# 3) faster-whisper import
$fwOk = $false
if ($python) {
    try {
        $out = & python -c "import faster_whisper; print('ok')" 2>$null
        $fwOk = ($out -eq "ok")
    } catch {
        $fwOk = $false
    }
}
Write-Result "faster-whisper import" $fwOk
$results["faster_whisper"] = $fwOk
$allPass = $allPass -and $fwOk

# 4) CUDA 可用性（可选）
$cudaOk = $false
if ($python) {
    try {
        $out = & python -c "import torch; print('cuda' if torch.cuda.is_available() else 'cpu')" 2>$null
        $cudaOk = ($LASTEXITCODE -eq 0) -and ($out -in @('cuda','cpu'))
    } catch {
        $cudaOk = $false
    }
}
Write-Result "torch cuda check" $cudaOk ("$out")
$results["cuda"] = $cudaOk

# 5) nvidia-smi（可选）
$nvidia = $false
if (Test-Command "nvidia-smi") {
    try {
        $nvidiaOut = & nvidia-smi --query-gpu=name,memory.total --format=csv,noheader 2>$null
        $nvidia = ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($nvidiaOut))
        if ($nvidia) {
            Write-Result "nvidia-smi" $true $nvidiaOut.Trim()
        } else {
            Write-Result "nvidia-smi" $false
        }
    } catch {
        Write-Result "nvidia-smi" $false
    }
} else {
    Write-Result "nvidia-smi" $false
}
$results["nvidia_smi"] = $nvidia

# 6) 模型缓存目录权限
if ([string]::IsNullOrWhiteSpace($ModelCacheDir)) {
    $ModelCacheDir = Join-Path $env:LOCALAPPDATA "huggingface"
}
try {
    New-Item -ItemType Directory -Force -Path $ModelCacheDir | Out-Null
    $testFile = Join-Path $ModelCacheDir ("__totext_write_test_{0}.txt" -f ([guid]::NewGuid().ToString("N")))
    "ok" | Out-File -FilePath $testFile -Encoding UTF8
    Remove-Item -Force $testFile
    $modelCacheOk = $true
} catch {
    $modelCacheOk = $false
}
Write-Result "model cache writable" $modelCacheOk ("$ModelCacheDir")
$results["model_cache"] = $modelCacheOk
$allPass = $allPass -and $modelCacheOk

# 7) 输出目录可写
try {
    New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
    $testFile = Join-Path $OutputDir "__totext_output_write_test.txt"
    "ok" | Out-File -FilePath $testFile -Encoding UTF8
    Remove-Item -Force $testFile
    $outDirOk = $true
} catch {
    $outDirOk = $false
}
Write-Result "output dir writable" $outDirOk ("$OutputDir")
$results["output_dir"] = $outDirOk
$allPass = $allPass -and $outDirOk

# 8) 生成摘要
$allPassText = if ($allPass) { "READY" } else { "NOT_READY" }
Write-Host ("SUMMARY={0}" -f $allPassText)

if (-not $allPass) {
    exit 1
}
exit 0

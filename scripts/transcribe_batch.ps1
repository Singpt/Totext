<#
SOP 执行入口（v1）
路线：ffmpeg 抽音频 + faster-whisper 本地转写
目标：生成 txt / md 输出，不上传到外部服务。

使用方法：
  powershell -ExecutionPolicy Bypass -File .\scripts\transcribe_batch.ps1 -InputPath "C:\video\demo.mp4"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$InputPath,

    [string]$OutputDir = "",
    [string]$Model = "base",
    [ValidateSet("auto", "zh", "en")]
    [string]$Language = "auto",
    [string]$Device = "cuda",
    [ValidateSet("float16", "float32", "int8", "int8_float16")]
    [string]$ComputeType = "float16",
    [int]$BeamSize = 5,
    [int]$SampleRate = 16000,
    [switch]$Recurse,
    [switch]$KeepTemp,
    [switch]$Overwrite,
    [ValidateSet("faster-whisper", "whispercpp")]
    [string]$Backend = "faster-whisper"
)

$ErrorActionPreference = "Stop"

$scriptRoot = $PSScriptRoot
$runner = Join-Path $scriptRoot "faster_whisper_runner.py"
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

$ffmpeg = Resolve-FFmpegPath

if ($OutputDir -eq "") {
    if (Test-Path -LiteralPath $InputPath -PathType Container) {
        $OutputDir = Join-Path $InputPath "totext_output"
    }
    else {
        $OutputDir = Split-Path -LiteralPath (Resolve-Path $InputPath) -Parent
    }
}

$logFile = Join-Path $OutputDir "totext_batch.log"
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

function Write-Log {
    param([string]$Message)
    $line = "[{0:yyyy-MM-dd HH:mm:ss}] {1}" -f (Get-Date), $Message
    Add-Content -Path $logFile -Value $line
}

function Resolve-TargetFiles {
    param([string]$Path, [switch]$Recurse)

    $videoExt = @(
        ".mp4",".mkv",".mov",".flv",".avi",".rmvb",".webm",".m4v",".mpeg",".mpg",".ts"
    )
    $audioExt = @(
        ".wav",".mp3",".m4a",".flac",".aac",".ogg",".opus",".amr",".aiff",".wma"
    )
    $allowed = $videoExt + $audioExt

    if (Test-Path -LiteralPath $Path -PathType Container) {
        if ($Recurse) {
            return Get-ChildItem -LiteralPath $Path -File -Recurse | Where-Object { $allowed -contains $_.Extension.ToLower() }
        }
        return Get-ChildItem -LiteralPath $Path -File | Where-Object { $allowed -contains $_.Extension.ToLower() }
    }

    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        $ext = [System.IO.Path]::GetExtension($Path).ToLower()
        if ($allowed -contains $ext) { return @(Get-Item -LiteralPath $Path) }
    }

    throw "InputPath 必须是存在的文件或目录。"
}

function Get-UniquePath {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $Path }
    if ($Overwrite) { return $Path }
    $dir = Split-Path -LiteralPath $Path -Parent
    $base = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $ext = [System.IO.Path]::GetExtension($Path)
    $i = 1
    do {
        $candidate = Join-Path $dir ("{0}_{1}{2}" -f $base, $i, $ext)
        $i++
    } while (Test-Path -LiteralPath $candidate)
    return $candidate
}

function Ensure-Dependency {
    param([string]$CommandName)
    if (-not (Get-Command $CommandName -ErrorAction SilentlyContinue)) {
        throw "未找到依赖命令：$CommandName"
    }
}

function Invoke-WithLog {
    param(
        [string]$FilePath,
        [string[]]$ArgumentList,
        [string]$Tag
    )
    $errFile = Join-Path $env:TEMP ("totext_{0}_{1}.err" -f $Tag, ([guid]::NewGuid().ToString("N")))
    $proc = Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -NoNewWindow -PassThru -Wait -RedirectStandardError $errFile
    if ($proc.ExitCode -ne 0) {
        if (Test-Path $errFile) {
            Write-Log ("[{0}] 失败: exit={1}`n{2}" -f $Tag, $proc.ExitCode, (Get-Content $errFile -Raw))
        } else {
            Write-Log ("[{0}] 失败: exit={1}" -f $Tag, $proc.ExitCode)
        }
        throw ("{0} 执行失败，退出码: {1}" -f $Tag, $proc.ExitCode)
    }
    Remove-Item -Force -ErrorAction SilentlyContinue $errFile
}

if ($Backend -ne "faster-whisper") {
    throw "当前版本只实现 faster-whisper 引擎；whispercpp 预留位待后续接入。"
}

if ([string]::IsNullOrWhiteSpace($ffmpeg)) {
    throw "未找到 ffmpeg，可执行文件路径：ffmpeg 或 WinGet 链接目录。"
}
if (-not (Test-Path -LiteralPath $runner)) {
    throw "未找到运行脚本: $runner"
}
if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw "未找到 python，请先安装 Python 3.9+ 并配置到 PATH。"
}

$targets = Resolve-TargetFiles -Path (Resolve-Path $InputPath).Path -Recurse:$Recurse
if ($targets.Count -eq 0) {
    throw "未发现支持的输入文件。"
}

$tempRoot = Join-Path $env:TEMP ("TotextASR_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempRoot | Out-Null

$summary = [System.Collections.Generic.List[object]]::new()
$startTime = Get-Date

Write-Log ("输入项: {0} 个，输出目录: {1}，模型: {2}，设备: {3}，后端: {4}" -f $targets.Count, $OutputDir, $Model, $Device, $Backend)

foreach ($file in $targets) {
    $base = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
    $audioFile = Join-Path $tempRoot ("{0}_{1}.wav" -f $base, [guid]::NewGuid().ToString("N"))
    $txtOut = Get-UniquePath (Join-Path $OutputDir ($base + ".txt"))
    $mdOut = Get-UniquePath (Join-Path $OutputDir ($base + ".md"))
    $status = [ordered]@{
        File = $file.FullName
        Status = "Success"
        Txt = $txtOut
        Md = $mdOut
        ElapsedSec = 0
    }

    try {
        Write-Log ("开始处理 {0}" -f $file.FullName)
        $itemStart = Get-Date

        $ffmpegArgs = @(
            "-y","-i",$file.FullName,"-vn","-ac","1","-ar","$SampleRate","-acodec","pcm_s16le",$audioFile
        )
        Invoke-WithLog -FilePath $ffmpeg -ArgumentList $ffmpegArgs -Tag "ffmpeg"

        $pyArgs = @(
            $runner,
            "--audio",$audioFile,
            "--model","$Model",
            "--device","$Device",
            "--compute-type","$ComputeType",
            "--beam-size","$BeamSize",
            "--txt-output",$txtOut,
            "--md-output",$mdOut,
            "--source",$file.FullName
        )
        if ($Language -ne "auto") {
            $pyArgs += "--language"
            $pyArgs += $Language
        }

        Invoke-WithLog -FilePath "python" -ArgumentList $pyArgs -Tag "faster-whisper"
        if (-not (Test-Path -LiteralPath $txtOut) -or -not (Test-Path -LiteralPath $mdOut)) {
            throw "转写输出文件未生成。"
        }

        $status.ElapsedSec = [math]::Round(((Get-Date) - $itemStart).TotalSeconds, 2)
        Write-Log ("完成 {0}，耗时 {1}s" -f $file.Name, $status.ElapsedSec)
    } catch {
        $status.Status = "Failed"
        $status.Error = $_.Exception.Message
        Write-Log ("失败 {0}: {1}" -f $file.Name, $status.Error)
    } finally {
        if (-not $KeepTemp -and (Test-Path -LiteralPath $audioFile)) {
            Remove-Item -Force -ErrorAction SilentlyContinue $audioFile
        }
        $summary.Add([pscustomobject]$status)
    }
}

if (-not $KeepTemp) {
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $tempRoot
}

$endTime = Get-Date
$pass = ($summary | Where-Object { $_.Status -eq "Success" }).Count
$fail = ($summary | Where-Object { $_.Status -eq "Failed" }).Count
Write-Log ("执行结束。总计: {0}, 成功: {1}, 失败: {2}, 总耗时: {3}s" -f $summary.Count, $pass, $fail, [math]::Round(($endTime-$startTime).TotalSeconds, 2))

$summary | Format-Table -AutoSize | Out-String | ForEach-Object { Write-Log $_ }

if ($fail -gt 0) {
    Write-Error "完成但有失败项，见日志: $logFile"
    exit 1
}
exit 0

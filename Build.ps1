<#
.SYNOPSIS
  根据已安装的 Quadro.exe 版本，编译对应版本的 RC 并写入 EXE。
.DESCRIPTION
  从 Quadro.exe 读取版本号，在脚本所在目录下查找 版本号\Quadro.zh-Hans.rc，
  用 Resource Hacker 编译并写入，输出中文版 EXE。
#>

$ErrorActionPreference = 'Stop'

# 未以管理员运行时，用 runas 重新启动
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"" -Verb RunAs
    exit
}

Set-Location $PSScriptRoot

# ============================================
# 构建配置
# ============================================

$Config = @{
    ResourceHackerExePath = 'C:\Program Files (x86)\Resource Hacker\ResourceHacker.exe'
    QuadroPath            = 'C:\Program Files (x86)\Quadro'
    RcFileName            = 'Quadro.zh-Hans.rc'
}

$QuadroExePath   = Join-Path $Config.QuadroPath 'Quadro.exe'
$QuadroEnExePath = Join-Path $Config.QuadroPath 'Quadro.en-US.exe'
$QuadroZhExePath = Join-Path $Config.QuadroPath 'Quadro.zh-Hans.exe'

# ============================================
# 获取 EXE 版本并解析 RC 路径
# ============================================

function Get-ExeFileVersion {
    param([string]$ExePath)
    $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($ExePath)
    $ver = $vi.FileVersion
    if (-not $ver) { $ver = $vi.ProductVersion }
    if (-not $ver) { throw "无法从 EXE 获取版本号: $ExePath" }
    # 统一为 4 段式，如 1.3.0.0
    $parts = $ver.Trim().Split(@('.', ','));
    while ($parts.Count -lt 4) { $parts += '0' }
    $parts[0..3] -join '.'
}

function Find-RcFileByVersion {
    param([string]$Version)
    $rcPath = Join-Path $PSScriptRoot $Version $Config.RcFileName
    if (-not (Test-Path -LiteralPath $rcPath -PathType Leaf)) {
        throw "未找到对应版本的 RC 文件（当前 EXE 版本: $Version），期望路径: $rcPath`n欢迎在 GitHub 提交 Issue 或 PR：https://github.com/ye4241/quadro-zh-hans"
    }
    $rcPath
}

# ============================================
# 环境与前置检查
# ============================================

$ExitCode = 0
try {
    Write-Host '检查环境和工作目录...' -ForegroundColor Cyan

    if (-not (Test-Path -LiteralPath $Config.ResourceHackerExePath -PathType Leaf)) {
        throw "Resource Hacker 未找到: $($Config.ResourceHackerExePath)，请从 https://www.angusj.com/resourcehacker/ 下载并安装到默认路径"
    }
    if (-not (Test-Path -LiteralPath $QuadroExePath -PathType Leaf)) {
        throw "原始程序未找到，请先安装: $QuadroExePath"
    }
    if (Test-Path -LiteralPath $QuadroZhExePath -PathType Leaf) {
        throw "已存在汉化输出: $QuadroZhExePath"
    }

    $exeVersion = Get-ExeFileVersion -ExePath $QuadroExePath
    Write-Host "检测到 EXE 版本: $exeVersion" -ForegroundColor Green

    $RcFile = Find-RcFileByVersion -Version $exeVersion
    Write-Host "使用 RC 文件: $RcFile" -ForegroundColor Green

    $RcRes = Join-Path (Split-Path -Parent $RcFile) ([System.IO.Path]::GetFileNameWithoutExtension($RcFile) + '.res')

    # ============================================
    # 构建流程
    # ============================================

    try {
        # 备份原版为英文版
        Copy-Item -LiteralPath $QuadroExePath -Destination $QuadroEnExePath -Force

        # RC 编译为 RES
        Write-Host '正在编译 RC -> RES...' -ForegroundColor Cyan
        & $Config.ResourceHackerExePath -open $RcFile -save $RcRes -action compile -log CON
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "Resource Hacker 编译 RC 失败 (exit $LASTEXITCODE)" }

        # 将 RES 写入 EXE，输出中文版
        Write-Host '正在写入资源到 EXE...' -ForegroundColor Cyan
        & $Config.ResourceHackerExePath -open $QuadroExePath -save $QuadroZhExePath -action addoverwrite -resource $RcRes -log CON
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "Resource Hacker 写入资源失败 (exit $LASTEXITCODE)" }

        # 用汉化版覆盖原 EXE
        Copy-Item -LiteralPath $QuadroZhExePath -Destination $QuadroExePath -Force

        Write-Host "构建完成，输出文件: $QuadroExePath" -ForegroundColor Green
    }
    finally {
        if ($RcRes -and (Test-Path -LiteralPath $RcRes -PathType Leaf)) {
            Remove-Item -LiteralPath $RcRes -Force
        }
    }
}
catch {
    $ExitCode = 1
    Write-Host $_.Exception.Message -ForegroundColor Red
}

Read-Host '按 Enter 键退出'
exit $ExitCode

<#
.SYNOPSIS
屏蔽 / 恢复 PCL 启动器的更新检查，避免自动更新替换 exe 后让补丁失效。

.DESCRIPTION
PCL 2.99 每次启动都会请求 http://pcl.meloong.com/ServerConfig.cfg 读取更新信息，
并在退出时调用自带的更新程序替换 Plain Craft Launcher 2.exe。

本项目的补丁是绑在具体构建的 CIL 上的：方法 token、指令形状都会随构建变化
（例如 2.99.1.1 把限制逻辑改成了 ModSecret.HasDeveloperKey() 闸门），
换一个 exe 就要重新确认 5 组补丁能不能全部打上。

长期停留某个版本、不希望被自动更新打断时，可以先用本脚本屏蔽这个域名。

副作用：启动器的「公告」「PCL 服务器状态」也会一起失效（静默失败，日志里是
ConnectionRefused），不影响启动游戏、下载 Mod / 资源、外置登录。

.PARAMETER Undo
删除屏蔽项，恢复更新检查。

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\tools\Block-PclUpdate.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\tools\Block-PclUpdate.ps1 -Undo
#>

[CmdletBinding()]
param(
    [switch]$Undo
)

$ErrorActionPreference = 'Stop'

$Domain    = 'pcl.meloong.com'
$HostsPath = Join-Path $env:WINDIR 'System32\drivers\etc\hosts'
$Marker    = "# PCL2-RegionPatch: block $Domain"

# hosts 在系统目录，必须提权
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host '需要管理员权限，正在请求提权……' -ForegroundColor Yellow
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($Undo) { $arguments += '-Undo' }
    Start-Process -FilePath 'powershell' -Verb RunAs -ArgumentList $arguments
    return
}

$lines = @(Get-Content -LiteralPath $HostsPath -ErrorAction SilentlyContinue)
$isBlocked = [bool]($lines | Where-Object { $_ -match [regex]::Escape($Domain) -and $_ -notmatch '^\s*#' })

if ($Undo) {
    if (-not $isBlocked) {
        Write-Host '没有找到屏蔽项，无需恢复。' -ForegroundColor Green
        return
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    Copy-Item -LiteralPath $HostsPath -Destination "$HostsPath.bak-$stamp" -Force
    $kept = $lines | Where-Object { $_ -notmatch [regex]::Escape($Domain) -and $_ -ne $Marker }
    Set-Content -LiteralPath $HostsPath -Value $kept -Encoding ASCII
    Write-Host "已移除屏蔽项（备份：hosts.bak-$stamp），PCL 会重新检查更新。" -ForegroundColor Green
    return
}

if ($isBlocked) {
    Write-Host "已经屏蔽过 $Domain，无需重复写入。" -ForegroundColor Green
    return
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
Copy-Item -LiteralPath $HostsPath -Destination "$HostsPath.bak-$stamp" -Force
$newLines = @($lines) + '' + $Marker + "127.0.0.1 $Domain"
Set-Content -LiteralPath $HostsPath -Value $newLines -Encoding ASCII
Write-Host "已屏蔽 $Domain（备份：hosts.bak-$stamp）。" -ForegroundColor Green
Write-Host '提示：启动器的公告与服务器状态会一起失效，属预期行为。' -ForegroundColor DarkGray

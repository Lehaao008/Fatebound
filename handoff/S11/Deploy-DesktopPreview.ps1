#requires -Version 5.1
[CmdletBinding()]
param([switch]$NoLaunch)

$ErrorActionPreference = 'Stop'
$projectRoot = 'D:\游戏开发\Stage5D-final'
$desktopBuild = 'D:\Lehaao\Desktop\宿命决战_王庭之役_最新正式版EXE'
$candidates = @(
    @{ Tree = 's11-engine-map'; Branch = 's11/overhaul-rc'; Stage = 'S11'; Build = 'Stage11-Windows' }
    @{ Tree = 's10-main-overhaul'; Branch = 's10/overhaul-rc'; Stage = 'S10'; Build = 'Stage10-Windows' }
)
$source = $null
foreach ($candidate in $candidates) {
    $tree = Join-Path $projectRoot $candidate.Tree
    if (Test-Path -LiteralPath $tree -PathType Container) {
        $source = $candidate
        break
    }
}
if ($null -eq $source) { throw '找不到 Stage 11 或 Stage 10 工作树。' }

$branch = (& git -C $tree branch --show-current).Trim()
if ($LASTEXITCODE -ne 0 -or $branch -ne $source.Branch) {
    throw "试玩版工作树分支不匹配。当前分支 $branch，期望 $($source.Branch)。"
}
$manifestPath = Join-Path $tree "handoff\$($source.Stage)\qa\release-hashes.json"
$manifest = Get-Content -Encoding UTF8 -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if ($manifest.branch -ne $source.Branch) { throw '封存清单的分支与所选试玩版不匹配。' }
$sourceBuild = Join-Path $tree "build\$($source.Build)"
$files = @{
    'FateCourtDuel.exe' = @{ Path = (Join-Path $sourceBuild 'FateCourtDuel.exe'); Hash = [string]$manifest.exe_sha256 }
    'FateCourtDuel.pck' = @{ Path = (Join-Path $sourceBuild 'FateCourtDuel.pck'); Hash = [string]$manifest.pck_sha256 }
    'build-manifest.json' = @{ Path = $manifestPath; Hash = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash }
}
function Confirm-Hash([string]$Path, [string]$Expected) {
    $hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    if ($hash -ne $Expected) { throw "SHA-256 不匹配 $Path" }
}
foreach ($file in $files.Values) { Confirm-Hash $file.Path $file.Hash }

$mutex = [Threading.Mutex]::new($false, 'Local\FateCourtDuelDesktopDeploy')
$locked = $false
try {
    try {
        $locked = $mutex.WaitOne([TimeSpan]::FromSeconds(30))
    } catch [Threading.AbandonedMutexException] {
        $locked = $true
    }
    if (-not $locked) { throw '另一个试玩版部署仍在运行。' }
    [void][IO.Directory]::CreateDirectory($desktopBuild)
    $changed = [Collections.Generic.List[string]]::new()
    $scratchSuffix = '.stage-' + [Guid]::NewGuid().ToString('N')
    $scratchFiles = [Collections.Generic.List[string]]::new()
    try {
        foreach ($name in @('FateCourtDuel.exe', 'FateCourtDuel.pck', 'build-manifest.json')) {
            $target = Join-Path $desktopBuild $name
            $next = $target + $scratchSuffix
            if ((Test-Path -LiteralPath $target) -and ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -eq $files[$name].Hash)) {
                continue
            }
            $scratchFiles.Add($next)
            [IO.File]::Copy($files[$name].Path, $next)
            Confirm-Hash $next $files[$name].Hash
            if ([IO.File]::Exists($target)) {
                [IO.File]::Replace($next, $target, ($next + '.bak'))
                $scratchFiles.Add($next + '.bak')
            } else {
                [IO.File]::Move($next, $target)
            }
            $changed.Add($name)
        }
        foreach ($name in $files.Keys) { Confirm-Hash (Join-Path $desktopBuild $name) $files[$name].Hash }
    } catch {
        for ($i = $changed.Count - 1; $i -ge 0; $i--) {
            $target = Join-Path $desktopBuild $changed[$i]
            $previous = $target + $scratchSuffix + '.bak'
            if ([IO.File]::Exists($previous)) {
                [IO.File]::Replace($previous, $target, $null)
            } else {
                [IO.File]::Delete($target)
            }
        }
        throw
    } finally {
        foreach ($path in $scratchFiles) {
            if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
        }
    }
    Write-Output "$($manifest.stage) | $branch | PCK SHA-256 $($manifest.pck_sha256)"
    Write-Output "桌面试玩版已验证，更新 $($changed.Count) 个文件。"
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}

if (-not $NoLaunch) {
    Start-Process -FilePath (Join-Path $desktopBuild 'FateCourtDuel.exe') -WorkingDirectory $desktopBuild
}

param(
    [string]$Godot = $env:GODOT,
    [string]$Template = $env:GODOT_TEMPLATE,
    [string]$Version = 'Alpha0.1',
    [string]$SemVer = '0.1.0-alpha',
    [string]$ExeBaseName = 'Fatebound',
    [string]$OutputDir = ''
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = Join-Path $repoRoot ("dist\Fatebound-$Version")
}

function Resolve-GodotExecutable {
    param([string]$Explicit)
    if (![string]::IsNullOrWhiteSpace($Explicit) -and (Test-Path -LiteralPath $Explicit -PathType Leaf)) {
        return (Resolve-Path -LiteralPath $Explicit).Path
    }
    $candidates = @(
        'D:\开发\tools\godot\Godot_v4.7.2-stable_win64_console.exe',
        'D:\Lehaao\Downloads\Godot_v4.7.2-stable_win64_console.exe'
    )
    foreach ($cand in $candidates) {
        if (Test-Path -LiteralPath $cand -PathType Leaf) {
            return $cand
        }
    }
    foreach ($cmdName in @('Godot_v4.7.2-stable_win64_console.exe', 'godot4', 'godot')) {
        $cmd = Get-Command $cmdName -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }
    }
    throw "未找到 Godot 4.7.2 可执行文件，请设置环境变量 GODOT 或通过 -Godot 参数指定。"
}

function Resolve-WindowsTemplate {
    param([string]$Explicit)
    if (![string]::IsNullOrWhiteSpace($Explicit) -and (Test-Path -LiteralPath $Explicit -PathType Leaf)) {
        return (Resolve-Path -LiteralPath $Explicit).Path
    }
    $candidates = @(
        'D:\开发\tools\_dl\tpl_extract\templates\windows_release_x86_64.exe'
    )
    if (![string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $candidates += (Join-Path $env:APPDATA 'Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe')
    }
    foreach ($cand in $candidates) {
        if (Test-Path -LiteralPath $cand -PathType Leaf) {
            return $cand
        }
    }
    throw "未找到 Windows x86_64 Release 导出模板，请设置环境变量 GODOT_TEMPLATE 或通过 -Template 参数指定。"
}

$Godot = Resolve-GodotExecutable -Explicit $Godot
$Template = Resolve-WindowsTemplate -Explicit $Template

New-Item -Force -ItemType Directory -Path $OutputDir | Out-Null
$dst = (Resolve-Path -LiteralPath $OutputDir).Path

$exeName = "$ExeBaseName.exe"
$pckName = "$ExeBaseName.pck"
$zipName = "Fatebound-$Version-win64.zip"
$exePath = Join-Path $dst $exeName
$pckPath = Join-Path $dst $pckName
$zipPath = Join-Path $dst $zipName
$readmePath = Join-Path $dst 'README-PLAY.txt'
$licenseSrc = Join-Path $repoRoot 'LICENSE-BVN.txt'
$licenseDst = Join-Path $dst 'LICENSE-BVN.txt'
$sumsPath = Join-Path $dst 'SHA256SUMS.txt'

if ([IO.Path]::GetFileNameWithoutExtension($exePath) -cne [IO.Path]::GetFileNameWithoutExtension($pckPath)) {
    throw "致命错误：.exe 与 .pck 主文件名必须严格一致！"
}

Write-Host "[package_release] Repo     : $repoRoot" -ForegroundColor Cyan
Write-Host "[package_release] Godot    : $Godot" -ForegroundColor Cyan
Write-Host "[package_release] Template : $Template" -ForegroundColor Cyan
Write-Host "[package_release] Output   : $dst" -ForegroundColor Cyan

$priorRoaming = $env:APPDATA
$priorLocal = $env:LOCALAPPDATA
$priorTemp = $env:TEMP
$priorTmp = $env:TMP

$cacheDir = Join-Path $env:TEMP ('fate_release_cache_' + [guid]::NewGuid().ToString('N'))
New-Item -Force -ItemType Directory -Path $cacheDir | Out-Null

try {
    $env:APPDATA = $cacheDir
    $env:LOCALAPPDATA = $cacheDir
    $env:TEMP = $cacheDir
    $env:TMP = $cacheDir

    $importLog = Join-Path $cacheDir 'import.log'
    $exportLog = Join-Path $cacheDir 'export.log'

    Write-Host "[1/5] 正在导入 Godot 资源..." -ForegroundColor Yellow
    & $Godot --headless --log-file $importLog --path $repoRoot --import | Out-Null
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $importLog -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet)) {
        $tail = (Get-Content -LiteralPath $importLog -Tail 25 -ErrorAction SilentlyContinue) -join "`n"
        throw "Godot 资源导入失败 (ExitCode=$LASTEXITCODE)`n$tail"
    }

    Write-Host "[2/5] 正在导出 Windows Desktop PCK -> $pckName ..." -ForegroundColor Yellow
    if (Test-Path -LiteralPath $pckPath) { Remove-Item -LiteralPath $pckPath -Force }
    & $Godot --headless --log-file $exportLog --path $repoRoot --export-pack "Windows Desktop" $pckPath | Out-Null
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $pckPath -PathType Leaf)) {
        $tail = (Get-Content -LiteralPath $exportLog -Tail 25 -ErrorAction SilentlyContinue) -join "`n"
        throw "Godot 导出 PCK 失败 (ExitCode=$LASTEXITCODE)`n$tail"
    }

    $pckBytes = (Get-Item -LiteralPath $pckPath).Length
    if ($pckBytes -lt 50MB) {
        throw "导出的 $pckName 体积异常偏小 ($pckBytes bytes)，请检查导出配置。"
    }

    Copy-Item -LiteralPath $Template -Destination $exePath -Force
    if (!(Test-Path -LiteralPath $exePath -PathType Leaf)) {
        throw "复制可执行文件模板失败：$exePath"
    }

    Write-Host "[2.5/5] 正在沙盒内执行发行包默认键位(J=74)与四轨音量冒烟自检..." -ForegroundColor Yellow
    $smokeScript = Join-Path $cacheDir 'smoke_verify_defaults.gd'
    $smokeLog = Join-Path $cacheDir 'smoke_verify.log'
    $smokeGd = @'
extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	var p1_atk: int = int(arena.bindings[0][4])
	var p1_label: String = str(arena.key_label_for(0, 4))
	var vols: Array = arena.audio_settings.volumes
	var ok: bool = (p1_atk == KEY_J and p1_label == "J" and vols == [100, 100, 100, 100] and not bool(arena.audio_settings.muted))
	print("RELEASE_PCK_SMOKE p1_atk=", p1_atk, " label=", p1_label, " volumes=", vols, " pass=", ok)
	quit(0 if ok else 1)
'@
    [System.IO.File]::WriteAllText($smokeScript, $smokeGd, [System.Text.UTF8Encoding]::new($false))
    & $Godot --headless --log-file $smokeLog --main-pack $pckPath --script $smokeScript | Out-Null
    if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath $smokeLog -Pattern 'RELEASE_PCK_SMOKE .*pass=true' -Quiet)) {
        $tail = (Get-Content -LiteralPath $smokeLog -Tail 25 -ErrorAction SilentlyContinue) -join "`n"
        throw "发行包沙盒自检失败 (ExitCode=$LASTEXITCODE)`n$tail"
    }
} finally {
    $env:APPDATA = $priorRoaming
    $env:LOCALAPPDATA = $priorLocal
    $env:TEMP = $priorTemp
    $env:TMP = $priorTmp
    if (Test-Path -LiteralPath $cacheDir) {
        Remove-Item -LiteralPath $cacheDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "[3/5] 正在生成 README-PLAY.txt 与许可文件..." -ForegroundColor Yellow

$readmeText = @"
====================================================================
  Fatebound $Version（$SemVer · Stage 9 大修版）· 宿命决战 · 王庭之役
  Windows x64 绿色免安装试玩包 · 快速上手指南
====================================================================

一、本版核心体验升级（Stage 9）
--------------------------------------------------------------------
1. 像素仙侠双字体与整像素暗金玄玉 UI：内嵌 Fusion Pixel 12px 无抗锯齿
   像素字与 MaShanZheng 仙侠书法字，全界面采用 2px 整像素石刻重铸。
2. S / ↓ 真格挡与破防体系：面对技能、超必杀与「剑浪三叠」等飞行道具
   均实现零穿透、零掉血真格挡，触发玄玉金罡护盾受击碎晶特效；配备
   180 点格挡值十晶格破防槽与 42t 破防硬直机制。
3. 60fps 全形态普攻双层刀罡与四层流体「剑浪三叠」：全面解封普攻刀罡
   轨迹，重铸流体拖尾「剑浪三叠」并启用 60fps 亚像素位移插值。
4. 五通道重打击感与低频拳肉/金铁音效：非对称顿帧、地震级竖向震屏与
   镜头脉冲踢脚、受击白闪着色器联动与重构后的低频打击音效。
5. 龙公二/三阶跃升与爽快回气经济：龙公 lg -> lg2 -> lg3 普攻射程跃升
   1.0x -> 1.26x -> 1.48x、伤害跃升 1.0x -> 1.18x -> 1.42x；开局 50 气、
   六连普攻回气 117.7，格挡/拼刀(+24)/弹反(+32) 均可高速回气。
6. 通用数据驱动 FighterManifest 角色架构：全形态链与倍率均由数据驱动，
   零改核心代码支持扩展新角色。

二、运行方法（重要）
--------------------------------------------------------------------
1. 请务必先将压缩包【完整解压】到本地文件夹后再运行，切勿在压缩软件
   预览窗口中直接双击 $exeName。
2. 请确保同一目录下同时存在主文件名完全一致的两个核心文件：
     - $exeName
     - $pckName
   切勿单独重命名其中一个文件或拆分目录，否则 Godot 无法加载资源包。
3. 双击 $exeName 即可启动游戏。

三、默认按键与手柄说明（均可在游戏内「天工设置改键」自由修改）
--------------------------------------------------------------------
[1P 键盘（左区）]
  移动 / 真格挡   : W / A / S（按住防御技能与波） / D
  普攻（6段连招） : J（可配合方向键派生）
  跳跃 / 二段跳   : K
  瞬步 / 替身     : L（S+L 绕背，100气受击可替身）
  远程 / 弹反     : U（S+U 当身弹反，W+U 方向杀招）
  必杀 / 超必杀   : I（100气必杀，W+I 上必杀，S+I 300气终极大招）
  召唤助攻        : O

[2P 键盘（小键盘）]
  移动 / 真格挡   : 方向键 ↑ / ← / ↓（按住防御技能与波） / →
  普攻            : 小键盘 1
  跳跃            : 小键盘 2
  瞬步            : 小键盘 3
  远程 / 弹反     : 小键盘 4
  必杀 / 超必杀   : 小键盘 5
  召唤助攻        : 小键盘 6

[标准手柄（1P=设备0 / 2P=设备1，摇杆死区 0.35）]
  移动 / 真格挡   : 左摇杆
  普攻 / 跳 / 瞬步 / 远程 : X / A / B / Y
  必杀 / 助攻     : RB / LB

四、常用快捷键
--------------------------------------------------------------------
  Alt + Enter     : 全局切换全屏 / 窗口模式（推荐）
  F11             : 切换全屏 / 窗口模式（非训练模式下可用）
  Esc             : 暂停对局 / 返回上一级界面
  Q / E           : 在设置中心与暂停界面快速切换标签页

[演武训练场专属热键]
  F8              : 展开 / 收起演武场工具抽屉
  F2 / 句号(.)    : 开关单帧步进模式 / 推进一帧
  F3              : 实时切换五形态（fy / fy2 / lg / lg2 / lg3）
  F4              : 重置本局与站位
  F5              : 切换空中跳跃次数（4 / 6）
  F6              : 循环气量档位
  F7              : 循环假人 5+1 档行为（静止/防御/低波/反击/自动防御/实战AI）
  F9              : 开关判定框与帧差诊断显示
  F10             : 循环镜头预设
  F11             : 四档距离一键重摆（92 贴身 / 160 中距 / 320 远距 / 650 全屏）
  F12             : 切换演武场控制侧（1P / 2P）

五、常见问题排查
--------------------------------------------------------------------
1. 启动报错「Couldn't load project data at path」或黑屏闪退：
   - 99% 是因为直接在压缩包内双击运行，或 $exeName 与 $pckName 未放在
     同一目录 / 主文件名不一致。请完整解压后重试。
2. Windows SmartScreen 拦截提示「Windows 已保护你的电脑」：
   - 开源独立试玩版未购买商业代码签名证书。请先对照 GitHub Release
     页面上的 SHA256SUMS.txt 核验文件哈希，确认一致后点击「更多信息」
     ->「仍要运行」。
3. 画面模糊或窗口过大/过小：
   - 进入「天工设置改键」->「02 画面与窗口」可切换 4 档分辨率、窗口/
     无边框/独占全屏与 2x 整数像素锐利缩放，或随时按 Alt+Enter 切换。
4. 如何重置设置或排查坏档：
   - 配置文件保存在：%APPDATA%\FateCourtDuel\（settings.cfg、keys.cfg）。
   - 游戏内置配置坏档自愈机制；如需彻底重置，关闭游戏后删除该目录即可。

六、开源许可与同人声明
--------------------------------------------------------------------
- 代码与自研数据遵循 GPL-3.0 开源协议（详见同目录 LICENSE-BVN.txt）。
- 本作为《蛊真人》世界观非商业同人二次创作，仅供学习交流与非商业试玩，
  严禁用于任何商业用途。
- 项目主页：https://github.com/Lehaao008/Fatebound
"@

$readmeCrLf = $readmeText -replace "`r?`n", "`r`n"
[System.IO.File]::WriteAllText($readmePath, $readmeCrLf, [System.Text.UTF8Encoding]::new($true))

$bundleFiles = @($exeName, $pckName, 'README-PLAY.txt')
if (Test-Path -LiteralPath $licenseSrc -PathType Leaf) {
    Copy-Item -LiteralPath $licenseSrc -Destination $licenseDst -Force
    $bundleFiles += 'LICENSE-BVN.txt'
}

Write-Host "[4/5] 正在打包分发压缩包 -> $zipName ..." -ForegroundColor Yellow
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }

$pyCmd = Get-Command python -ErrorAction SilentlyContinue
if (!$pyCmd) { $pyCmd = Get-Command py -ErrorAction SilentlyContinue }

if ($pyCmd) {
    $pyScript = @'
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

dst = Path(sys.argv[1])
zip_path = Path(sys.argv[2])
names = sys.argv[3:]
with ZipFile(zip_path, "w", compression=ZIP_DEFLATED, compresslevel=6) as zf:
    for name in names:
        src = dst / name
        if not src.is_file():
            raise FileNotFoundError(f"Missing bundle file: {src}")
        zf.write(src, arcname=name)
'@
    $pyArgs = @('-', $dst, $zipPath) + $bundleFiles
    $pyScript | & $pyCmd.Source @pyArgs
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $zipPath -PathType Leaf)) {
        throw "Python 打包 ZIP 失败 (ExitCode=$LASTEXITCODE)"
    }
} else {
    $fullPaths = $bundleFiles | ForEach-Object { Join-Path $dst $_ }
    Compress-Archive -LiteralPath $fullPaths -DestinationPath $zipPath -CompressionLevel Optimal -Force
}

Write-Host "[5/5] 正在生成 SHA256SUMS.txt ..." -ForegroundColor Yellow
$trackedArtifacts = @($exeName, $pckName, $zipName)
$records = @()
foreach ($fname in $trackedArtifacts) {
    $fpath = Join-Path $dst $fname
    $item = Get-Item -LiteralPath $fpath
    $hash = (Get-FileHash -LiteralPath $fpath -Algorithm SHA256).Hash.ToLowerInvariant()
    $records += [PSCustomObject]@{
        File   = $fname
        Path   = $fpath
        Bytes  = $item.Length
        SHA256 = $hash
    }
}

$sumLines = @(
    "# Fatebound $Version ($SemVer) SHA-256 Checksums",
    "# Exact file sizes (bytes):"
)
foreach ($rec in $records) {
    $sumLines += ("#   {0}: {1}" -f $rec.File, $rec.Bytes)
}
foreach ($rec in $records) {
    $sumLines += ("{0}  {1}" -f $rec.SHA256, $rec.File)
}
[System.IO.File]::WriteAllText($sumsPath, (($sumLines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))

Write-Host ""
Write-Host "[PASS] Fatebound $Version 发行包构建完成！" -ForegroundColor Green
foreach ($rec in $records) {
    Write-Host ("  {0,-32} {1,12} bytes  {2}" -f $rec.File, $rec.Bytes, $rec.SHA256)
}
Write-Host "  SHA256SUMS.txt -> $sumsPath"

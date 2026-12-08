param(
 [string]$Godot=$env:GODOT,
 [string]$Template=$env:GODOT_TEMPLATE,
 [string]$Output=(Join-Path $PSScriptRoot '../build/Windows'),
 [switch]$RequireStage3AArt,
 [switch]$RequireStage3BArt,
 [switch]$RequireStage3CArt,
 [switch]$RequireStage4Art,
 [switch]$RequireStage4BArt,
 [switch]$CaptureStage4B,
 [string]$Stage4BPython,
 [switch]$CaptureStage4,
 [switch]$CaptureStage5BEffects,
 [switch]$RequireStage5BArt,
 [switch]$RequireStage5CArt,
 [Alias('Stage3CMaxMiB')][ValidateRange(22,2048)][int]$MaxPckMiB=2048
)
$ErrorActionPreference='Stop'
if ([string]::IsNullOrWhiteSpace($Godot) -or !(Test-Path -LiteralPath $Godot -PathType Leaf)) {
 throw "请设置 GODOT 或用 -Godot 指定 Godot 4.7.2 可执行文件"
}
if ([string]::IsNullOrWhiteSpace($Template) -or !(Test-Path -LiteralPath $Template -PathType Leaf)) {
 throw "请设置 GODOT_TEMPLATE 或用 -Template 指定同版本 Windows x86_64 release 模板"
}
$zipPython=Get-Command python -ErrorAction SilentlyContinue
if (!$zipPython) { $zipPython=Get-Command py -ErrorAction SilentlyContinue }
if (!$zipPython) { throw "发行 ZIP 需要 Python 3，请将 python 或 py 加入 PATH" }
New-Item -Force -ItemType Directory $Output|Out-Null
$dst=(Resolve-Path $Output).Path
$priorRoaming=$env:APPDATA
$priorLocal=$env:LOCALAPPDATA
$priorTemp=$env:TEMP
$priorTmp=$env:TMP
$cacheBase=if(![string]::IsNullOrWhiteSpace($priorTemp)){$priorTemp}else{[IO.Path]::GetTempPath()}
$buildCache=Join-Path $cacheBase (".fate-stage4-"+[guid]::NewGuid().ToString("N"))
New-Item -Force -ItemType Directory $buildCache|Out-Null
try {
$env:APPDATA=$buildCache
$env:LOCALAPPDATA=$buildCache
$env:TEMP=$buildCache
$env:TMP=$buildCache
if ($RequireStage4BArt) {
 if (!$Stage4BPython) {
  $pythonCommand=Get-Command python -ErrorAction SilentlyContinue
  if ($pythonCommand) { $Stage4BPython=$pythonCommand.Source }
 }
 if (!$Stage4BPython) { throw "请用 -Stage4BPython 指定装有 Pillow 的 Python，以核验 E 图哈希及标点" }
 $stage4bArgs=@('--check-stage4b')
 if ($RequireStage5CArt) { $stage4bArgs+='--stage5c-release' }
 & $Stage4BPython (Join-Path $PSScriptRoot 'tools/import-pixel-pack.py') $buildCache @stage4bArgs
 if ($LASTEXITCODE) { throw "Stage 4B 正式 E 图或标点未齐备，或者完整性检查失败" }
}
& $Godot --headless --log-file "$dst/import.log" --path $PSScriptRoot --import
if($LASTEXITCODE -or (Select-String -LiteralPath "$dst/import.log" -Pattern "SCRIPT ERROR|^ERROR:" -Quiet)){throw "导入失败"}
& $Godot --headless --log-file "$dst/export.log" --path $PSScriptRoot --export-pack "Windows Desktop" "$dst/FateCourtDuel.pck"
if($LASTEXITCODE -or !(Test-Path "$dst/FateCourtDuel.pck")){throw "打包失败"}
$pckSize=(Get-Item -LiteralPath "$dst/FateCourtDuel.pck").Length
$oldLimit=22MB
$limit=$MaxPckMiB*1MB
@("PCK bytes=$pckSize","22 MiB gate passed=$($pckSize -le $oldLimit)","150 MiB gate passed=$($pckSize -le 150MB)","candidate limit bytes=$limit") |
 Set-Content -Encoding utf8 -LiteralPath "$dst/budget.log"
if($pckSize -gt $limit){throw "PCK 超出 $MaxPckMiB MiB 验收上限，请查看 budget.log"}
Copy-Item -LiteralPath $Template -Destination "$dst/FateCourtDuel.exe" -Force
& $Godot --headless --log-file "$dst/test.log" --main-pack "$dst/FateCourtDuel.pck" --quit-after 1200 -- --self-test --stage5b-regression
if($LASTEXITCODE -or (Select-String -LiteralPath "$dst/test.log" -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet) -or !(Select-String -LiteralPath "$dst/test.log" -Pattern "V5_CORE_PASS" -Quiet)){throw "发行包自检失败"}
foreach($marker in @('STAGE2_PACK_ASSETS_PASS','STAGE3A_GAMEPLAY_PASS','STAGE3B_GAMEPLAY_PASS','STAGE3C_GAMEPLAY_PASS','STAGE4_UI_PASS','STAGE4B_DEVELOPMENT_PASS','STAGE4D_CORE_AND_SCALE_PASS')){
 if(!(Select-String -LiteralPath "$dst/test.log" -Pattern $marker -Quiet)){throw "发行包缺少验收标志 $marker"}
}
if(($RequireStage3AArt -or $RequireStage3BArt -or $RequireStage3CArt) -and !(Select-String -LiteralPath "$dst/test.log" -Pattern '^STAGE3A_PASS$' -Quiet)){throw "Stage 3A 正式美术尚未齐备，请查看 test.log"}
if(($RequireStage3BArt -or $RequireStage3CArt) -and !(Select-String -LiteralPath "$dst/test.log" -Pattern '^STAGE3B_PASS$' -Quiet)){throw "Stage 3B 正式美术尚未齐备，请查看 test.log"}
if($RequireStage3CArt -and !(Select-String -LiteralPath "$dst/test.log" -Pattern '^STAGE3C_ART_READY$' -Quiet)){throw "Stage 3C 正式美术尚未齐备，请查看 test.log"}
if($RequireStage4Art -and !(Select-String -LiteralPath "$dst/test.log" -Pattern '^STAGE4_ART_READY$' -Quiet)){throw "Stage 4 正式美术尚未齐备，请查看 test.log"}
if($RequireStage4BArt -and !$RequireStage5CArt -and !(Select-String -LiteralPath "$dst/test.log" -Pattern '^STAGE4B_ART_READY$' -Quiet)){throw "发行包 E 图或标点未齐备，请查看 test.log"}
$qa=Join-Path $dst 'qa' 
New-Item -ItemType Directory -Force $qa | Out-Null
foreach ($suite in @('matrix','mobility','stage4','stage5a','stage5b','stage5c')) {
 $script=if($suite -in @('stage4','stage5a','stage5b','stage5c')){"qa-$suite.gd"}else{"qa-stage3c-$suite.gd"}
 $qaArgs=@('--')
 if($suite -eq 'matrix'){$qaArgs+="$qa/actions.tsv"}
 if($suite -eq 'stage4'){$qaArgs+="$qa"}
 if($suite -eq 'stage5b'){$qaArgs+='--stage5b-native-atlases'}
 if($suite -eq 'stage5b' -and $RequireStage5BArt){$qaArgs+='--require-stage5b-assets'}
 if($suite -eq 'stage5c' -and $RequireStage5CArt){$qaArgs+='--require-stage5c-assets'}
 if($suite -eq 'stage5c' -and $RequireStage4BArt -and $RequireStage5CArt){$qaArgs+='--require-stage4b-art'}
 if($suite -ne 'stage5c'){$qaArgs+='--stage5b-regression'}
 & $Godot --headless --log-file "$qa/$suite.log" --main-pack "$dst/FateCourtDuel.pck" --script (Join-Path $PSScriptRoot "tools/$script") @qaArgs
 if($LASTEXITCODE -or (Select-String -LiteralPath "$qa/$suite.log" -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet)){throw "发行包回归失败：$suite"}
 $marker=@{stage5a='^STAGE5A_GAMEPLAY_PASS$';stage5b='^STAGE5B_ENGINE_PASS$';stage5c='^STAGE5C_ENGINE_PASS$'}[$suite]
 if($marker -and !(Select-String -LiteralPath "$qa/$suite.log" -Pattern $marker -Quiet)){throw "发行包缺少验收标志 $marker"}
 if($suite -eq 'stage5c' -and $RequireStage4BArt -and $RequireStage5CArt -and !(Select-String -LiteralPath "$qa/$suite.log" -Pattern '^STAGE4B_ART_READY$' -Quiet)){throw "发行包 E 图或高清替代图集未齐备，请查看 qa/stage5c.log"}
}
& $Godot --headless --log-file "$qa/settings-restart.log" --main-pack "$dst/FateCourtDuel.pck" --script (Join-Path $PSScriptRoot 'tools/qa-stage4.gd') -- "$qa" restart --stage5b-regression
if($LASTEXITCODE -or (Select-String -LiteralPath "$qa/settings-restart.log" -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet)){throw "改键与音量重启复核失败"}
if ($CaptureStage4B) {
 & $Godot --audio-driver Dummy --resolution 800x600 --log-file "$qa/stage4b-captures.log" --main-pack "$dst/FateCourtDuel.pck" -- "--stage4b-captures=$qa/stage4b"
 if($LASTEXITCODE -or (Select-String -LiteralPath "$qa/stage4b-captures.log" -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet)){throw "Stage 4B 实机抓图失败"}
}
if ($CaptureStage5BEffects) {
 & $Godot --audio-driver Dummy --resolution 800x600 --log-file "$qa/effects.log" --main-pack "$dst/FateCourtDuel.pck" -- "--stage4-effects=$qa/effects"
 if($LASTEXITCODE -or (Select-String -LiteralPath "$qa/effects.log" -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet)){throw "Stage 5B 特效抓图失败"}
}
if ($CaptureStage4) {
 & $Godot --log-file "$qa/captures.log" --main-pack "$dst/FateCourtDuel.pck" -- "--stage4-captures=$qa"
 if($LASTEXITCODE -or (Select-String -LiteralPath "$qa/captures.log" -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet)){throw "发行包抓图失败"}
}
$archiveCode=@'
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

output = Path(sys.argv[1])
with ZipFile(output / "FateCourtDuel.zip", "w", compression=ZIP_DEFLATED) as archive:
    for name in ("FateCourtDuel.exe", "FateCourtDuel.pck"):
        archive.write(output / name, arcname=name)
'@
$archiveCode | & $zipPython.Source - $dst
if ($LASTEXITCODE) { throw "发行 ZIP 打包失败" }
} finally {
 $env:APPDATA=$priorRoaming
 $env:LOCALAPPDATA=$priorLocal
 $env:TEMP=$priorTemp
 $env:TMP=$priorTmp
 $cacheRoot=[IO.Path]::GetFullPath($cacheBase).TrimEnd([IO.Path]::DirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar
 $cachePath=[IO.Path]::GetFullPath($buildCache)
 if ($cachePath.StartsWith($cacheRoot,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $cachePath) -match '^\.fate-stage4-[0-9a-f]{32}$') {
  try {
   Remove-Item -LiteralPath $cachePath -Recurse -Force -ErrorAction Stop
  } catch {
   Write-Warning "未能清理本次构建的临时目录 $cachePath"
  }
 }
}

#Requires -Version 7.4
# Forge.cmd가 프로젝트 전용 PowerShell에서 실행한다.
param([ValidateSet('menu','chat','status','strata','web','open','stop','close-web','backup','tray')][string]$Action='menu')
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$state="$root\.forge"
$h="$root\bin\harness"
$trial="$root\bin\trial"
$node="$h\node-v24.24.0-win-x64"
$pw="$h\pwsh"
$env:DSH_HOME="$state\dsh"
$work="$root\agent-work"
foreach ($dir in $state,$env:DSH_HOME,$work) {
    if ([IO.Directory]::CreateDirectory($dir).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "링크 경로 확인 필요 $dir"}
}
# 관리하는 프로세스의 위치와 포트를 고정한다.
$programs=@{web="$node\node.exe";strata="$trial\cli\python\python.exe"}
$ports=@{web=3080;strata=18081}
function Test-ForgePort($port) {
    return [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $port
}
# PID 재사용으로 다른 프로그램을 닫지 않도록 시작 시각과 실행 경로를 대조한다.
function Get-ForgeProcess($key) {
    $file="$state\$key.json"
    if (!(Test-Path -LiteralPath $file)) {return}
    $saved=Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
    $proc=Get-Process -Id $saved.id -ErrorAction SilentlyContinue
    if ($proc -and $proc.StartTime.ToUniversalTime().Ticks -eq $saved.ticks -and $proc.Path -eq $programs[$key]) {return $proc}
}
function Stop-ForgeProcess($key) {
    $proc=Get-ForgeProcess $key
    if (!$proc) {Write-Host "$key 실행 기록과 일치하는 프로세스 없음";return}
    $proc.Kill($true)
    if (!$proc.WaitForExit(10000)) {throw "$key 종료 시간 초과"}
    if ($key -eq 'web') {Clear-Content -LiteralPath "$state\web.out.log"}
    Write-Host "$key 종료 완료"
}
# 인증 링크는 UI에서만 열고 콘솔에 출력하지 않는다.
function Open-ForgeBrowser {
    if (!(Get-ForgeProcess web)) {throw 'Harness를 먼저 시작하세요.'}
    $socket=Get-NetTCPConnection -LocalPort 3080 -State Listen
    if ($socket.LocalAddress -ne '127.0.0.1' -or $socket.OwningProcess -ne (Get-ForgeProcess web).Id) {throw 'Harness 수신 주소 확인 실패'}
    $line=Get-Content -LiteralPath "$state\web.out.log" -First 30 | Select-String -Pattern 'http://127\.0\.0\.1:3080/\?token=[a-zA-Z0-9_-]+' | Select-Object -First 1
    if (!$line) {throw 'Harness 접속 주소가 없습니다.'}
    Start-Process -FilePath $line.Matches[0].Value
}
function Show-ForgeStatus {
    foreach ($key in 'strata','web') {
        $proc=Get-ForgeProcess $key
        $info=if ($proc) {"PID $($proc.Id)"} else {'관리 프로세스 없음'}
        $port=$ports[$key]
        $live=if (Test-ForgePort $port) {'열림'} else {'닫힘'}
        Write-Host "$key  $port $live  $info"
    }
    & nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.free,temperature.gpu,power.draw --format=csv
    Write-Host ('SSD 여유 {0:N1} GB' -f ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).AvailableFreeSpace / 1e9))
}
function Start-ForgeProcess($key) {
    $port=$ports[$key]
    if ((Test-ForgePort $port) -or (Get-ForgeProcess $key)) {throw "$key 포트 또는 프로세스 사용 중"}
    $env:PATH="$node;$pw;$env:PATH"
    $env:NODE_PATH=''
    $env:npm_config_cache="$h\cache"
    $env:npm_config_userconfig="$h\.npmrc"
    if ($key -eq 'web') {
        # Harness는 별도 작업 폴더에서 실행하며 로컬 API 전용 자리표시자를 사용한다.
        $env:FORGE_LOCAL_KEY='local'
        $env:CUDA_VISIBLE_DEVICES='-1'
        $cwd=$work
        $params=@("$h\node_modules\@deepseek-ai\dsh\lib\bin.js",'web','--patch',"$root\forge-provider.yml")
        $params+=@('--host','127.0.0.1','--port','3080','--no-open')
    } else {
        # 변환이 필요할 때 자동 다운로드나 변환을 시작하지 않는다.
        $cwd="$trial\cli"
        $cfg="$cwd\strata-qwen4-35b-a3b-gsq-rco-iq3_xxs.json"
        $prep="$trial\data\models\qwen4-35b-a3b\prepared\GSQ-RCO-IQ3_XXS"
        foreach ($file in $cfg,"$prep\trunk40-GSQ-RCO-IQ3_XXS.gguf","$prep\mtp-rt-blk40\experts.bin","$prep\mtp-rt-blk40\dense.bin","$trial\data\packs\qwen4-35b-a3b-gsq-rco-iq3_xxs\dense.bin") {
            if (!(Test-Path -LiteralPath $file)) {throw 'GPU 작업 종료 후 Prepare-Strata.ps1을 실행하세요. 약 18GB 필요'}
        }
        $env:PYTHONUTF8='1'
        $env:STRATA_HOME="$trial\home"
        $params=@('serve\server.py','--engine','strata','--config',$cfg,'--host','127.0.0.1','--port','18081','--parallel','1','--offline')
    }
    $quoted=foreach ($value in $params) {'"'+$value+'"'}
    $proc=Start-Process -FilePath $programs[$key] -ArgumentList $quoted -WorkingDirectory $cwd -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$state\$key.out.log" -RedirectStandardError "$state\$key.err.log"
    # 시작 기록은 작업 폴더에만 보관한다.
    try {
        @{id=$proc.Id;ticks=$proc.StartTime.ToUniversalTime().Ticks} | ConvertTo-Json | Set-Content -LiteralPath "$state\$key.json"
        $deadline=(Get-Date).AddSeconds(180)
        do {
            Start-Sleep -Milliseconds 500
            if ($proc.HasExited) {throw "$key 실행 실패. 로그를 확인하세요."}
            if ((Get-Date) -gt $deadline) {throw '시작 시간 초과'}
            if (!(Test-ForgePort $port)) {continue}
            $listener=Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
            if (!$listener) {continue}
            if ($listener.LocalAddress -ne '127.0.0.1' -or $listener.OwningProcess -ne $proc.Id) {throw '주소 또는 실행 프로세스 불일치'}
            $path=if ($key -eq 'web') {'/'} else {'/v1/models'}
            try { $response=Invoke-WebRequest "http://127.0.0.1:$port$path" -TimeoutSec 5 -NoProxy -SkipHttpErrorCheck } catch {continue}
            if ($key -eq 'web' -and $response.StatusCode -eq 401 -and (Select-String -Quiet -LiteralPath "$state\web.out.log" -Pattern '127\.0\.0\.1:3080/\?token=')) {break}
            if ($response.StatusCode -eq 200) {break}
        } while ($true)
        Write-Host "$key 준비 완료 http://127.0.0.1:$port  PID $($proc.Id)"
    } catch {
        if (!$proc.HasExited) {$proc.Kill($true)}
        throw
    }
}
function Backup-ForgeHistory {
    if ((Get-ForgeProcess web) -or (Test-ForgePort 3080)) {throw '먼저 Harness를 종료하세요.'}
    # 오프라인 상태에서 Harness 기록과 설정을 백업한다. 브라우저 IndexedDB는 별도다.
    [IO.Directory]::CreateDirectory("$root\backups") | Out-Null
    $file="$root\backups\Harness-$(Get-Date -Format yyyyMMdd-HHmmss).zip"
    [IO.Compression.ZipFile]::CreateFromDirectory($env:DSH_HOME,$file)
    Write-Host "개인 설정과 인증 정보가 포함될 수 있습니다. 외부 공유 금지 $file"
}
# 메뉴 작업은 별도 프로세스로 분리해 환경 변수가 다음 작업에 남지 않게 한다.
$items=[ordered]@{'상태 확인'='status';'Harness 시작'='web';'Harness 종료'='close-web';'Strata 채팅 열기'='chat';'Strata 시작'='strata';'추론 서버 종료'='stop';'Harness 기록 백업'='backup';'Harness 브라우저 열기'='open'}
switch ($Action) {
    'status' {Show-ForgeStatus}
    'open' {Open-ForgeBrowser}
    'chat' {if (!(Get-ForgeProcess strata)) {throw 'Strata를 먼저 시작하세요.'}; Start-Process -FilePath 'http://127.0.0.1:18081/'}
    'stop' {Stop-ForgeProcess strata}
    'close-web' {Stop-ForgeProcess web}
    'backup' {Backup-ForgeHistory}
    'menu' {
        do {
            Write-Host "`nQwen Forge    [0] 나가기    [9] 시스템 트레이"
            $index=0
            foreach ($name in $items.Keys) { $index++; Write-Host "[$index] $name" }
            $pick=Read-Host '선택'
            if ($pick -eq '9') {Start-Process -FilePath "$pw\pwsh.exe" -WindowStyle Hidden -ArgumentList @('-NoProfile','-STA','-File',('"' + $PSCommandPath + '"'),'tray');return}
            elseif ($pick -match '^[1-8]$') {& "$pw\pwsh.exe" -NoProfile -File $PSCommandPath (@($items.Values)[[int]$pick-1])}
        } until ($pick -eq '0')
    }
    'tray' {
        Add-Type -AssemblyName System.Windows.Forms
        $icon=[Windows.Forms.NotifyIcon]::new()
        $icon.Icon=[Drawing.SystemIcons]::Application
        $icon.Text='Qwen Forge'
        $menu=[Windows.Forms.ContextMenuStrip]::new()
        foreach($name in $items.Keys) {
            $entry=$menu.Items.Add($name)
            $entry.Tag=$items[$name]
            $entry.add_Click({param($sender,$eventArgs)
                Start-Process -FilePath "$pw\pwsh.exe" -WindowStyle Hidden -ArgumentList @('-NoProfile','-File',('"' + $PSCommandPath + '"'),$sender.Tag) -RedirectStandardOutput "$state\tray-$($sender.Tag).log" -RedirectStandardError "$state\tray-$($sender.Tag).err.log" -Wait
                $msg=Get-Content "$state\tray-$($sender.Tag).log","$state\tray-$($sender.Tag).err.log" | Out-String
                [Windows.Forms.MessageBox]::Show($msg,'Qwen Forge') | Out-Null
            })
        }
        $menu.Items.Add('트레이 닫기').add_Click({[Windows.Forms.Application]::ExitThread()})
        $icon.ContextMenuStrip=$menu
        $icon.Visible=$true
        try {[Windows.Forms.Application]::Run()} finally {$icon.Dispose();$menu.Dispose()}
    }
    default {Start-ForgeProcess $Action}
}

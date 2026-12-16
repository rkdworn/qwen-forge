#Requires -Version 7.4
$ErrorActionPreference='Stop'
$promptText=$args -join ' '
$root=$PSScriptRoot
$h="$root\bin\harness"
$node="$h\node-v24.24.0-win-x64"
$pw="$h\pwsh\pwsh.exe"
if ($promptText -in '--help','-h') {
    Write-Host 'qwen | qwen "질문" | qwen --status | qwen --stop'
    Write-Host '대화 중 /new 새 세션, /exit 종료. 서버는 --stop으로 종료합니다.'
    return
}
if ($promptText -in '--status','--stop') {
    & $pw -NoProfile -File "$root\Forge.ps1" $promptText.TrimStart('-')
    exit $LASTEXITCODE
}
# Windows 시스템 폴더에서는 별도 작업 디렉터리를 사용한다.
if ($PWD.Path -eq $env:windir -or $PWD.Path.StartsWith("$env:windir\",[StringComparison]::OrdinalIgnoreCase)) {
    Set-Location -LiteralPath ([IO.Directory]::CreateDirectory("$root\agent-work").FullName)
}
# Forge가 관리하는 로컬 서버에만 연결한다.
function Confirm-LocalStrata {
    $record=Get-Content -LiteralPath "$root\.forge\strata.json" -Raw | ConvertFrom-Json
    $server=Get-Process -Id $record.id
    $listen=Get-NetTCPConnection -LocalPort 18081 -State Listen
    if ($server.StartTime.ToUniversalTime().Ticks -ne $record.ticks -or
        $server.Path -ne "$root\bin\trial\cli\python\python.exe" -or
        $listen.LocalAddress -ne '127.0.0.1' -or $listen.OwningProcess -ne $server.Id) {
        throw '18081 포트에서 Forge의 Strata 서버를 확인할 수 없습니다.'
    }
}
if ([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -notcontains 18081) {
    & $pw -NoProfile -File "$root\Forge.ps1" strata
    if ($LASTEXITCODE) {throw 'Strata 시작 실패'}
}
$env:DSH_HOME="$root\.forge\dsh"
$env:FORGE_LOCAL_KEY='local'
$env:PATH="$node;$h\pwsh;$env:PATH"
$env:CUDA_VISIBLE_DEVICES='-1'
$env:NODE_PATH=''
$session=''
$interactive=!$promptText
if ($interactive) {Write-Host "Qwen4 | $PWD | /new 새 대화 | /exit 종료"}
do {
    if ($interactive) {
        $promptText=Read-Host 'Qwen'
        if ($null -eq $promptText -or $promptText -in '/exit','/quit') {break}
        if ($promptText -eq '/new') {$session='';continue}
        if (!$promptText.Trim()) {continue}
    }
    Confirm-LocalStrata
    $params=@("$h\node_modules\@deepseek-ai\dsh\lib\bin.js",'headless','--patch',"$root\forge-provider.yml",'--json')
    if ($session) {$params+=@('--session-id',$session)}
    $done=$false
    # 콘솔 코드 페이지와 독립적으로 Harness의 입출력만 UTF-8로 처리한다.
    $utf8=[Text.UTF8Encoding]::new($false)
    $start=[Diagnostics.ProcessStartInfo]::new("$node\node.exe")
    $start.WorkingDirectory=$PWD.Path
    $start.UseShellExecute=$false
    $start.RedirectStandardInput=$true
    $start.RedirectStandardOutput=$true
    $start.StandardInputEncoding=$utf8
    $start.StandardOutputEncoding=$utf8
    foreach ($value in $params) {$start.ArgumentList.Add($value)}
    $start.ArgumentList.Add('-')
    $child=[Diagnostics.Process]::Start($start)
    try {
        $child.StandardInput.WriteLine($promptText)
        $child.StandardInput.Close()
        while ($null -ne ($line=$child.StandardOutput.ReadLine())) {
            if (!$line.Trim()) {continue}
            $eventRow=ConvertFrom-Json -InputObject $line -AsHashtable -DateKind String
            if ($eventRow.type -eq 'session') {$session=$eventRow.sessionId}
            if ($eventRow.type -eq 'final') {
                $session=$eventRow.sessionId
                Write-Output $eventRow.text
                $done=$true
            }
        }
        $child.WaitForExit()
        if ($child.ExitCode -or !$done) {throw 'Harness 응답 실패'}
    } finally {
        if (!$child.HasExited) {$child.Kill($true)}
        $child.Dispose()
    }
} while ($interactive)

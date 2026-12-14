# 8080 포트가 비어 있을 때만 두 서버를 순서대로 시험한다.
param([int]$Context=32768)
$ErrorActionPreference = 'Stop'
$base = 'http://127.0.0.1:8080'
if ([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains 8080) {
    throw '이미 8080 포트가 사용 중입니다.'
}

# 고정된 요청으로 모델 생성을 측정하고 워밍업은 제외한다.
$rows = foreach ($mode in 'base','mtp') {
    $server = & "$PSScriptRoot\Run-Server.ps1" -Context $Context -Background -Mtp:($mode -eq 'mtp')
    try {
        # 모델 로딩과 API 준비를 최대 5분 기다린다.
        $deadline = (Get-Date).AddMinutes(5)
        do {
            Start-Sleep -Seconds 2
            if ($server.HasExited) { throw "$mode 서버 종료. $mode.err.log 확인 필요" }
            if ((Get-Date) -gt $deadline) { throw '서버 준비 시간 초과' }
            try { $health = Invoke-RestMethod "$base/health" -TimeoutSec 3 }
            catch { $health = $null }
        } until ($health.status -eq 'ok')
        $model = (Invoke-RestMethod "$base/v1/models").data[0].id
        Write-Host "$mode $model"
        # 같은 시드와 프롬프트로 3회 측정한다.
        foreach ($i in 0..3) {
            $payload = @{
                model=$model
                messages=@(@{role='user';content='Write a detailed tutorial with Python code for implementing and testing a least recently used cache. Include at least 10 examples.'})
                max_tokens=384
                seed=42
                temperature=1.0
                top_p=0.95
                top_k=20
                stream=$false
            } | ConvertTo-Json -Depth 6
            $r = Invoke-RestMethod "$base/v1/chat/completions" -Method Post -ContentType 'application/json' -Body $payload -TimeoutSec 180
            if (!$r.timings.predicted_per_second) { throw '생성 속도 측정값 확인 필요' }
            if ($i -eq 0) { continue }
            # 생성 직후 장치 전체 VRAM을 기록한다.
            $mem = & nvidia-smi --query-gpu=memory.used,memory.free --format=csv,noheader,nounits -i 0
            $speed = [math]::Round($r.timings.predicted_per_second,2)
            Write-Host "$mode $i $speed tok/s $mem MiB"
            [pscustomobject]@{
                Mode=$mode; Run=$i; Context=$Context; Tokens=$r.usage.completion_tokens
                TokensPerSecond=$speed; UsedMiB=[int]($mem.Split(',')[0]); FreeMiB=[int]($mem.Split(',')[1])
                Drafted=$r.timings.draft_n; Accepted=$r.timings.draft_n_accepted
            }
        }
    } finally {
        # 이 스크립트가 시작한 프로세스만 종료한다.
        if ($server -and !$server.HasExited) {
            $server.Kill()
            $server.WaitForExit()
        }
    }
}
# 비교 결과를 작업 폴더에 보존한다.
$rows | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath "$PSScriptRoot\benchmark-$Context.csv"
$rows | Format-Table

# 두 실행 모드에서 동일한 모델과 컨텍스트 설정을 사용한다.
param([ValidateRange(1,2147483647)][int]$Context = 32768, [switch]$Mtp, [switch]$Background)
. "$PSScriptRoot\Common.ps1"
$exe = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'server-path.txt') -Encoding UTF8 -TotalCount 1
$usage = Test-ServerBuild $exe

# 단일 슬롯에 전체 컨텍스트를 할당하고 localhost에서만 서비스한다.
$options = @('-m',$body,'-ngl','99','-c',"$Context",'-np','1',
    '--host','127.0.0.1','--port','8080','--temp','1.0','--top-p','0.95','--top-k','20')

# 로컬 클라이언트가 고정된 모델 이름을 사용할 수 있게 한다.
if (Test-Option $usage '--alias') { $options += @('--alias','qwen4-iq3-xxs') }
# 브라우저 접근을 로컬 서버 및 로컬 Harness 주소로 제한한다.
if (Test-Option $usage '--cors-origins') {
    $options += @('--cors-origins','http://127.0.0.1:8080,http://127.0.0.1:3080')
}

# n-gram 행을 SSD에서 필요할 때 읽도록 지원되는 옵션을 명시한다.
if ((Test-Option $usage '--load-mode') -and (Test-Option $usage '--lazy-mode')) {
    $options += @('--load-mode','mmap','--lazy-mode','on')
}

# high를 명시할 수 없는 빌드는 모델 기본값을 사용한다.
if (Test-Option $usage '--reasoning-effort') {
    $options += @('--reasoning-effort','high')
} else { Write-Warning '--reasoning-effort 미지원. 모델 기본값 확인 필요' }

# MTP 지원이 불확실하면 비교 결과가 섞이지 않도록 중단한다.
if ($Mtp) {
    foreach ($flag in '--spec-type','draft-mtp','--spec-draft-n-max') {
        if (!(Test-Option $usage $flag)) { throw "$flag 지원 확인 필요. MTP 실행 중단" }
    }
    $options += @('--spec-type','draft-mtp','--spec-draft-n-max','3')
} elseif ((Test-Option $usage '--spec-type') -and $usage -match '--spec-type\s+none\b') {
    $options += @('--spec-type','none')
}

# 실행 때마다 전체 해시를 다시 읽지 않고 두 파일의 길이를 확인한다.
$current = Get-TablePath
if ((Get-Item -LiteralPath $body).Length -ne $bodySize -or
    (Get-Item -LiteralPath $current).Length -ne $tableSize) { throw 'Download-Model.ps1로 파일을 검증하세요.' }

# 명시적 --ple를 우선하고 이전에 이름을 바꿨다면 그 경로를 그대로 사용한다.
if (Test-Option $usage '--ple') {
    $options += @('--ple',$current)
} elseif ($current -ne $split) {
    # 같은 볼륨의 파일 이름과 위치만 변경하고 복사 및 덮어쓰기를 금지한다.
    if ((Get-Item -LiteralPath $table).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw '일반 파일 확인 필요' }
    [IO.File]::Move($table,$split)
    Write-Host "분할 파일 이름으로 변경 완료 $split"
}

# 백그라운드 테스트에서는 실행한 서버만 식별하도록 프로세스 객체를 반환한다.
if ($Background) {
    $mode = if ($Mtp) { 'mtp' } else { 'base' }
    $quoted = foreach ($arg in $options) { '"' + $arg + '"' }
    return Start-Process -FilePath $exe -ArgumentList $quoted -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$PSScriptRoot\$mode.out.log" -RedirectStandardError "$PSScriptRoot\$mode.err.log"
}

# 문자열 명령을 조립하지 않고 개별 인수를 전달한다.
& $exe @options
if ($LASTEXITCODE -ne 0) { throw "서버 종료 코드 $LASTEXITCODE. Qwen4 로드 및 CUDA 로그 확인 필요" }

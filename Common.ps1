# 공통 경로는 스크립트 위치를 기준으로 정한다.
$ErrorActionPreference = 'Stop'
$models = Join-Path $PSScriptRoot 'models'
$bodyName = 'Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf'
$tableName = 'ngram/Qwen4-35B-A3B-ngram-BF16.gguf'
$body = Join-Path $models $bodyName
$table = Join-Path $models $tableName
$split = Join-Path $models ($bodyName.Replace('00001-of','00002-of'))
$bodySize = 15537914144L
$tableSize = 40960917696L

# 실제 다운로드 전에 작업 드라이브의 여유 공간을 십진 GB로 검사한다.
function Assert-FreeSpace {
    $free = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($PSScriptRoot)).AvailableFreeSpace
    Write-Host ('SSD 여유 공간 {0:N2} GB' -f ($free / 1e9))
    if ($free -lt 60000000000L) { throw '여유 공간이 60 GB 미만이므로 중단합니다.' }
}

# 두 경로가 공존하면 덮어쓰기나 임의 선택을 피한다.
function Get-TablePath {
    if (Test-Path -LiteralPath $split) {
        if (Test-Path -LiteralPath $table) { throw 'n-gram 두 경로가 모두 존재합니다. 확인 필요' }
        return $split
    }
    return $table
}

# 도움말에서 옵션 이름 전체만 찾는다.
function Test-Option([string]$HelpText, [string]$Option) {
    return $HelpText -cmatch ('(?<![\w-])' + [regex]::Escape($Option) + '(?![\w-])')
}

# Windows PowerShell 5.1에서도 네이티브 stderr를 포함해 결과를 읽는다.
function Read-ServerInfo([string]$Exe, [string]$Flag) {
    $ErrorActionPreference = 'Continue'
    $result = & $Exe $Flag 2>&1 | Out-String -Width 4096
    if ($LASTEXITCODE -ne 0) { throw "$Flag 실패. CUDA DLL과 드라이버 확인 필요. $result" }
    return $result
}

# 도움말과 실제 CUDA 장치 목록을 검사한다.
function Test-ServerBuild([string]$Exe) {
    $usage = Read-ServerInfo $Exe '--help'
    foreach ($flag in '--ple','--reasoning-effort','--spec-type','draft-mtp','--spec-draft-n-max') {
        Write-Host "$flag = $(Test-Option $usage $flag)"
    }
    if (!(Test-Option $usage '--list-devices')) { throw '--list-devices 지원 확인 필요' }
    $gpu = Read-ServerInfo $Exe '--list-devices'
    Write-Host $gpu
    if ($gpu -notmatch '(?im)^\s*CUDA\d+\s*:.*3090') { throw 'CUDA 장치 목록에서 RTX 3090을 찾지 못했습니다.' }
    return $usage
}

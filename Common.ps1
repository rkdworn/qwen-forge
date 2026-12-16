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

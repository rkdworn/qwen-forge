# 고정 리비전에서 패치가 반영된 두 파일만 선택한다.
. "$PSScriptRoot\Common.ps1"
# 한국어 Windows에서 CLI 경고 문자의 CP949 인코딩 오류를 방지한다.
$env:PYTHONIOENCODING = 'utf-8'
$repo = 'ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF'
$revision = '5ad37d0645bfce69cab202c1077fad1243e25bed'
$files = @(
    @{ Name=$bodyName; Path=$body; Size=$bodySize; Hash='6c9edd5ee7913f23bb57160408b0f9c7acf9d92354b84dcaba7bdbc0a0e5b033' }
    @{ Name=$tableName; Path=(Get-TablePath); Size=$tableSize; Hash='7acac59cc1bc60d702b85cb99bee81f9912a011b91e6051f836af5d45f70ad49' }
)

# 다운로드가 필요하면 CLI 설치보다 먼저 디스크를 검사한다.
$missing = @($files | Where-Object { !(Test-Path -LiteralPath $_.Path -PathType Leaf) })
if ($missing.Count) {
    Assert-FreeSpace
    # 전용 가상환경에 huggingface-cli가 포함된 버전을 설치한다.
    $venv = Join-Path $PSScriptRoot '.hf-venv'
    $cli = Join-Path $venv 'Scripts\huggingface-cli.exe'
    if (!(Test-Path -LiteralPath $cli)) {
        & py -3.12 -m venv $venv
        if ($LASTEXITCODE -ne 0) { throw 'Python 3.12 및 py 실행기 확인 필요' }
        & (Join-Path $venv 'Scripts\python.exe') -m pip install 'huggingface_hub==0.36.0'
        if ($LASTEXITCODE -ne 0) { throw 'huggingface-cli 설치 실패' }
    }
}

# 이름을 바꾼 테이블도 기존 파일로 인정하고 손상되거나 오래된 파일은 보존한다.
foreach ($item in $files) {
    if (!(Test-Path -LiteralPath $item.Path -PathType Leaf)) {
        & $cli download $repo $item.Name --revision $revision --local-dir $models
        if ($LASTEXITCODE -ne 0) { throw "$($item.Name) 다운로드 실패" }
    }
    # 파일 크기와 전체 SHA-256을 대조한다.
    Write-Host "검증 중 $($item.Path)"
    if ((Get-Item -LiteralPath $item.Path).Length -ne $item.Size -or
        (Get-FileHash -LiteralPath $item.Path -Algorithm SHA256).Hash -ne $item.Hash) {
        throw "파일 불일치. 2026-12-07 이전 파일은 mtp-patch/patch_mtp.py 적용 여부 확인 필요. $($item.Path)"
    }
}
Write-Host 'IQ3_XXS 및 BF16 검증 완료'

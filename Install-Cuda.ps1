# 기본값은 RTX 3090용 Windows CUDA 12.4 x64 패키지다.
param([ValidatePattern('^\d+\.\d+$')][string]$Cuda = '12.4')
. "$PSScriptRoot\Common.ps1"
Assert-FreeSpace
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# 최신 순으로 공식 b 빌드와 같은 릴리스의 런타임을 짝지어 찾는다.
$releases = Invoke-RestMethod 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30'
$runtime = "cudart-llama-bin-win-cuda-$Cuda-x64.zip"
$release = $releases | Where-Object {
    !$_.draft -and $_.tag_name -match '^b\d+$' -and
    ([datetime]$_.published_at -gt [datetime]'2026-12-04') -and
    $_.assets.name -contains $runtime -and
    $_.assets.name -contains "llama-$($_.tag_name)-bin-win-cuda-$Cuda-x64.zip"
} | Sort-Object published_at -Descending | Select-Object -First 1
if (!$release) { throw "최근 30개 릴리스에서 CUDA $Cuda x64 조합을 찾지 못했습니다. 확인 필요" }
$tag = $release.tag_name
Write-Host "$tag  $($release.html_url)"

# 새 버전 폴더를 만들고 실패한 설치와 기존 설치를 분리한다.
$dir = Join-Path $PSScriptRoot "bin\$tag-cuda-$Cuda"
$exe = Join-Path $dir 'llama-server.exe'
$marker = Join-Path $dir '.verified'
if (!(Test-Path -LiteralPath $marker)) {
    [IO.Directory]::CreateDirectory($dir) | Out-Null
    foreach ($name in "llama-$tag-bin-win-cuda-$Cuda-x64.zip",$runtime) {
        # GitHub SHA-256과 일치하는 공식 ZIP만 해제한다.
        $asset = $release.assets | Where-Object name -eq $name
        $zip = Join-Path $dir $name
        if ($asset.digest -notmatch '^sha256:[a-f0-9]{64}$') { throw "$name 해시 확인 필요" }
        & curl.exe -fL --retry 3 -o $zip $asset.browser_download_url
        if ($LASTEXITCODE -ne 0) { throw "$name 다운로드 실패" }
        if ("sha256:$((Get-FileHash -LiteralPath $zip).Hash)" -ne $asset.digest) { throw "$name 해시 불일치" }
        Expand-Archive -LiteralPath $zip -DestinationPath $dir -Force
        Remove-Item -LiteralPath $zip
    }
    Set-Content -LiteralPath $marker -Value $tag
}

# 서버 옵션 및 장치 검사를 통과한 빌드만 실행 대상으로 등록한다.
Test-ServerBuild $exe | Out-Null
Set-Content -LiteralPath (Join-Path $PSScriptRoot 'server-path.txt') -Value $exe -Encoding UTF8
Write-Host 'CUDA 확인 완료. Qwen4 지원은 실제 모델 로드 시 최종 확인합니다.'

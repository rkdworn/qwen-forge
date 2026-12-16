# 비교 실험에 사용한 기존 Strata 배포본에서만 변환 파일을 재생성한다.
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Common.ps1"
$root=Join-Path $PSScriptRoot 'bin\trial'
$python="$root\cli\python\python.exe"
if (!(Test-Path -LiteralPath $python)) {throw 'Strata Terminal 0.1.80을 bin\trial\cli에 압축 해제하세요.'}
if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).AvailableFreeSpace -lt 22e9) {throw '변환용 SSD 여유 공간 22GB 필요'}
# 원본 두 파일만 명시하고 변환 후 서버는 자동으로 시작하지 않는다.
$env:STRATA_CONTROL_INSTALL='1'
$env:STRATA_HOME="$root\home"
$env:PYTHONUTF8='1'
$tablePath=Get-TablePath
if ((Get-Item -LiteralPath $body).Length -ne $bodySize -or (Get-Item -LiteralPath $tablePath).Length -ne $tableSize) {throw 'GGUF 파일 확인 필요'}
$params=@('--family','qwen4-35b-a3b','--model','GSQ-RCO-IQ3_XXS','--gguf-dir',$models,
    '--gguf-file',"shard1=$body",'--gguf-file',"shard2=$tablePath",'--data-dir',"$root\data",
    '--context','32768','--vision','no','--mtp','on','--loop','off','--effort','high',
    '--host','127.0.0.1','--port','18081','--no-browser','--no-start','--yes')
& $python "$root\cli\setup.py" @params
if ($LASTEXITCODE) {throw 'Strata 변환 실패'}

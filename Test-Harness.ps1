#Requires -Version 7.4
# 별도 세션으로 로컬 모델이 테스트 파일의 임의 문자열을 읽는지 확인한다.
param()
$ErrorActionPreference='Stop'
$h="$PSScriptRoot\bin\harness"
$node="$h\node-v24.24.0-win-x64"
$port=18081
$model='qwen4-35b-a3b-gsq-rco-iq3_xxs'
$models=Invoke-RestMethod "http://127.0.0.1:$port/v1/models" -NoProxy -TimeoutSec 30
if ($models.data.id -notcontains $model) {throw "모델 ID 확인 필요 $model"}
$test="$PSScriptRoot\.forge\checks\$([guid]::NewGuid().ToString('N'))"
$work=[IO.Directory]::CreateDirectory("$test\work")
$env:DSH_HOME="$test\home"
$env:FORGE_LOCAL_KEY='local'
$env:PATH="$node;$h\pwsh;$env:PATH"
$env:CUDA_VISIBLE_DEVICES='-1'
$params=@("$h\node_modules\@deepseek-ai\dsh\lib\bin.js",'headless','--patch',"$PSScriptRoot\forge-provider.yml")

$code='FORGE-'+[guid]::NewGuid().ToString('N').Substring(0,12)
Set-Content -LiteralPath "$work\check.txt" -Value $code
Push-Location $work.FullName
try {
    $answer=& "$node\node.exe" @params 'Use only the file read tool to read check.txt in the current directory. Reply with its exact contents only. No shell commands or edits.'
    if ($LASTEXITCODE -or ($answer -join '').Trim() -cne $code) {throw "Harness 파일 읽기 검증 실패. 테스트 폴더 $test"}
    Write-Host "$model Harness file read PASS"
} finally {Pop-Location}

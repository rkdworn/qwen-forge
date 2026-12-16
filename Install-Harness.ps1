# 전용 PowerShell 프로세스에서 실행해 환경 변수를 격리한다.
if (!$env:QF_INSTALL_CHILD) {
    $env:QF_INSTALL_CHILD='1'
    try {
        & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $PSCommandPath
        if ($LASTEXITCODE) { throw '설치 실패' }
    } finally { Remove-Item Env:QF_INSTALL_CHILD }
    return
}
# 공식 배포본의 SHA-256을 확인하고 시스템 PATH 변경 없이 설치한다.
$ErrorActionPreference='Stop'
$dir=Join-Path $PSScriptRoot 'bin\harness'
[IO.Directory]::CreateDirectory($dir) | Out-Null
Set-Location -LiteralPath $dir
$env:CUDA_VISIBLE_DEVICES='-1'
$env:PATH="$dir\node-v24.24.0-win-x64;$dir\pwsh;$env:PATH"
$env:npm_config_cache="$dir\cache"
$env:npm_config_userconfig="$dir\.npmrc"
$env:NODE_PATH=''
$base='https://nodejs.org/dist/v24.24.0'
$file='node-v24.24.0-win-x64.zip'
$checks=(Invoke-WebRequest -UseBasicParsing "$base/SHASUMS256.txt").Content
if ($checks -is [byte[]]) { $checks=[Text.Encoding]::UTF8.GetString($checks) }
if ($checks -notmatch "(?m)^([a-f0-9]{64})\s+node-v24\.24\.0-win-x64\.zip") {throw 'No checksum'}
$hash=$Matches[1]
curl.exe -fsSL --retry 2 "$base/$file" -o $file
if ((Get-FileHash $file).Hash -ne $hash) {throw 'Node hash'}
tar.exe -xf $file
if ($LASTEXITCODE) {throw 'node unpack'}
curl.exe -fsSL --retry 2 https://github.com/PowerShell/PowerShell/releases/download/v7.7.1/PowerShell-7.7.1-win-x64.zip -o shell.zip
if ((Get-FileHash shell.zip).Hash -ne '8f4c3878c8da9a5a599c23294fd585ab3c4269a4ec140cf18b7904cdca132a48'){throw 'pwsh hash'}
[IO.Directory]::CreateDirectory("$dir\pwsh") | Out-Null
tar.exe -xf shell.zip -C pwsh
if ($LASTEXITCODE) {throw 'pwsh unpack'}
& "$dir\node-v24.24.0-win-x64\node.exe" -v
& "$dir\pwsh\pwsh.exe" -NoProfile -Version
& "$dir\node-v24.24.0-win-x64\npm.cmd" install --prefix "$dir" --no-audit --no-fund --save-exact '@deepseek-ai/dsh@0.3.0-rc.2'
if ($LASTEXITCODE) {throw 'npm install failed'}

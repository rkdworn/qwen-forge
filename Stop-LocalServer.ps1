# 저장된 프로세스 번호와 실행 파일 경로가 일치할 때만 종료한다.
$ErrorActionPreference='Stop'
$number = [int](Get-Content -LiteralPath "$PSScriptRoot\active-server.pid" -TotalCount 1)
$exe = Get-Content -LiteralPath "$PSScriptRoot\server-path.txt" -TotalCount 1 -Encoding UTF8
$proc = Get-Process -Id $number -ErrorAction SilentlyContinue
if (!$proc) { Write-Host '서버가 이미 종료되었습니다.'; return }
if ($proc.Path -ne $exe) { throw '서버 실행 경로가 다르므로 종료하지 않습니다.' }
# 해당 백그라운드 서버가 종료될 때까지 기다린다.
$proc.Kill()
$proc.WaitForExit()

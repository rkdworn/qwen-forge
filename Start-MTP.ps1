# 같은 설정으로 최대 3개 토큰을 제안하는 MTP 모드를 실행한다.
param([int]$Context = 32768)
& "$PSScriptRoot\Run-Server.ps1" -Context $Context -Mtp

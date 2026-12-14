# 기본 모드로 OpenAI 호환 서버를 실행한다.
param([int]$Context = 32768)
& "$PSScriptRoot\Run-Server.ps1" -Context $Context

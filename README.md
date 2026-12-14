# Qwen Forge

Windows 11에서 llama.cpp CUDA로 Qwen4-35B-A3B IQ3_XXS를 실행하고 일반 모드와 MTP 모드의 생성 속도를 비교하는 PowerShell 스크립트 모음이다. 모델과 실행 파일은 설치 단계에서 별도로 받는다.

## RTX 3090 24GB 테스트 결과

2026-12-15에 b13269 CUDA 12.4와 GGUF 두 개로 검증했다. 서버 주소는 http://127.0.0.1:8080/v1 이며 모델 ID는 qwen4-iq3-xxs다. 웹 화면은 http://127.0.0.1:8080 에서 연다.

32K 슬롯 하나, 짧은 코딩 요청, 고정 시드, 384토큰 생성 기준이다. 워밍업 제외 3회의 생성 중앙값은 일반 115.85 tok/s, MTP 159.42 tok/s였다. 생성 직후 전체 GPU 사용량 중앙값은 각각 15963 MiB와 16704 MiB였다. MTP는 399개 중 249개를 수락했다. 긴 문맥이나 실제 에이전트 성능은 별도 측정이 필요하다. [측정 결과](benchmark-32768.csv)와 [DeepSeek Harness 및 Strata 연결 안내](Local-Agents.md)를 참고한다.

8080 포트가 비어 있을 때 .\Compare-Server.ps1로 재측정할 수 있다. 측정 후 두 프로세스가 종료되고 해당 크기의 CSV가 갱신된다.

## 설치

PowerShell에서 아래를 한 줄씩 실행한다. 폴더를 옮겼다면 경로를 수정한다. 실행 정책은 현재 창에만 적용된다. Python 3.12와 py 실행기가 필요하다.

```powershell
git clone https://github.com/rkdworn/qwen-forge.git
Set-Location -LiteralPath '.\qwen-forge'
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
py -3.12 --version
.\Install-Cuda.ps1
.\Download-Model.ps1
```

- [공식 릴리스](https://github.com/ggml-org/llama.cpp/releases) 최근 30개에서 매일 배포되는 prerelease 포함 최신 Windows CUDA 12.4 x64 b 빌드를 찾는다. 2026-12-15 확인한 [b13269](https://github.com/ggml-org/llama.cpp/releases/tag/b13269)의 예는 llama-b13269-bin-win-cuda-12.4-x64.zip과 cudart-llama-bin-win-cuda-12.4-x64.zip이다. 두 ZIP을 같은 폴더에 풀고 서버 경로를 server-path.txt에 기록한다. 폴더를 이동하면 이 경로도 수정한다.
- [PR #33626](https://github.com/ggml-org/llama.cpp/pull/33626)은 2026-12-03 병합됐다. 날짜는 후보 선정 기준이다. 지원 최소 버전은 확인 필요. 아래 명령으로 도움말과 CUDA0의 RTX 3090을 확인한다.

```powershell
$server = Get-Content -LiteralPath '.\server-path.txt' -TotalCount 1
& $server --version
& $server --help 2>&1 | Select-String -Pattern '--ple\b|--reasoning-effort\b|--spec-type\b|draft-mtp|--spec-draft-n-max\b'
& $server --list-devices
```

- [모델 리비전](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF/tree/5ad37d0645bfce69cab202c1077fad1243e25bed)의 두 파일은 총 56,498,831,840바이트다. 전용 .hf-venv의 huggingface-cli download에 정확한 파일명과 --local-dir을 전달한다. mmproj는 받지 않는다. 신규 다운로드 전 60 GB 미만이면 중단하므로 부분 다운로드 후 재시도할 때도 이 조건이 적용된다.
- 두 파일이 모두 있으면 다운로드 없이 해시만 검사한다. 2026-12-07 이전 본체는 [모델 카드](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF)의 mtp-patch/patch_mtp.py 안내를 확인한다. 다른 해시의 기존 파일은 자동 패치하거나 덮어쓰지 않는다.
- --ple가 없으면 models 내부에서 ngram 하위 파일을 본체 옆의 두 번째 분할 파일명으로 이동한다. 복사나 링크를 만들지 않는다. 기본 mmap을 유지한다. --ple 자체는 추가 파일 경로 지정 옵션이다. 시작 로그의 CPU_Mapped, CUDA 버퍼, 오프로드 레이어 수와 실제 VRAM을 함께 확인한다. SSD에서 매핑된 페이지는 시스템 RAM 캐시를 사용할 수 있다.

## 실행 및 확인

```powershell
.\Start-Server.ps1
```

서버가 준비되면 다른 PowerShell 창에서 다음을 실행한다. 시작 로그에 Qwen4 아키텍처가 표시되고 두 파일이 로드되며 아래 요청에서 응답이 와야 최종 확인된다. unknown model architecture가 나타나면 빌드 지원 확인 필요.

```powershell
$base = 'http://127.0.0.1:8080'
Invoke-RestMethod "$base/health"
$id = (Invoke-RestMethod "$base/v1/models").data[0].id
$payload = @{
    model = $id
    messages = @(@{role='user'; content='Explain how an SSD works in 200 words.'})
    max_tokens = 512
    temperature = 1.0
    top_p = 0.95
    top_k = 20
} | ConvertTo-Json -Depth 5
$r = Invoke-RestMethod "$base/v1/chat/completions" -Method Post -ContentType 'application/json' -Body $payload
$r.choices[0].message
$r.usage
$r.timings
```

- 기본 포트는 8080이고 슬롯은 하나다. --reasoning-effort가 있으면 high를 전달한다. 없으면 경고 후 생략한다. 클라이언트가 샘플링 값을 보내면 서버 기본값보다 우선할 수 있다.
- 서버 창에서 Ctrl+C로 종료한 다음 아래 명령으로 교체한다. MTP 관련 도움말 세 항목 중 하나라도 없으면 중단한다.

```powershell
.\Start-MTP.ps1
```

각 모드에서 워밍업 한 번을 제외하고 동일 요청을 3~5회 반복한다. 서버 로그의 생성 eval time 기준 tokens/s 중앙값을 비교한다. prompt eval time은 제외한다. MTP 로그에서 draft-mtp 활성화와 제안 토큰 수락 여부도 확인한다.

## 메모리 조정

별도 창에서 긴 입력과 생성 도중 최저 memory.free를 기록한다. Ctrl+C로 모니터링을 끝낸다.

```powershell
nvidia-smi --query-gpu=name,memory.total,memory.used,memory.free --format=csv -l 1
```

경험적 시작 기준으로 32768에서 피크 부하 중 3072 MiB 이상 여유가 지속될 때만 40960을 시험한다. 매번 서버를 종료하고 재시작한다.

```powershell
.\Start-Server.ps1 -Context 40960
# 기본 서버 종료 후 같은 크기로 비교한다.
.\Start-MTP.ps1 -Context 40960
```

각 모드에서 KV 버퍼 증가량을 확인하고 다음 8192 증가 후에도 2048 MiB 정도 남을 것으로 예상될 때 49152를 시험한다. 모델의 로그상 학습 컨텍스트 한도도 확인한다. 메모리 부족, 작업 관리자의 공유 GPU 메모리 급증, 속도 급락이 있으면 이전 크기로 되돌린다. 이 기준은 보장치가 아니다.

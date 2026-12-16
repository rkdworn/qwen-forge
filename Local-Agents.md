# Qwen Forge 실행 관리

[Forge.cmd](Forge.cmd)를 더블클릭한다. 메뉴를 여는 것만으로는 모델이 시작되지 않는다. 새 PC에서는 README의 모델 설치와 Install-Harness.ps1 실행이 먼저 필요하다.

| 메뉴 | 기능 |
|---|---|
| 1 | 포트, 프로세스, GPU 사용률, VRAM, 온도, 소비전력 및 SSD 여유 확인 |
| 2 | DeepSeek Harness 웹 서버 시작 |
| 3 | 관리자가 시작한 Harness 종료 |
| 4 | Strata 채팅 열기 |
| 5 | 준비된 Strata 시작 (18081, 32K, MTP) |
| 6 | 관리자가 시작한 추론 서버 종료 |
| 7 | Harness를 닫은 뒤 기록과 설정을 backups 폴더에 ZIP으로 저장 |
| 8 | 인증 링크로 브라우저에서 Harness 열기 |
| 9 | 시스템 트레이로 전환. 아이콘을 우클릭해 작업 선택 |
| 0 | 메뉴만 닫기. 서버는 유지 |

## DeepSeek Harness

5 → 2 → 8 순서로 실행하고 새 대화에서 forge-strata를 선택한다. 에이전트의 기본 작업 폴더는 agent-work다. 셸 명령과 파일 변경은 내용을 확인한 뒤 승인한다. 종료할 때는 3 → 6을 선택한다. Forge 밖에서 실행한 서버는 원래 실행 창에서 종료한다.

웹 서버는 127.0.0.1:3080에서만 수신하며 첫 접근에는 인증 링크가 필요하다. [로컬 모델 설정](forge-provider.yml)은 OpenAI Chat Completions를 사용한다. 실제 클라우드 키는 필요 없다. 설정과 세션은 .forge/dsh에 저장된다. .forge와 backups에는 인증 정보가 포함될 수 있으므로 공유하지 않는다. 7번은 Harness 전용이며 기존 llama.cpp 웹 채팅은 브라우저에 별도로 남는다.

[공식 Harness](https://github.com/deepseek-ai/deepseek-harness) 0.3.0-rc.2와 Node.js 24.24.0, PowerShell 7.7.1을 bin/harness에 설치한다. 시스템 PATH 변경은 없다. [공급자 문서](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/user/guide/providers.md)를 참고한다.

## Strata

[Strata](https://github.com/Niko1221/Strata/releases/tag/v0.2.31) Terminal 0.1.80의 Windows x64 Control ZIP을 bin/trial/cli에 풀고 최초 한 번만 아래 명령으로 준비한다. 변환 파일은 약 17.44GB이며 기존 두 GGUF를 그대로 사용한다. 이미지 입력은 꺼져 있다. 변환이 끝난 PC에서는 바로 5 → 2 → 8로 시작한다.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Prepare-Strata.ps1
```

기존 세션에서 이전 모델을 참조하는 경우 새 대화에서 forge-strata를 선택한다.

## 연동 검증

추론 서버가 준비된 후 아래 명령을 실행한다. 별도 테스트 폴더에 임의 문자열을 만들고 Harness에 파일 읽기를 요청한 뒤 결과가 일치하는지 검사한다.

```powershell
.\bin\harness\pwsh\pwsh.exe -NoProfile -File .\Test-Harness.ps1
```

2026-12-16에 두 엔진 모두 파일 읽기 검증을 통과했다. [32K MTP 비교 기록](benchmark-engines-20261216.csv)은 47토큰 입력에 대해 384토큰을 생성한 요청의 전체 소요 시간 기준이다. 첫 요청을 제외한 세 번의 중앙값은 Strata 249.82 tok/s, llama.cpp 155.83 tok/s다. 두 엔진 모두 추론 도중 토큰 한도에 도달했다. 최종 답변의 품질은 이 수치로 비교할 수 없다. Strata의 코딩용 빠른 튜닝은 총 5회 실행 후 기존 설정을 유지했다.

## 참고 벤치마크

[RTX 3090 단일 GPU 실험](https://www.reddit.com/r/Qwen_AI/comments/1yfpl77/qwen435ba3b_on_one_rtx_3090_tested_with_real/)은 64GB RAM, 64K 컨텍스트, llama.cpp IQ3_XXS로 코딩 에이전트 생성 중앙값 168.6 tok/s를 보고했다. 짧은 요청은 194.4 tok/s였다. 이 PC에서 측정한 숫자와 직접 비교하기에는 입력 길이, 메모리, 소프트웨어 설정이 다르다. [릴리스 토론](https://www.reddit.com/r/LocalLLaMA/comments/1ye58hn/release_qwen4_35b_a3b_gsqrco/)의 공개 바인딩이나 KV 양자화 설정은 기본 실행에 적용하지 않았다.

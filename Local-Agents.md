# 로컬 Qwen4와 DeepSeek Harness, Strata

2026-12-15 기준. 현재 설치 대상은 llama.cpp다. 아래 도구는 추가 설치하지 않았다.

## 연결 구조

DeepSeek Harness(DSH) → OpenAI Chat Completions → llama-server 또는 Strata → IQ3_XXS와 BF16 n-gram

두 엔진을 동시에 실행하면 24GB GPU 메모리가 부족해질 수 있다. 엔진은 한 번에 하나만 실행한다. 32GB 시스템 RAM에서 40.96GB 테이블을 다 읽어 둘 수 없으므로 SSD 지연, 특히 첫 요청과 긴 프롬프트의 속도도 함께 비교한다.

## DeepSeek Harness

[공식 설치법](https://github.com/deepseek-ai/deepseek-harness)과 [공급자 설정](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/user/guide/providers.md)을 참조했다.

현재 PC의 Node.js는 24.13.0이다. [npm 메타데이터](https://registry.npmjs.org/@deepseek-ai%2fdsh/latest)에서 확인한 0.3.0-rc.2의 요구 버전은 ^24.22.3 또는 >=26.13.1이다. 호환되는 Node.js 환경에서 실행한다. Windows에서 에이전트가 셸 명령까지 쓰려면 [공식 셸 문서](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/shell/README.md)의 pwsh 실행기도 확인한다. 이 PC는 Windows PowerShell 5.1은 있지만 PATH에서 pwsh를 찾지 못했다.

```powershell
# 현재 API가 제공하는 정확한 모델 ID를 확인한다.
(Invoke-RestMethod 'http://127.0.0.1:8080/v1/models').data.id
# 설치 전 요구 버전을 재확인한다.
npm.cmd view '@deepseek-ai/dsh@0.3.0-rc.2' engines
# 별도 작업 폴더에서 웹 인터페이스를 연다.
npx.cmd '@deepseek-ai/dsh@0.3.0-rc.2' web --no-open
```

브라우저에서 http://127.0.0.1:3080 을 열고 Settings → Models에 사용자 지정 공급자를 추가한다. 처음에는 파일 쓰기나 명령 실행 없이 채팅부터 확인한다.

| 설정 | 값 |
|---|---|
| API protocol | OpenAI Chat Completions (openai-completions) |
| Base URL | http://127.0.0.1:8080/v1 |
| API key | 인증 없는 로컬 서버에서 필수 입력란이면 local 사용 |
| Model ID | qwen4-iq3-xxs 또는 위 API가 반환한 실제 ID |
| Context window | 32768 |
| Max output tokens | 처음에는 4096 권장 |
| Input types | Text |
| Reasoning levels | 처음에는 비워 서버 기본 high 사용 |

모델 선택기에서 추가한 로컬 모델을 선택한다. 도구 호출에 문제가 있으면 llama-server의 chat template 로그와 tool_calls 응답을 먼저 확인한다. [Qwen의 DSH 예제](https://docs.qwencloud.com/developer-guides/clients-and-developer-tools/deepseek-harness)는 공급자 설정 구조만 참고하고 클라우드 주소나 키는 사용하지 않는다.

## Strata

[공식 저장소](https://github.com/Niko1221/Strata)에서 Windows와 RTX 30 시리즈를 지원한다. [터미널 문서](https://github.com/Niko1221/Strata/blob/main/docs/TERMINAL_LAUNCH.md)에 따르면 --model-path는 기존 GGUF를 제자리에서 사용한다. 현재처럼 ngram 하위 폴더에 별도 이름으로 둔 BF16 파일의 자동 인식은 확인 필요. 설치 후 아래 명령은 계획만 조회한다.

```powershell
# 현재 작업 폴더의 실제 파일 경로를 사용한다.
$body = (Resolve-Path -LiteralPath '.\models\Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf').Path
# 재다운로드, 추가 변환 파일, 두 번째 샤드 인식 여부를 먼저 확인한다.
strata launch --plan --model-path "$body" --context 32768 --vision off --parallel 1 --drafting mtp --access local --port 8080
```

두 파일이 인식되고 추가 모델 다운로드가 0인지 확인한다. 인식 실패 시 자동 설치를 진행하지 않는다. [공식 분할 파일 테스트](https://github.com/Niko1221/Strata/blob/main/terminal/tools/test_setup_own_qwen4_shards.py)는 두 파일이 같은 폴더에 번호 순으로 있는 경우를 다룬다. 현재 llama.cpp에서 --ple가 지원되므로 이번 작업에서는 파일을 임의로 옮기지 않는다.

기존 서버를 종료한 뒤 계획에서 --plan을 제거하면 실행할 수 있다. Strata의 실제 API 주소, 인증 설정과 모델 ID를 확인해 DSH에 반영한다. 기본 KV 정밀도와 추측 디코딩 설정이 다르므로 처리량을 비교할 때 기록한다.

## 참고 벤치마크

[RTX 3090 단일 GPU 실험](https://www.reddit.com/r/Qwen_AI/comments/1yfpl77/qwen435ba3b_on_one_rtx_3090_tested_with_real/)은 64GB RAM, 64K 컨텍스트, llama.cpp IQ3_XXS로 코딩 에이전트 생성 중앙값 168.6 tok/s를 보고했다. 짧은 요청은 194.4 tok/s였다. 이 PC에서 측정한 숫자와 직접 비교하기에는 입력 길이, 메모리, 소프트웨어 설정이 다르다. [릴리스 토론](https://www.reddit.com/r/LocalLLaMA/comments/1ye58hn/release_qwen4_35b_a3b_gsqrco/)의 공개 바인딩이나 KV 양자화 설정은 기본 실행에 적용하지 않았다.

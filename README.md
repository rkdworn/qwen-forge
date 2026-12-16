# Qwen Forge

Windows 11에서 RTX 3090으로 Qwen4-35B-A3B IQ3_XXS를 실행한다. Strata가 로컬 추론을 담당하고 DeepSeek Harness가 코딩 에이전트로 동작한다.

## 실행

준비된 PC에서는 [Forge.cmd](Forge.cmd)를 열고 5 → 2 → 8 순서로 실행한다. Strata 자체 채팅은 5 → 4로 연다. 종료는 3 → 6이다. [메뉴와 검증 방법](Local-Agents.md)을 참고한다.

- OpenAI 호환 API는 http://127.0.0.1:18081/v1 에서 제공한다.
- 모델 ID는 qwen4-35b-a3b-gsq-rco-iq3_xxs다.
- Harness는 127.0.0.1의 3080 포트를 사용한다. 8번 메뉴가 인증 링크를 연다.

## 새 PC에서 설치

Python 3.12와 py 실행기, NVIDIA 드라이버가 필요하다. [공식 Windows x64 Strata Control 0.1.80](https://github.com/Niko1221/Strata/releases/tag/v0.2.31) ZIP을 bin/trial/cli 폴더에 풀어 setup.py가 바로 아래에 위치하도록 한다. 모델 두 파일은 약 56.50GB이고 별도로 약 17.44GB의 변환 파일과 런타임 공간이 필요하다. 다운로드 시작 시 60GB, 변환 시작 시 22GB의 여유 공간을 각각 검사한다.

프로젝트 폴더에서 다음 명령을 실행한다.

```powershell
Set-ExecutionPolicy -Scope Process RemoteSigned
.\Download-Model.ps1
.\Install-Harness.ps1
.\Prepare-Strata.ps1
.\Forge.cmd
```

[모델 카드](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF)의 IQ3_XXS 본체와 BF16 n-gram을 검증한 뒤 사용한다. 이미지 입력은 끈다.

## 측정 자료

[엔진 비교](benchmark-engines-20261216.csv)와 [이전 llama.cpp MTP 비교](benchmark-32768.csv)는 당시 환경의 기록이다. 기존 llama.cpp 설치 방법은 [초기 커밋](https://github.com/rkdworn/qwen-forge/tree/3263990)에 보존되어 있다.

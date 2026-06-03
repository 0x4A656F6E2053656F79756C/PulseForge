# macOS Export Checklist

## 1. Godot 설치

```bash
./tools/setup_macos.sh
```

또는 공식 macOS Universal 빌드를 다운로드해 `/Applications/Godot.app`에 둡니다.

## 2. 프로젝트 열기

```bash
./tools/run_project.sh
```

Godot Editor에서 프로젝트를 연 뒤, 먼저 한 번 실행해 오디오와 노트 타이밍을 확인합니다.

## 3. Export templates 설치

Godot 메뉴에서 `Editor > Manage Export Templates`를 열고 현재 Godot 버전에 맞는 templates를 설치합니다.

## 4. macOS preset 만들기

`Project > Export`에서 macOS preset을 추가합니다.

- Export path: `builds/mac/PulseForge.zip`
- Bundle identifier: 예시 `com.yourname.pulseforge`
- Architecture: Universal 또는 기본 Universal 2 설정

## 5. 로컬 테스트

처음에는 unsigned export로 로컬 테스트가 가능합니다. 다운로드 배포용으로는 Gatekeeper 때문에 코드사이닝과 notarization을 준비해야 합니다.

## 6. 공개 배포

공개 다운로드나 스토어 배포를 목표로 하면 다음이 필요합니다.

- Apple Developer Program
- Developer ID Certificate
- Xcode command line tools
- Godot export preset의 code signing/notarization 설정
- 외부 에셋 크레딧과 라이선스 문서


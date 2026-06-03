# Tooling Analysis

## 추천 엔진

1. **Godot 4.6.x stable**
   - 무료, MIT 라이선스, 팀/개인 배포 부담이 작습니다.
   - macOS export가 Universal 2 `.app` 번들을 지원합니다.
   - 2D 리듬게임에 필요한 씬, UI, 오디오 API를 한 프로젝트 안에서 다룰 수 있습니다.

2. **Unity**
   - 상용 에셋과 플러그인이 많고 모바일/콘솔 확장에 강합니다.
   - 라이선스/런타임 정책 변화와 프로젝트 무게가 부담이 될 수 있어, 초기 개인 리듬게임에는 Godot보다 과합니다.

3. **LÖVE / Lua**
   - 가볍고 빠르지만, 배포/툴링/에디터/에셋 파이프라인을 더 직접 구성해야 합니다.
   - 작은 프로토타입에는 좋지만 장기적으로 채보 에디터와 배포 자동화를 붙이면 관리 부담이 커질 수 있습니다.

현재 프로젝트는 **Godot + GDScript**로 시작합니다. 이유는 비용이 없고, macOS 배포가 직접적이며, 리듬게임 타이밍 코드를 엔진 API 위에서 명확히 작성할 수 있기 때문입니다.

## 추천 프로그램

- **Godot 4.6.x stable**: 게임 엔진/에디터.
- **Homebrew**: Godot, ffmpeg 등 개발 도구 설치.
- **Git**: 버전 관리.
- **Python 3**: 간단한 툴 제작, 오디오/채보 생성, 변환 스크립트.
- **Audacity**: 무료 오디오 편집.
- **REAPER**: 본격적인 음악 편집/믹싱이 필요할 때 유료지만 강력한 선택지.
- **Aseprite 또는 Krita**: 픽셀아트/2D 아트 제작.
- **ffmpeg**: 오디오 포맷 변환과 볼륨 정규화 자동화.

## 리듬게임 타이밍 원칙

- 화면 프레임 시간이 아니라 **음악 재생 위치**를 기준으로 노트를 움직이고 판정합니다.
- 오디오는 버퍼와 출력 장치 때문에 지연이 생깁니다. Godot 문서가 제안하는 것처럼 `get_playback_position() + get_time_since_last_mix() - get_output_latency()` 형태로 보정합니다.
- 플레이어마다 장치 지연이 달라서, 최종 게임에는 오프셋 보정 화면이 필요합니다. 이 스타터에는 5ms 단위 오프셋 조절만 넣었습니다.

## 배포 메모

- Godot macOS export는 공식 export templates가 필요합니다.
- macOS에서 다운로드 앱을 부드럽게 실행시키려면 코드사이닝과 notarization이 필요합니다.
- App Store 배포 또는 Gatekeeper 경고 없는 배포를 하려면 Apple Developer Program과 Developer ID Certificate 준비가 필요합니다.

## 참고 링크

- Godot macOS 다운로드: https://godotengine.org/download/macos/
- Godot 오디오 동기화 문서: https://docs.godotengine.org/en/stable/tutorials/audio/sync_with_audio.html
- Godot macOS export 문서: https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html


# PulseForge

macOS 배포까지 염두에 둔 Godot 4 리듬게임 스타터 프로젝트입니다. 현재 버전은 전체화면 실행, 메인 화면, 4K/5K/6K 탭형 곡 선택, 난이도 선택, 설정 화면, 홀드 노트, 100만 점 고정 스코어, Fast/Slow 타이밍 표시, 노트 오프셋, 무료 곡 18개, 곡별 AI 생성 채보를 포함합니다.

## 왜 Godot인가

- Godot 4는 무료/오픈소스이고, macOS용 Universal 2 앱 번들로 내보낼 수 있어 Apple Silicon과 Intel Mac을 함께 겨냥하기 좋습니다.
- 리듬게임에 중요한 오디오 동기화 API가 문서화되어 있습니다. 이 프로젝트는 `AudioStreamPlayer.get_playback_position()`, `AudioServer.get_time_since_last_mix()`, `AudioServer.get_output_latency()`를 사용합니다.
- C#/.NET 없이 GDScript로 시작해서 의존성을 줄였습니다. 게임 규모가 커지면 C#이나 네이티브 오디오 미들웨어를 검토할 수 있습니다.

## 폴더 구조

```text
assets/
  audio/          # SFX와 라이선스가 확인된 무료 음악
  art/            # 아이콘, UI/노트 스킨
data/charts/      # JSON 채보
docs/             # 툴/에셋/배포 분석
scenes/           # Godot 씬
scripts/          # GDScript
tools/            # macOS 세팅, 실행, 에셋 생성 스크립트
builds/mac/       # macOS export 산출물 위치
```

## 시작하기

```bash
./tools/check_env.sh
./tools/run_project.sh
```

짧게 실행 로그만 확인하려면 다음처럼 실행할 수 있습니다.

```bash
./tools/run_project.sh --quit-after 3
```

Godot이 설치되어 있지 않으면 다음 중 하나를 사용하세요.

```bash
./tools/setup_macos.sh
```

또는 공식 다운로드 페이지에서 Godot 4 macOS Universal 빌드를 받아 실행해도 됩니다.

Windows 이전, `user://` 데이터 백업/복원, GitHub private repository 저장 절차는 `docs/portability-github.md`에 정리했습니다.

## 조작

- 메인 화면: `Up` / `Down`, `Enter` 또는 `Space`
- 곡 선택: `Left` / `Right`로 4K/5K/6K 탭 전환, `Up` / `Down`으로 곡 선택, `Enter` 또는 `Space`로 난이도 선택
- 난이도 선택: `Up` / `Down`으로 난이도 선택, `Enter` 또는 `Space`로 시작
- 설정: 메인 메뉴 `SETTINGS` 또는 곡 선택/플레이 중 `Tab` / `O`
- 설정 화면: `Up` / `Down`으로 항목 선택, `Left` / `Right`로 값 조절
- 노트 스피드: 기본 `4x`, 설정 화면에서 `1x`부터 `5x`까지 `0.25x` 단위로 선택
- 노트 오프셋: 설정 화면의 `NOTE OFFSET` 또는 플레이 중 `[` / `]` 로 5ms씩 조절. 음악 재생 위치는 바꾸지 않고 차트/노트/판정 기준 시간만 이동합니다.
- 설정 저장: 노트 스피드와 오프셋은 Godot 사용자 데이터의 `settings.json`에 자동 저장됩니다.
- 4K 플레이: `D`, `F`, `J`, `K`; 홀드 노트는 같은 키를 길게 누르기
- 5K 플레이: `D`, `F`, `Space`, `J`, `K`
- 6K 플레이: `S`, `D`, `F`, `J`, `K`, `L`
- 재시작: `R`
- 뒤로: `Esc`
- 곡 시작: 난이도 선택 후 3초 카운트다운, 1초 노트 진입 시간 뒤 음악이 시작됩니다.

## 판정과 점수

- 만점은 채보 길이와 관계없이 `1,000,000`점입니다.
- 현재 판정 창은 `PERFECT ±45ms`, `GREAT ±90ms`, `GOOD ±135ms`, `MISS ±180ms`입니다.
- 홀드 끝 판정은 너무 일찍 떼서 MISS가 되지 않는 한 최고 판정으로 처리됩니다.
- 판정 순간에 `FAST`, `SLOW`, `SYNC`와 ms 차이를 표시합니다.
- 결과 화면은 플레이 화면 위 팝업이 아니라 별도 분석 화면으로 전환됩니다.
- 결과 화면에는 0ms 기준 Fast/Slow 산점도, 축 눈금, 평균, 표준편차, 평균 절대 오차, 최대 Fast/Slow, 최대 콤보, 사용한 속도와 오프셋이 표시됩니다.

## 수록 데이터

초기 테스트용 더미 곡과 더미 채보는 현재 프로젝트에서 제거했습니다. 성공 판정 키음은 꺼져 있고, 현재 루트 효과음 파일은 실패 피드백용 `miss.wav`만 남아 있습니다.

OutFox Serenity All-in-One v2.5에서 명시적인 CC/Attribution 계열 음악 라이선스가 있는 곡 18개와 난이도 라벨이 있는 인간 제작 채보 129개도 가져왔습니다. 이 중 86개는 4K `dance-single`, 33개는 5K `pump-single`/`gdgf-five`/`ez2-single`, 10개는 6K `kb6-single` 채보입니다.

관련 파일은 `assets/audio/outfox_serenity/`, `data/charts/outfox_serenity/`, `docs/licenses/outfox_serenity/`에 있습니다. 자세한 출처와 배포 시 주의할 라이선스 메모는 `docs/imported-assets.md`를 확인하세요.

ML 생성 실험으로 reward rerank를 거친 게임용 AI 채보도 `data/charts/generated/`에 들어 있습니다. 현재는 OutFox Serenity 18곡마다 `AI Hard`와 `AI Challenge`를 1개씩, 총 36개 4K 생성 채보가 들어 있습니다.

`data/charts/generated_5k/`와 `data/charts/generated_6k/`에는 위 AI 채보를 각각 5K, 6K 레이아웃으로 확장한 채보가 36개씩 들어 있습니다. 곡 선택 화면은 4K, 5K, 6K를 별도 탭으로 보여 주며, 게임은 차트의 `meta.lane_count`를 보고 입력과 레인 수를 자동 전환합니다.

OutFox Serenity 원본 압축 파일을 다시 받은 뒤 재변환하려면 다음 명령을 사용합니다.

```bash
./tools/import_outfox_serenity.py
```

## 다음 개발 순서

1. 플레이 피드백을 reward dataset에 반영
2. 수동 채보 에디터 또는 외부 채보 포맷 변환기 추가
3. 입력 지연 보정 화면 추가
4. 노트/레인 스킨, 히트 이펙트, 결과 화면 개선
5. macOS export template, 코드사이닝, notarization 준비

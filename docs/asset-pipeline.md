# Asset Pipeline

## 음악

- 프로토타입과 실제 게임 모두 직접 제작, 커미션, 또는 명확한 상업 이용 가능 라이선스 음악만 사용하세요.
- 외부 곡은 `docs/imported-assets.md`와 `docs/licenses/`에 출처, 작가, 라이선스, 배포 조건을 함께 기록합니다.
- 추천 포맷:
  - 개발/편집 원본: WAV 또는 project file
  - 게임 내 음악: OGG Vorbis 또는 WAV
  - 짧은 SFX: WAV

## 채보

현재 채보 포맷은 JSON입니다.

```json
{
  "meta": {
    "title": "Neutralize",
    "artist": "SiLiS",
    "bpm": 175,
    "audio": "res://assets/audio/outfox_serenity/neutralize.wav"
  },
  "notes": [
    { "time": 2.0, "lane": 0 }
  ]
}
```

- `time`: 초 단위 히트 타이밍
- `lane`: 0부터 시작하는 레인 번호

초기에는 JSON을 직접 편집하고, 이후 Godot 내부 채보 에디터를 붙이는 방향이 좋습니다.

## 아트

- `assets/art/icon.svg`: 임시 앱 아이콘입니다.
- 노트와 레인은 현재 코드에서 그립니다. 빠르게 스킨을 바꾸려면 PNG atlas나 Godot `Texture2D`를 붙이면 됩니다.
- 상용 배포 전에는 모든 아트 파일에 출처와 라이선스를 `docs/credits.md`에 기록하세요.

## 크레딧 템플릿

```text
Asset:
Creator:
Source:
License:
Commercial use:
Notes:
```

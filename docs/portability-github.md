# Portability And GitHub Notes

## Windows 실행 가능성

PulseForge는 현재 Godot 4.6 GDScript 프로젝트이고 macOS 전용 네이티브 플러그인을 쓰지 않으므로 Windows에서도 실행 가능한 구조다. 새 Windows 기기에서는 Godot 4.6.x를 설치한 뒤 이 저장소를 열면 된다.

주의할 점은 두 가지다.

- `res://` 안의 기본 게임 리소스는 저장소와 export build에 포함된다.
- `user://` 안의 추가 곡, 추가 채보, 설정, 리플레이는 OS별 사용자 데이터 폴더에 따로 저장된다.

Godot 기본 `user://` 위치는 다음과 같다.

- macOS: `~/Library/Application Support/Godot/app_userdata/PulseForge`
- Windows: `%APPDATA%\\Godot\\app_userdata\\PulseForge`
- Linux: `~/.local/share/godot/app_userdata/PulseForge`

## 사용자 곡/채보 옮기기

현재 테스트용으로 추가한 Hypernaid, 염라, Club Fantastic, osu 6K Collection 곡과 채보는 프로젝트 폴더가 아니라 `user://` 폴더에 있다. 다른 기기에서도 그대로 테스트하려면 백업 zip을 만들어 옮긴다.

macOS 현재 기기에서:

```bash
python3 tools/backup_user_data.py backup
```

출력된 zip을 새 기기로 옮긴 뒤:

```bash
python3 tools/backup_user_data.py restore /path/to/PulseForge-userdata-YYYYMMDD-HHMMSS.zip
```

## GitHub private repository 권장 구성

이 저장소에는 게임 코드, Godot 프로젝트 파일, 기본 OutFox Serenity 오디오/채보, 문서, 변환/학습 코드만 올린다.

올리지 않는 것:

- `.godot/`: Godot 로컬 import/cache
- `builds/`: export 산출물
- `third_party/downloads/`: 원본 다운로드 zip
- `third_party/outfox_serenity*`, `third_party/club_fantastic/`: 재다운로드 가능한 원본 팩
- `ml_chartgen/data`, `ml_chartgen/checkpoints`, `ml_chartgen/reports`: 학습 데이터/체크포인트/리포트 산출물

GitHub에서 private repository를 만든 뒤, 로컬에서 다음을 실행한다.

```bash
git remote add origin https://github.com/YOUR_NAME/pulseforge.git
git branch -M main
git push -u origin main
```

GitHub CLI가 설치되어 있다면 다음처럼 새 private repo 생성과 remote 등록도 가능하다.

```bash
gh repo create pulseforge --private --source=. --remote=origin --push
```

## Windows export

Godot export templates를 설치하고 `Windows Desktop` export preset을 만든 뒤 다음처럼 빌드할 수 있다.

```bash
godot --path . --export-release "Windows Desktop" builds/windows/PulseForge.exe
```

Windows 배포용으로는 `.exe`와 `.pck`를 함께 배포하는 방식을 우선 권장한다. PCK embedding은 편하지만 코드서명과 백신 오탐 이슈를 늘릴 수 있어서 나중에 배포 채널이 정해진 뒤 결정한다.

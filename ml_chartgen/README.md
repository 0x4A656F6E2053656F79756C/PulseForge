# PulseForge ChartGen

PulseForge용 채보 생성 실험 폴더입니다. 지금 버전은 오디오 feature를 조건으로 쓰는 baseline들과 human-likeness reward model을 포함합니다.

이 baseline은 완성형 AI가 아니라 파이프라인 검증용입니다. 목표는 데이터 수집, 전처리, 모델 학습, 생성, Godot JSON export 흐름을 빠르게 고정하는 것입니다.

## Quick Start

```bash
cd ml_chartgen
./scripts/run_all.sh
```

위 명령은 다음을 수행합니다.

1. `../data/charts/outfox_serenity`의 사람이 만든 채보를 읽습니다.
2. meter 8 이상 차트만 남깁니다.
3. 16분 그리드 token 시퀀스와 grid별 오디오 `energy:onset` feature를 만듭니다.
4. 난이도 bucket과 오디오 feature별 Markov baseline을 학습합니다.
5. 오디오/문맥 feature 기반 learned next-token 생성기를 학습합니다.
6. PyTorch GRU 기반 neural sequence 생성기를 학습합니다.
7. neural 생성 예시 채보를 `../data/charts/generated/`에 씁니다.
8. 실제 채보, synthetic corruption, 생성 실패 사례를 함께 보는 reward model을 학습합니다.
9. reward model로 여러 neural 후보를 rerank해서 OutFox Serenity 18곡마다 게임용 AI 채보 2개를 저장합니다.

`../data/charts/generated/` 아래의 생성 결과는 다음 학습 데이터 준비 단계에서 자동 제외됩니다.

## Commands

```bash
./scripts/prepare.sh
./scripts/train.sh
./scripts/train_learned.sh
./scripts/train_neural.sh
./scripts/train_transformer.sh
./scripts/train_reward.sh
./scripts/report.sh
./scripts/generate_example.sh
./scripts/generate_learned_example.sh
./scripts/generate_neural_example.sh
./scripts/generate_reranked_game_charts.sh
./scripts/score_generated.sh
```

## osu!mania Dataset Sampling

Hugging Face의 `project-riz/osu-beatmaps` WebDataset shard에서 osu!mania(`Mode: 3`) 채보만 스트리밍으로 골라낼 수 있습니다. 전체 shard를 먼저 다 받지 않고, 필요한 수량을 찾으면 스트림을 멈춥니다.

```bash
cd ml_chartgen
python3 scripts/download_osumania.py \
  --variant compressed \
  --shards 1 \
  --keys 4 \
  --max-charts 200 \
  --out-dir data/raw/osu_mania
```

로컬 Python 인증서 설정 때문에 TLS 검증이 실패하면 테스트용으로 `--insecure`를 붙일 수 있습니다.

```bash
python3 scripts/download_osumania.py --variant compressed --shards 1 --keys 4 --max-charts 20 --out-dir data/raw/osu_mania --insecure
```

변환된 차트는 PulseForge JSON 형식으로 저장되므로 기존 prepare 단계에 바로 넣을 수 있습니다.

```bash
PYTHONPATH=src python3 -m chartgen prepare \
  --charts data/raw/osu_mania/charts \
  --dataset data/processed/osu_mania.jsonl \
  --manifest data/processed/osu_mania_manifest.json \
  --min-meter 8
```

주의: 이 데이터셋은 osu! 커뮤니티 채보와 각 오디오의 권리가 섞여 있으므로 연구/학습용으로 분리해서 쓰고, 게임 배포용 번들에는 라이선스가 명확한 곡만 포함해야 합니다.

직접 생성하려면:

```bash
PYTHONPATH=src python3 -m chartgen generate \
  --model checkpoints/markov_ngram.json \
  --source-chart ../data/charts/outfox_serenity/summer_overload_hard_13.json \
  --difficulty "ML Audio Draft 13" \
  --out ../data/charts/generated/summer_overload_ml_audio_draft_13.json \
  --seed 17 \
  --temperature 0.9
```

learned 생성기를 직접 쓰려면:

```bash
PYTHONPATH=src python3 -m chartgen generate-learned \
  --model checkpoints/learned_token_model.pkl \
  --source-chart ../data/charts/outfox_serenity/summer_overload_hard_13.json \
  --difficulty "ML Learned Audio 13" \
  --out ../data/charts/generated/summer_overload_learned_audio_13.json \
  --seed 29 \
  --temperature 0.88 \
  --top-k 14
```

neural 생성기를 직접 쓰려면:

```bash
PYTHONPATH=src python3 -m chartgen generate-neural \
  --model checkpoints/neural_gru_model.pt \
  --source-chart ../data/charts/outfox_serenity/summer_overload_hard_13.json \
  --difficulty "ML Neural Audio 13" \
  --out ../data/charts/generated/summer_overload_neural_audio_13.json \
  --seed 43 \
  --temperature 0.88 \
  --top-k 14
```

reward rerank까지 적용한 게임용 채보를 만들려면:

```bash
./scripts/generate_reranked_game_charts.sh
```

이 스크립트는 후보를 여러 개 생성하고 reward blended score가 가장 높은 후보만 `../data/charts/generated/`에 남깁니다.
현재 기본 설정은 각 곡마다 `AI Hard` 1개와 `AI Challenge` 1개를 생성합니다.

## Token Format

각 차트는 BPM 기준 16분 그리드로 양자화됩니다. 한 grid token은 다음 형식입니다.

```text
tap_mask:hold_start_mask:hold_end_mask
```

각 mask는 4키 lane bitmask입니다.

- `tap_mask`: 해당 시점의 탭 노트
- `hold_start_mask`: 해당 시점의 홀드 시작
- `hold_end_mask`: 해당 시점의 홀드 끝

예를 들어 `5:0:0`은 lane 0과 lane 2 탭입니다.

## Audio Features

`soundfile`로 chart meta의 `res://` 오디오를 읽고, chart BPM의 16분 grid마다 다음 값을 0-3 bin으로 양자화합니다.

- `audio_energy`: 해당 grid 구간의 RMS energy
- `audio_onset`: 직전 grid 대비 RMS 증가분
- `audio_feature_bins`: `"energy:onset"` 형태의 조건 token

현재 모델은 `difficulty bucket + 최근 note token context + audio_feature_bin` 조합으로 다음 note token을 샘플링합니다.

## Learned Generator

`learned_token_sgd`는 다음 feature들로 다음 grid token을 예측하는 supervised next-token 모델입니다.

- 최근 4개 note token
- 난이도 bucket과 meter
- 16분 grid phase
- open hold lane mask
- audio energy/onset bin

현재 학습 결과는 `reports/learned_model_report.md`에 기록됩니다.

## Neural Generator

`neural_gru_token_model`은 PyTorch GRU 기반 sequence model입니다. 매 grid마다 다음 입력을 받아 다음 note token을 예측합니다.

- 직전 token embedding
- audio energy/onset embedding
- 16분 phase와 beat phase
- open hold lane mask
- difficulty bucket과 meter
- song position

현재 학습 결과는 `reports/neural_model_report.md`에 기록됩니다.

`neural_transformer_token_model`은 같은 입력 feature를 causal Transformer로 처리합니다.
학습은 256-step context를 쓰고, 게임의 user-audio 생성에서는 속도를 위해 최근
64-step runtime context만 사용합니다. 현재 게임 내 AI 생성 버튼은
`checkpoints/osu_mania_transformer_h128.pt`가 있으면 이 모델을 우선 사용하고,
없으면 기존 GRU checkpoint로 fallback합니다.

## Reward Model

`human_likeness_reward_rf`는 실제 osu!mania 4K 고난도 채보를 positive로,
timing shuffle/desync/thinning/dense noise/burst/overhold/lane noise 및 생성된
실패 사례를 negative로 학습한 판별기입니다. 현재 active v4 모델은 여기에
micro desync, beat desync, section shuffle, off-onset corruption을 추가하고,
onset capture, strong-onset capture, note-to-onset distance, activity-to-energy
correlation, activity-to-onset correlation, 구간 변화 correlation 같은 오디오
정렬 feature를 함께 봅니다.

최종 점수는 분류기 확률과 bucket별 human profile similarity를 섞은 blended score입니다. 이 모델은 아직 사람 평가를 대체하는 oracle은 아니지만, 생성 후보를 랭킹하거나 다음 단계의 강화학습 보상으로 연결하기 위한 baseline입니다. 점수는 다음 명령으로 확인합니다.

```bash
PYTHONPATH=src python3 -m chartgen score-reward \
  --model checkpoints/osu_mania_reward_audio_v4.pkl \
  --chart ../data/charts/generated/summer_overload_learned_audio_13.json
```

## Diffusion Note

현재 reward 데이터셋은 Hugging Face에서 샘플링한 고난도 osu!mania 4K 인간 채보
600개를 사용합니다. synthetic corruption과 AI 후보 negative 사례를 함께
학습하지만, diffusion 모델을 안정적으로 학습하기에는 아직 데이터 규모와
라이선스 검토가 충분하지 않습니다. 지금 단계에서는 neural 후보를 여러 개
생성하고 reward로 고르는 rerank loop가 더 실용적입니다.

## Next Steps

- OutFox Serenity 외의 라이선스 명확한 `.ssc`/`.sm` 데이터 추가
- reward model negative set에 실제 플레이 피드백 기반 실패 사례 추가
- learned next-token baseline을 Transformer sequence model로 교체
- reranked chart를 사람이 플레이한 피드백으로 reward dataset에 다시 넣기

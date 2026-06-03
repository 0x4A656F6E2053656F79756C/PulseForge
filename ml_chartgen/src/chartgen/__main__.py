from __future__ import annotations

import argparse
from pathlib import Path

from chartgen.core import (
    generate_chart,
    prepare_dataset,
    report_dataset,
    train_markov_model,
)
from chartgen.learned import (
    generate_learned_chart,
    score_chart_with_reward,
    train_learned_token_model,
    train_reward_model,
)
from chartgen.neural import generate_neural_chart, rerank_neural_chart, train_neural_model


def main() -> None:
    parser = argparse.ArgumentParser(prog="chartgen")
    subparsers = parser.add_subparsers(dest="command", required=True)

    prepare = subparsers.add_parser("prepare", help="Convert PulseForge chart JSON files into token sequences.")
    prepare.add_argument("--charts", type=Path, default=Path("../data/charts"))
    prepare.add_argument("--dataset", type=Path, default=Path("data/processed/dataset.jsonl"))
    prepare.add_argument("--manifest", type=Path, default=Path("data/processed/manifest.json"))
    prepare.add_argument("--min-meter", type=int, default=0)
    prepare.add_argument("--no-audio-features", action="store_true")

    train = subparsers.add_parser("train", help="Train a lightweight conditional Markov chart model.")
    train.add_argument("--dataset", type=Path, default=Path("data/processed/dataset.jsonl"))
    train.add_argument("--out", type=Path, default=Path("checkpoints/markov_ngram.json"))
    train.add_argument("--order", type=int, default=4)

    train_learned = subparsers.add_parser("train-learned", help="Train a learned audio/context next-token model.")
    train_learned.add_argument("--dataset", type=Path, default=Path("data/processed/dataset.jsonl"))
    train_learned.add_argument("--out", type=Path, default=Path("checkpoints/learned_token_model.pkl"))
    train_learned.add_argument("--report", type=Path, default=Path("reports/learned_model_report.md"))
    train_learned.add_argument("--order", type=int, default=4)
    train_learned.add_argument("--epochs", type=int, default=32)
    train_learned.add_argument("--seed", type=int, default=23)

    train_neural = subparsers.add_parser("train-neural", help="Train a neural sequence chart generator.")
    train_neural.add_argument("--dataset", type=Path, default=Path("data/processed/dataset.jsonl"))
    train_neural.add_argument("--out", type=Path, default=Path("checkpoints/neural_gru_model.pt"))
    train_neural.add_argument("--report", type=Path, default=Path("reports/neural_model_report.md"))
    train_neural.add_argument("--architecture", choices=["gru", "transformer"], default="gru")
    train_neural.add_argument("--seq-len", type=int, default=192)
    train_neural.add_argument("--epochs", type=int, default=18)
    train_neural.add_argument("--hidden-size", type=int, default=96)
    train_neural.add_argument("--layers", type=int, default=2)
    train_neural.add_argument("--heads", type=int, default=4)
    train_neural.add_argument("--batch-size", type=int, default=16)
    train_neural.add_argument("--seed", type=int, default=41)

    generate = subparsers.add_parser("generate", help="Generate a PulseForge chart JSON file.")
    generate.add_argument("--model", type=Path, default=Path("checkpoints/markov_ngram.json"))
    generate.add_argument("--source-chart", type=Path, required=True)
    generate.add_argument("--difficulty", default="ML Draft 10")
    generate.add_argument("--out", type=Path, default=Path("data/generated/generated_chart.json"))
    generate.add_argument("--seed", type=int, default=7)
    generate.add_argument("--temperature", type=float, default=0.95)
    generate.add_argument("--duration", type=float, default=None)
    generate.add_argument("--no-audio-features", action="store_true")

    generate_learned = subparsers.add_parser("generate-learned", help="Generate a chart with the learned next-token model.")
    generate_learned.add_argument("--model", type=Path, default=Path("checkpoints/learned_token_model.pkl"))
    generate_learned.add_argument("--source-chart", type=Path, required=True)
    generate_learned.add_argument("--difficulty", default="ML Learned 10")
    generate_learned.add_argument("--out", type=Path, default=Path("data/generated/generated_learned_chart.json"))
    generate_learned.add_argument("--seed", type=int, default=29)
    generate_learned.add_argument("--temperature", type=float, default=0.95)
    generate_learned.add_argument("--duration", type=float, default=None)
    generate_learned.add_argument("--top-k", type=int, default=18)

    generate_neural = subparsers.add_parser("generate-neural", help="Generate a chart with the neural GRU model.")
    generate_neural.add_argument("--model", type=Path, default=Path("checkpoints/neural_gru_model.pt"))
    generate_neural.add_argument("--source-chart", type=Path, required=True)
    generate_neural.add_argument("--difficulty", default="ML Neural 10")
    generate_neural.add_argument("--out", type=Path, default=Path("data/generated/generated_neural_chart.json"))
    generate_neural.add_argument("--seed", type=int, default=43)
    generate_neural.add_argument("--temperature", type=float, default=0.9)
    generate_neural.add_argument("--duration", type=float, default=None)
    generate_neural.add_argument("--top-k", type=int, default=14)

    generate_neural_rerank = subparsers.add_parser("generate-neural-rerank", help="Generate several neural candidates and keep the highest reward-scored chart.")
    generate_neural_rerank.add_argument("--model", type=Path, default=Path("checkpoints/neural_gru_model.pt"))
    generate_neural_rerank.add_argument("--reward-model", type=Path, default=Path("checkpoints/reward_model.pkl"))
    generate_neural_rerank.add_argument("--source-chart", type=Path, required=True)
    generate_neural_rerank.add_argument("--difficulty", default="ML Neural Rerank 10")
    generate_neural_rerank.add_argument("--out", type=Path, default=Path("data/generated/generated_neural_reranked_chart.json"))
    generate_neural_rerank.add_argument("--candidates", type=int, default=8)
    generate_neural_rerank.add_argument("--seed", type=int, default=101)
    generate_neural_rerank.add_argument("--temperature", type=float, default=0.88)
    generate_neural_rerank.add_argument("--duration", type=float, default=None)
    generate_neural_rerank.add_argument("--top-k", type=int, default=14)

    train_reward = subparsers.add_parser("train-reward", help="Train a human-likeness reward model.")
    train_reward.add_argument("--dataset", type=Path, default=Path("data/processed/dataset.jsonl"))
    train_reward.add_argument("--out", type=Path, default=Path("checkpoints/reward_model.pkl"))
    train_reward.add_argument("--report", type=Path, default=Path("reports/reward_model_report.md"))
    train_reward.add_argument("--seed", type=int, default=31)
    train_reward.add_argument("--extra-negative-chart", type=Path, action="append", default=[])

    score_reward = subparsers.add_parser("score-reward", help="Score a chart with the reward model.")
    score_reward.add_argument("--model", type=Path, default=Path("checkpoints/reward_model.pkl"))
    score_reward.add_argument("--chart", type=Path, required=True)

    report = subparsers.add_parser("report", help="Write a short dataset summary report.")
    report.add_argument("--dataset", type=Path, default=Path("data/processed/dataset.jsonl"))
    report.add_argument("--out", type=Path, default=Path("reports/dataset_summary.md"))

    args = parser.parse_args()

    if args.command == "prepare":
        prepare_dataset(
            args.charts,
            args.dataset,
            args.manifest,
            min_meter=args.min_meter,
            include_audio_features=not args.no_audio_features,
        )
    elif args.command == "train":
        train_markov_model(args.dataset, args.out, args.order)
    elif args.command == "train-learned":
        train_learned_token_model(
            dataset_path=args.dataset,
            out_path=args.out,
            report_path=args.report,
            order=args.order,
            epochs=args.epochs,
            seed=args.seed,
        )
    elif args.command == "train-neural":
        train_neural_model(
            dataset_path=args.dataset,
            out_path=args.out,
            report_path=args.report,
            seq_len=args.seq_len,
            epochs=args.epochs,
            hidden_size=args.hidden_size,
            batch_size=args.batch_size,
            seed=args.seed,
            architecture=args.architecture,
            num_layers=args.layers,
            num_heads=args.heads,
        )
    elif args.command == "generate":
        generate_chart(
            model_path=args.model,
            source_chart_path=args.source_chart,
            difficulty=args.difficulty,
            out_path=args.out,
            seed=args.seed,
            temperature=args.temperature,
            duration_override=args.duration,
            include_audio_features=not args.no_audio_features,
        )
    elif args.command == "generate-learned":
        generate_learned_chart(
            model_path=args.model,
            source_chart_path=args.source_chart,
            difficulty=args.difficulty,
            out_path=args.out,
            seed=args.seed,
            temperature=args.temperature,
            duration_override=args.duration,
            top_k=args.top_k,
        )
    elif args.command == "generate-neural":
        generate_neural_chart(
            model_path=args.model,
            source_chart_path=args.source_chart,
            difficulty=args.difficulty,
            out_path=args.out,
            seed=args.seed,
            temperature=args.temperature,
            duration_override=args.duration,
            top_k=args.top_k,
        )
    elif args.command == "generate-neural-rerank":
        rerank_neural_chart(
            model_path=args.model,
            reward_model_path=args.reward_model,
            source_chart_path=args.source_chart,
            difficulty=args.difficulty,
            out_path=args.out,
            candidates=args.candidates,
            seed=args.seed,
            temperature=args.temperature,
            duration_override=args.duration,
            top_k=args.top_k,
        )
    elif args.command == "train-reward":
        train_reward_model(
            dataset_path=args.dataset,
            out_path=args.out,
            report_path=args.report,
            seed=args.seed,
            extra_negative_charts=args.extra_negative_chart,
        )
    elif args.command == "score-reward":
        score_chart_with_reward(args.model, args.chart)
    elif args.command == "report":
        report_dataset(args.dataset, args.out)


if __name__ == "__main__":
    main()

"""Transcribe conversation audio with the existing CRM ERP faster-whisper runtime."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path

from faster_whisper import WhisperModel


def transcribe(model: WhisperModel, path: Path, role: str, language: str | None) -> list[dict]:
    segments, info = model.transcribe(
        str(path),
        language=language,
        vad_filter=True,
        beam_size=5,
    )
    return [
        {
            "startSeconds": round(segment.start, 3),
            "endSeconds": round(segment.end, 3),
            "speakerRole": role,
            "text": segment.text.strip(),
            "language": info.language,
        }
        for segment in segments
        if segment.text.strip()
    ]


def main() -> None:
    parser = argparse.ArgumentParser()
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--source", type=Path)
    source.add_argument("--owner-track", type=Path)
    parser.add_argument("--counterparty-track", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--language", default="auto")
    parser.add_argument("--model", default=os.getenv("WHISPER_MODEL", "small"))
    parser.add_argument("--device", default=os.getenv("WHISPER_DEVICE", "cpu"))
    parser.add_argument("--compute-type", default=os.getenv("WHISPER_COMPUTE_TYPE", "int8"))
    args = parser.parse_args()

    if args.owner_track and not args.counterparty_track:
        parser.error("--counterparty-track is required with --owner-track")
    for path in (args.source, args.owner_track, args.counterparty_track):
        if path and not path.is_file():
            parser.error(f"audio file not found: {path}")

    model = WhisperModel(args.model, device=args.device, compute_type=args.compute_type)
    language = None if args.language == "auto" else args.language
    if args.source:
        segments = transcribe(model, args.source, "unknown", language)
        separation = "mixed-track-no-diarization"
        sources = {"mixed": str(args.source.resolve())}
    else:
        segments = transcribe(model, args.owner_track, "owner", language)
        segments += transcribe(model, args.counterparty_track, "counterparty", language)
        segments.sort(key=lambda item: (item["startSeconds"], item["speakerRole"]))
        separation = "separate-tracks"
        sources = {
            "owner": str(args.owner_track.resolve()),
            "counterparty": str(args.counterparty_track.resolve()),
        }

    result = {
        "schemaVersion": 1,
        "engine": "erp-faster-whisper",
        "model": args.model,
        "device": args.device,
        "computeType": args.compute_type,
        "localProcessing": True,
        "speakerSeparation": separation,
        "sources": sources,
        "segments": segments,
    }
    rendered = json.dumps(result, ensure_ascii=False, indent=2)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(rendered, encoding="utf-8")
    print(rendered)


if __name__ == "__main__":
    main()

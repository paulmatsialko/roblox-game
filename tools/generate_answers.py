#!/usr/bin/env python3
"""Offline answer-bank generator for Spot the Bot.

This never runs during gameplay. You run it on your laptop, review the output
by hand, then build it into a Luau module the game ships with. Because the
answers are reviewed before shipping, the game shows no live model output.

    pip install -r requirements.txt
    cp .env.example .env          # then put your key in it

    python generate_answers.py generate --limit 2     # cheap smoke test
    python generate_answers.py generate               # full run
    #  ... open answers_raw.json and delete anything bad ...
    python generate_answers.py build

Review step is not optional. Roblox holds you responsible for AI-generated
content delivered to players, so every line must be read by a human first.
"""

import argparse
import json
import pathlib
import sys
from typing import List

from pydantic import BaseModel

# `anthropic` and `dotenv` are imported inside generate() on purpose: `build`
# only reshapes a local JSON file and must work with no SDK installed.

HERE = pathlib.Path(__file__).parent
DEFAULT_RAW = HERE / "answers_raw.json"
DEFAULT_OUT = HERE.parent / "src" / "ServerStorage" / "AnswerBank.luau"

# Haiku 4.5 — the cheapest current model ($1/$5 per 1M in/out, ~5x cheaper than
# Opus). This task is short, high-volume, and human-reviewed, so the persona doc
# does the steering and a bigger model buys nothing. Override with --model if a
# particular prompt ever needs more range.
DEFAULT_MODEL = "claude-haiku-4-5"
BATCH = 25  # answers per API call


class Candidates(BaseModel):
    answers: List[str]


def load_persona() -> str:
    return (HERE / "persona.md").read_text(encoding="utf-8")


def load_prompts() -> List[str]:
    # Entries are {text, category} objects (category is authoring metadata for
    # the future packs); a plain string is still accepted for back-compat. The
    # generator only needs the text.
    raw = json.loads((HERE / "prompts.json").read_text(encoding="utf-8"))
    return [p if isinstance(p, str) else p["text"] for p in raw]


def clean(answers: List[str]) -> List[str]:
    """Trim, drop empties and anything suspiciously long, dedupe case-insensitively."""
    seen, out = set(), []
    for a in answers:
        a = " ".join(a.split())
        if not a or len(a) > 120:
            continue
        key = a.lower().rstrip(".!?")
        if key in seen:
            continue
        seen.add(key)
        out.append(a)
    return out


def generate(args) -> None:
    import anthropic
    from dotenv import load_dotenv

    load_dotenv(HERE / ".env")
    client = anthropic.Anthropic()
    persona = load_persona()
    prompts = load_prompts()[: args.limit] if args.limit else load_prompts()

    # Resume: keep anything already generated so a crash doesn't cost a rerun.
    bank = {}
    if DEFAULT_RAW.exists() and not args.fresh:
        bank = json.loads(DEFAULT_RAW.read_text(encoding="utf-8"))

    for i, prompt in enumerate(prompts, 1):
        have = clean(bank.get(prompt, []))
        while len(have) < args.count:
            need = min(BATCH, args.count - len(have))
            avoid = ""
            if have:
                joined = "\n".join(f"- {a}" for a in have[-40:])
                avoid = (
                    "\n\nThese answers already exist for this prompt. Write "
                    f"different ones:\n{joined}"
                )
            try:
                resp = client.messages.parse(
                    model=args.model,
                    max_tokens=4000,
                    system=persona,
                    messages=[{
                        "role": "user",
                        "content": (
                            f'The prompt shown to the lobby is: "{prompt}"\n\n'
                            f"Write {need} candidate answers, each from a different "
                            f"player. Follow the mix described in your instructions "
                            f"— most should be low-effort or only mildly funny."
                            f"{avoid}"
                        ),
                    }],
                    output_format=Candidates,
                )
            except anthropic.APIStatusError as e:
                print(f"  ! API error ({e.status_code}) on '{prompt}': {e}", file=sys.stderr)
                break
            except anthropic.APIConnectionError as e:
                print(f"  ! connection error on '{prompt}': {e}", file=sys.stderr)
                break

            new = clean(have + resp.parsed_output.answers)
            if len(new) == len(have):  # model stopped producing anything novel
                print(f"  no new answers, moving on")
                break
            have = new
            bank[prompt] = have
            DEFAULT_RAW.write_text(
                json.dumps(bank, indent=2, ensure_ascii=False), encoding="utf-8"
            )
            print(f"[{i}/{len(prompts)}] {prompt[:45]:<45} {len(have)}/{args.count}")

    total = sum(len(v) for v in bank.values())
    print(f"\n{total} answers across {len(bank)} prompts -> {DEFAULT_RAW.name}")
    print("Now READ answers_raw.json and delete anything you would not ship.")
    print("Then: python generate_answers.py build")


def lua_escape(s: str) -> str:
    return (
        s.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "")
    )


def build(args) -> None:
    if not DEFAULT_RAW.exists():
        sys.exit(f"{DEFAULT_RAW.name} not found. Run `generate` first.")
    bank = json.loads(DEFAULT_RAW.read_text(encoding="utf-8"))
    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)

    lines = [
        "--!strict",
        "-- GENERATED by tools/generate_answers.py. Do not edit by hand.",
        "-- Every line below was reviewed by a human before shipping.",
        "",
        "return {",
    ]
    for prompt, answers in bank.items():
        lines.append(f'\t["{lua_escape(prompt)}"] = {{')
        for a in answers:
            lines.append(f'\t\t"{lua_escape(a)}",')
        lines.append("\t},")
    lines.append("}")

    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    total = sum(len(v) for v in bank.values())
    print(f"wrote {out} — {total} answers across {len(bank)} prompts")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)

    g = sub.add_parser("generate", help="call Claude, write answers_raw.json")
    g.add_argument("--model", default=DEFAULT_MODEL)
    g.add_argument("--count", type=int, default=50, help="answers per prompt")
    g.add_argument("--limit", type=int, help="only do the first N prompts")
    g.add_argument("--fresh", action="store_true", help="ignore existing answers_raw.json")
    g.set_defaults(func=generate)

    b = sub.add_parser("build", help="turn reviewed answers_raw.json into a Luau module")
    b.add_argument("--out", default=str(DEFAULT_OUT))
    b.set_defaults(func=build)

    args = p.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()

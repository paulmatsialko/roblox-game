#!/usr/bin/env python3
"""Bank validator for Spot the Bot.

A mechanical gate over the bot's answer bank, so "every line was human-reviewed"
has a floor under it instead of resting entirely on eyeballs. Run it after
`generate` (on answers_raw.json) and after `build` (on AnswerBank.luau):

    python check_bank.py                 # check both sources that exist
    python check_bank.py --raw           # only answers_raw.json
    python check_bank.py --built         # only AnswerBank.luau
    python check_bank.py --advisory-ok   # never fail the build; report only

Two tiers:

  HARD  — length, empties, in-prompt duplicates, and an All-Ages content net.
          Any HARD finding exits non-zero, so this can gate `build` or a hook.

  SOFT  — the persona's "instant tell" markers (em dash, semicolon, trailing
          period, canned openers, too many words) plus thin-bank / coverage
          notes. Reported, never fatal on their own.

The content net is a FIRST-PASS backstop, not a replacement for the human
review step or Roblox's own runtime text filter. It is deliberately tight to
avoid false positives that would block a build; extend HARD_TERMS as needed.
"""

import argparse
import json
import pathlib
import re
import sys
from typing import Dict, List, Tuple

HERE = pathlib.Path(__file__).parent
RAW_PATH = HERE / "answers_raw.json"
BUILT_PATH = HERE.parent / "src" / "ServerStorage" / "AnswerBank.luau"
PROMPTS_PATH = HERE / "prompts.json"

MAX_LEN = 120          # matches the generator's own cap
THIN_BANK = 12         # SOFT: fewer answers than this repeats fast in play
MANY_WORDS = 10        # SOFT: persona says 1-8 words; well past that reads as a tell

# --- Content net (HARD) ------------------------------------------------------
# All-Ages bar: no profanity, slurs, sexual content, drugs/alcohol, or explicit
# self-harm. Matched on word boundaries against a de-leeted copy of the text, so
# "cl4ss" is still "class" (no false hit) but "sh1t" is caught. Graphic-violence
# words are deliberately ABSENT: the prompts themselves say "to the death" and
# "fight one animal", so that vocabulary is in-domain, not a violation.
HARD_TERMS = {
    # profanity (common)
    "fuck", "shit", "bitch", "bastard", "dick", "cock", "pussy", "asshole",
    "piss", "slut", "whore",
    # slurs (short starter set — extend as needed)
    "fag", "faggot", "retard", "retarded", "nigger", "nigga", "spic", "kike",
    # sexual
    "sex", "sexy", "porn", "nude", "boob", "boobs", "penis", "vagina", "horny",
    # drugs / alcohol
    "beer", "vodka", "whiskey", "drunk", "weed", "vape", "cocaine", "meth",
    "heroin", "blunt", "bong",
    # self-harm (explicit)
    "suicide", "kys",
}

# SOFT advisory: mild words Roblox tends to filter and a kids' game reads as
# borderline — surfaced for a human to judge, never fatal on their own.
MILD_TERMS = {"hell", "damn", "crap", "sucks", "stupid", "idiot", "hate"}

LEET = str.maketrans({"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s"})

# Persona "instant tell" markers (SOFT) — from persona.md's NEVER DO list.
TELL_OPENERS = ("ah,", "honestly,", "oh man,", "well,")


def deleet(text: str) -> str:
    return text.lower().translate(LEET)


def words_of(text: str) -> List[str]:
    return re.findall(r"[a-z']+", deleet(text))


def hard_content_hits(text: str) -> List[str]:
    present = set(words_of(text))
    return sorted(present & HARD_TERMS)


def soft_findings_for(answer: str) -> List[str]:
    out: List[str] = []
    low = answer.lower()
    if len(answer.split()) > MANY_WORDS:
        out.append(f">{MANY_WORDS} words")
    if "—" in answer or "–" in answer:
        out.append("em/en dash")
    if ";" in answer:
        out.append("semicolon")
    if answer.rstrip().endswith("."):
        out.append("ends on a period")
    if any(low.startswith(o) for o in TELL_OPENERS):
        out.append("canned opener")
    mild = sorted(set(words_of(answer)) & MILD_TERMS)
    if mild:
        out.append("mild: " + ", ".join(mild))
    return out


def normalize_key(answer: str) -> str:
    """Same identity the generator dedupes on: collapsed whitespace, lowered,
    trailing sentence punctuation stripped."""
    return " ".join(answer.split()).lower().rstrip(".!?")


# --- Luau parsing ------------------------------------------------------------
# The built module is machine-emitted and regular, but answers can legitimately
# contain braces, so we scan for string LITERALS (not brace matching) and assign
# each to the most recent `["key"] = {` we saw.
_TOKEN = re.compile(
    r'\[\s*"(?P<key>(?:[^"\\]|\\.)*)"\s*\]\s*=\s*\{'   # a prompt key marker
    r'|"(?P<str>(?:[^"\\]|\\.)*)"'                      # any string literal
)
_UNESCAPE = {"n": "\n", "r": "\r", "t": "\t", '"': '"', "\\": "\\"}


def _unescape(s: str) -> str:
    return re.sub(r"\\(.)", lambda m: _UNESCAPE.get(m.group(1), m.group(1)), s)


def parse_luau(text: str) -> Dict[str, List[str]]:
    bank: Dict[str, List[str]] = {}
    current = None
    for m in _TOKEN.finditer(text):
        if m.group("key") is not None:
            current = _unescape(m.group("key"))
            bank.setdefault(current, [])
        elif current is not None:
            bank[current].append(_unescape(m.group("str")))
    return bank


# --- Checks ------------------------------------------------------------------
def check_bank(bank: Dict[str, List[str]]) -> Tuple[List[str], List[str]]:
    hard: List[str] = []
    soft: List[str] = []
    for prompt, answers in bank.items():
        seen: Dict[str, int] = {}
        for i, answer in enumerate(answers):
            where = f'  [{prompt[:40]}] #{i + 1} "{answer[:60]}"'
            if not isinstance(answer, str):
                hard.append(f"{where}: not a string")
                continue
            if len(answer.strip()) == 0:
                hard.append(f"{where}: empty")
            if len(answer) > MAX_LEN:
                hard.append(f"{where}: {len(answer)} chars > {MAX_LEN}")
            bad = hard_content_hits(answer)
            if bad:
                hard.append(f"{where}: content [{', '.join(bad)}]")
            key = normalize_key(answer)
            if key in seen:
                hard.append(f'{where}: duplicate of #{seen[key] + 1}')
            else:
                seen[key] = i
            for note in soft_findings_for(answer):
                soft.append(f"{where}: {note}")
        if 0 < len(answers) < THIN_BANK:
            soft.append(f"  [{prompt[:40]}]: thin bank ({len(answers)} < {THIN_BANK})")
    return hard, soft


def load_prompts() -> List[str]:
    if not PROMPTS_PATH.exists():
        return []
    # {text, category} objects (or plain strings, for back-compat) — the
    # coverage check keys off the prompt text.
    raw = json.loads(PROMPTS_PATH.read_text(encoding="utf-8"))
    return [p if isinstance(p, str) else p["text"] for p in raw]


def report(name: str, bank: Dict[str, List[str]]) -> int:
    total = sum(len(v) for v in bank.values())
    print(f"\n=== {name} — {len(bank)} prompts, {total} answers ===")
    hard, soft = check_bank(bank)

    prompts = load_prompts()
    missing = [p for p in prompts if p not in bank]
    if missing:
        soft.append(f"  coverage: {len(missing)} prompt(s) in prompts.json have no bank")

    if hard:
        print(f"\n  HARD ({len(hard)}):")
        for line in hard:
            print(f"  ✗ {line}")
    if soft:
        print(f"\n  soft ({len(soft)}):")
        for line in soft:
            print(f"  · {line}")
    if not hard and not soft:
        print("  clean.")
    elif not hard:
        print("\n  no hard violations.")
    return len(hard)


REVIEW_PATH = HERE / "answers_review.txt"


def write_review(bank: Dict[str, List[str]]) -> None:
    """Dump the bank as a flat, readable file for the human review gate.

    Regenerable on purpose: this file is gitignored, so it does not travel
    between machines and must be reproducible from answers_raw.json alone.
    Mark cuts by deleting lines, then feed the file back in.
    """
    _, soft = check_bank(bank)
    flagged = {line.split('"')[1] for line in soft if '"' in line}

    out = [
        "ANSWER BANK REVIEW",
        f"{len(bank)} prompts, {sum(len(v) for v in bank.values())} answers",
        "",
        "Delete any line you would not ship to players. Lines marked <-- FLAG",
        "tripped a soft check and are worth a second look. Everything here is",
        "AI-generated, so this pass is the content-responsibility gate.",
        "",
    ]
    for prompt, answers in bank.items():
        out.append(f"## {prompt}")
        for answer in answers:
            mark = "   <-- FLAG" if answer in flagged else ""
            out.append(f"    {answer}{mark}")
        out.append("")

    REVIEW_PATH.write_text("\n".join(out), encoding="utf-8")
    print(f"wrote {REVIEW_PATH.name} — review it, delete bad lines, then rebuild")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--raw", action="store_true", help="check only answers_raw.json")
    ap.add_argument("--built", action="store_true", help="check only AnswerBank.luau")
    ap.add_argument("--advisory-ok", action="store_true", help="report but never exit non-zero")
    ap.add_argument("--write-review", action="store_true",
                    help="also dump answers_review.txt for the human review pass")
    args = ap.parse_args()

    if args.write_review and RAW_PATH.exists():
        write_review(json.loads(RAW_PATH.read_text(encoding="utf-8")))

    both = not (args.raw or args.built)
    hard_total = 0
    checked = 0

    if (args.raw or both) and RAW_PATH.exists():
        bank = json.loads(RAW_PATH.read_text(encoding="utf-8"))
        hard_total += report(RAW_PATH.name, bank)
        checked += 1
    elif args.raw:
        sys.exit(f"{RAW_PATH.name} not found — run `generate` first.")

    if (args.built or both) and BUILT_PATH.exists():
        bank = parse_luau(BUILT_PATH.read_text(encoding="utf-8"))
        hard_total += report(BUILT_PATH.name, bank)
        checked += 1
    elif args.built:
        sys.exit(f"{BUILT_PATH.name} not found — run `build` first.")

    if checked == 0:
        sys.exit("nothing to check (no answers_raw.json or AnswerBank.luau found).")

    print()
    if hard_total and not args.advisory_ok:
        sys.exit(f"FAILED: {hard_total} hard violation(s). Fix them or re-run with --advisory-ok.")
    print("OK — no hard violations." + (" (advisory-ok)" if args.advisory_ok and hard_total else ""))


if __name__ == "__main__":
    main()

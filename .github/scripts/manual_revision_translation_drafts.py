"""MAN-024 bulk draft generation and structural verification. No deployment.

OPUS-MT models: University of Helsinki Language Technology Research Group.
Tiedemann & Thottingal (2020), OPUS-MT — Building open translation services
for the World. Model pages: https://huggingface.co/Helsinki-NLP
en-de: CC-BY-4.0; remaining selected models: Apache-2.0.
Generated drafts must receive linguistic review before activation.
"""
import argparse
import collections
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SOURCE_COMMIT = "05d3c571834129147077695ec3900ac0b226d92a"
SOURCE = ROOT / "src/pages/dashboard/manualEnglishRevision.ts"
LOCALES = ("de", "es", "fr", "it", "hr", "sr-Latn", "ru")
MODELS = {
    "de": ("en-de", ""), "es": ("en-es", ""), "fr": ("en-fr", ""),
    "it": ("en-it", ""), "ru": ("en-ru", ""),
    "hr": ("en-sla", ">>hrv<< "), "sr-Latn": ("en-sla", ">>srp_Latn<< "),
}
TRANSLATABLE = {"category", "title", "subtitle", "overview", "label", "value", "details", "tips"}
DIGITS = re.compile(r"\d+(?:[.,:/]\d+)*")
PLACEHOLDERS = re.compile(r"\{\{[^{}]+\}\}|https?://[^\s)]+|/dashboard/[A-Za-z0-9?=&/_.-]+")
IMMUTABLE = re.compile(r"\b(?:U23|U16|GC|KOM|DNS|DNF|JPG|PNG|WEBP|PDF|WorldTeam|ProTeam|ProPeloton Manager)\b")
SOURCE_HASH = hashlib.sha256(SOURCE.read_bytes()).hexdigest()

def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))

def save(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

def source_sections():
    # Node 22 strips the type-only import; no application or database starts.
    subprocess.run(["git", "diff", "--exit-code", SOURCE_COMMIT, "HEAD", "--",
                    str(SOURCE.relative_to(ROOT))], cwd=ROOT, check=True)
    raw = subprocess.check_output(["node", "--experimental-strip-types", "--input-type=module", "-e",
        'import { revisedManualSections } from "./src/pages/dashboard/manualEnglishRevision.ts"; process.stdout.write(JSON.stringify(revisedManualSections))'],
        cwd=ROOT, text=True, encoding="utf-8")
    sections = json.loads(raw)
    assert len(sections) == 105 and len({s["id"] for s in sections}) == 105
    ids = {s["id"] for s in sections}
    links = [l["to"] for s in sections for l in s.get("relatedLinks", [])]
    assert len(links) == 398
    internal = [l.split("?section=", 1)[1] for l in links if "?section=" in l]
    assert len(internal) == 216 and set(internal) <= ids
    return sections

def leaves(node, path=()):
    if isinstance(node, dict):
        for k, v in node.items():
            yield from leaves(v, path + (k,))
    elif isinstance(node, list):
        for i, v in enumerate(node):
            yield from leaves(v, path + (i,))
    elif isinstance(node, str):
        yield path, node

def translatable(path):
    return path[-1] in TRANSLATABLE or (
        len(path) >= 2 and path[-2] in ("details", "tips")
    )

def get(node, path):
    for k in path:
        node = node[k]
    return node

def put(node, path, value):
    for k in path[:-1]:
        node = node[k]
    node[path[-1]] = value

def assert_structure(source, target):
    assert [(p, type(v)) for p,v in leaves(source)] == [(p,type(v)) for p,v in leaves(target)]
    assert [s["id"] for s in source] == [s["id"] for s in target]
    for p, value in leaves(source):
        translated = get(target, p)
        assert isinstance(translated, str) and translated.strip(), p
        if not translatable(p):
            assert value == translated, p

def existing(locale):
    data = load(ROOT / "src/i18n/locales" / locale / "manualRevision.json")
    assert data["sourceCommit"] == SOURCE_COMMIT
    # Always preserve the six individually translated chapters, even after a rerun.
    assert len(data["sections"]) in (6, 105)
    return data["sections"][:6]

def category_memory(locale, source, prior):
    categories = load(ROOT / "src/i18n/locales" / locale / "manual.json")["categories"]
    def key(s):
        return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")
    result = {s["category"]: categories[key(s["category"])]
              for s in source if key(s["category"]) in categories}
    for a,b in zip(source[:6], prior):
        result[a["category"]] = b["category"]
    return result

def numeric_tokens(s):
    # Flag formatting differences for review, not silently rewrite semantic values.
    return collections.Counter(v.replace(",", ".") for v in DIGITS.findall(s))

def quality_flags(source, target, locale):
    flags = []
    for path, en in leaves(source):
        if not translatable(path) or path[-1] == "category":
            continue
        out = get(target, path)
        reasons = []
        if numeric_tokens(en) != numeric_tokens(out):
            reasons.append("numeric_or_format_difference")
        if collections.Counter(PLACEHOLDERS.findall(en)) != collections.Counter(PLACEHOLDERS.findall(out)):
            reasons.append("placeholder_or_route_difference")
        if collections.Counter(IMMUTABLE.findall(en)) != collections.Counter(IMMUTABLE.findall(out)):
            reasons.append("game_term_difference")
        if en == out and len(en.split()) >= 5:
            reasons.append("possible_untranslated_text")
        if "\ufffd" in out or ">>hrv<<" in out or ">>srp_Latn<<" in out:
            reasons.append("corrupt_or_language_marker")
        if locale == "sr-Latn" and re.search(r"[\u0400-\u04ff]", out):
            reasons.append("unexpected_cyrillic")
        if locale == "ru" and len(en.split()) >= 8 and not re.search(r"[\u0400-\u04ff]", out):
            reasons.append("missing_russian_script")
        if len(en) > 90 and len(out) < len(en) * .35:
            reasons.append("possible_omission")
        if reasons:
            flags.append({"section": source[path[0]]["id"], "field": list(path[1:]),
                          "reasons": reasons, "english": en, "draft": out})
    return flags

def generate(locale, output):
    import torch
    from transformers import AutoModelForSeq2SeqLM, AutoTokenizer
    source = source_sections()
    prior = existing(locale)
    assert_structure(source[:6], prior)
    target = copy.deepcopy(source)
    target[:6] = prior
    model_suffix, prefix = MODELS[locale]
    name = "Helsinki-NLP/opus-mt-" + model_suffix
    tok = AutoTokenizer.from_pretrained(name, trust_remote_code=False)
    model = AutoModelForSeq2SeqLM.from_pretrained(name, trust_remote_code=False)
    model.eval()
    torch.set_num_threads(min(4, os.cpu_count() or 1))
    categories = category_memory(locale, source, prior)
    memory = {}
    for p, en in leaves(source[:6]):
        if translatable(p):
            memory.setdefault(en, get(prior, p))
    pending = {}
    for p, en in leaves(source):
        if p[0] < 6 or not translatable(p):
            continue
        if p[-1] == "category" and en in categories:
            put(target, p, categories[en])
        elif en in memory:
            put(target, p, memory[en])
        elif en in ("JPG, PNG, WEBP", "WorldTeam", "ProTeam", "Continental", "Amateur"):
            put(target, p, en)
        else:
            pending.setdefault(en, []).append(p)
    # Length grouping reduces padding; source is never truncated.
    values = sorted(pending, key=len)
    for start in range(0, len(values), 12):
        batch = values[start:start + 12]
        encoded = tok([prefix + v for v in batch], return_tensors="pt", padding=True, truncation=False)
        if encoded["input_ids"].shape[1] > 512:
            raise RuntimeError("Source exceeds model context; split and review explicitly.")
        with torch.inference_mode():
            result = model.generate(**encoded, max_new_tokens=512, num_beams=2)
        decoded = tok.batch_decode(result, skip_special_tokens=True)
        for en, out in zip(batch, decoded, strict=True):
            out = out.strip()
            if not out:
                raise RuntimeError("Empty translation: " + en)
            for p in pending[en]:
                put(target, p, out)
        if start % 120 == 0:
            print(locale, start, "/", len(values), flush=True)
    assert_structure(source, target)
    flags = quality_flags(source, target, locale)
    save(output / "manualRevision.json", {"sourceCommit": SOURCE_COMMIT, "sections": target})
    save(output / "review.json", {
        "language": locale, "sourceCommit": SOURCE_COMMIT, "sourceSha256": SOURCE_HASH,
        "model": name, "modelRevision": getattr(model.config, "_commit_hash", None),
        "status": "DRAFT_REQUIRES_LINGUISTIC_REVIEW",
        "sections": 105, "preservedIndividualTranslations": 6,
        "generatedSections": 99, "flagCount": len(flags), "flags": flags})
    print(locale, "105 sections; review flags:", len(flags))

def collect(artifacts, report):
    source = source_sections()
    results = {}
    # Validate all seven artifacts before copying any file.
    for locale in LOCALES:
        folder = artifacts / ("manual-" + locale)
        data = load(folder / "manualRevision.json")
        review = load(folder / "review.json")
        assert data["sourceCommit"] == SOURCE_COMMIT
        assert review["sourceSha256"] == SOURCE_HASH and review["language"] == locale
        assert len(data["sections"]) == 105
        assert data["sections"][:6] == existing(locale)
        assert_structure(source, data["sections"])
        assert review["flags"] == quality_flags(source, data["sections"], locale)
        assert review["flagCount"] == len(review["flags"])
        results[locale] = (data, review)
    for locale, (data, _) in results.items():
        save(ROOT / "src/i18n/locales" / locale / "manualRevision.json", data)
    save(report, {"status": "DRAFT_REQUIRES_LINGUISTIC_REVIEW",
                  "sourceCommit": SOURCE_COMMIT, "sourceSha256": SOURCE_HASH,
                  "languageCount": 7, "totalSections": 735,
                  "locales": {locale: review for locale, (_, review) in results.items()}})
    print("All 735 draft sections structurally validated. No activation performed.")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--locale", choices=LOCALES)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--collect", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--check-source", action="store_true")
    args = parser.parse_args()
    if args.check_source:
        source_sections()
        print("Source: 105 sections, 398 links, 216 internal section links")
    elif args.locale and args.output:
        generate(args.locale, args.output)
    elif args.collect and args.report:
        collect(args.collect, args.report)
    else:
        parser.error("Choose --check-source, --locale/--output, or --collect/--report")

if __name__ == "__main__":
    main()

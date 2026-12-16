#!/usr/bin/env python3
"""Private paint-only input gate. Not a renderer, image check or permissions grant."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import stat
import sys


PIN = "522c6550e0181cd64bef41434d4a724f6037a105"
MODEL_BLOB = "69b403a43b6b85f31ba9ef2c3324b042c485aa78"
MODEL_RAW = "0314ca0e05ff09e4df49ded6c4c5fcbd8d6b47ac261045d0da5c70f1e4a6c815"
MODEL_DECODED = {
    "6239395d877011d11c5b4d6af366d0cce9bf1574ae3e8ac1a113d1c73c7fbbd9",
    "7b2da0de788399dbd32fffc9e3521b4b798ae60a4bef56b2607888097f96b9c4",
}
FACTORY = "factory-midnight-gold"
NEUTRAL = "authored-no-repaint"
FINISH = {
    "livery": "midnight",
    "airline": {"visible": True, "text": "FELIX YANG"},
    "github": {"visible": True, "text": "felixpy"},
    "x": {"visible": True, "text": "gofelixpy"},
}
SOURCE_BLOBS = {
    "src/config/fleet.catalog.ts": "12a27f13e98e132058791479e172477ed20195de",
    "src/config/liveries.catalog.ts": "2102107f6ce400128360b9b3039ada049726ad5e",
    "src/aircraft/finish.ts": "3fe6e8cb938b6e28829231dee6235056b31e8a8f",
    "src/aircraft/flight-livery.ts": "97485780cdf1db220b32759b906573f19299d6ef",
    "src/aircraft/models/a350/paint.ts": "c6a571524fbf687a644daa52cb8db2902631c94d",
    "src/aircraft/github-mark.ts": "d57bb70d649fb04607fdb83237b6766e7d72a28a",
    "src/aircraft/markings.ts": "c9a04a3c1a792e049e9355774a45e82f2ce27fa4",
}
# Trimmed text pins from TailfinCore/SponsorPaint.swift; no outline bytes.
MARKS = {
    "github": "c990dd0a507db328bf1ae7f4dfcfe468e26acf44d62ad4c305002b7f642e4188",
    "x": "332f6893df73ff65da41f06a32552d40533c671405f2b12fd656dae14280d445",
}
NATIVE_SLOTS = {"skin": 1, "wing": 9, "fin": 2, "accents": 5}
BROWSER_FACTORY = {
    "finish": FINISH,
    "sourceGitBlobs": SOURCE_BLOBS,
    "canvasMapDraws": {"Skin": [4096, 1024, 1], "Wing": [2048, 1024, 9], "Fin": [2048, 1024, 2]},
    "exteriorAccentDraws": {"Nacelle": 2, "Gold": 2},
}


def need(ok, why):
    if not ok:
        raise ValueError(why)


def same(a, b):
    # Unlike Python comparison, false is not a valid zero or one.
    return json.dumps(a, sort_keys=True, allow_nan=False) == json.dumps(b, sort_keys=True, allow_nan=False)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_file(path, cap):
    path = path.absolute()
    need(path.resolve() == path, "linked or ambiguous local input")
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
        info = os.fstat(stream.fileno())
        need(stat.S_ISREG(info.st_mode) and 0 < info.st_size <= cap, "missing, empty or oversized local input")
        raw = stream.read(cap + 1)
    need(len(raw) == info.st_size, "local input size changed while reading")
    return raw


def document(raw):
    def unique(pairs):
        keys = dict(pairs)
        need(len(keys) == len(pairs), "duplicate JSON fields")
        return keys

    def nonfinite(_):
        raise ValueError("nonfinite JSON value")

    obj = json.loads(raw.decode("utf-8"), object_pairs_hook=unique, parse_constant=nonfinite)
    need(type(obj) is dict, "expected a JSON object")
    return obj


def factory_inputs(folder):
    folder = folder.absolute()
    need(folder.is_dir() and folder.resolve() == folder, "expected an authorized local factory input folder")
    names = {"finish.json", "github-mark.path", "x-mark.path"}
    need({p.name for p in folder.iterdir()} == names, "factory folder must expose exactly the finish and two local original marks")
    raw = read_file(folder / "finish.json", 16_384)
    need(same(document(raw), FINISH), "not the exact source factory finish; keep it separate from customs and neutral")
    result = dict(source="native-airliner", finishSHA256=sha(raw), **NATIVE_SLOTS)
    for role, pinned in MARKS.items():
        raw = read_file(folder / (role + "-mark.path"), 1024)
        need(raw.isascii() and sha(raw.strip()) == pinned, "missing or wrong original " + role + " mark")
        result[role + "MarkSHA256"] = sha(raw)
    return result


def admit(mode, native, browser, paint_evidence):
    need(native.get("airframe") == "heavy" and native.get("airframeSHA256") in MODEL_DECODED
         and same(native.get("airframeDraws"), 81) and native.get("cockpit") is False,
         "native did not admit the known decoded exterior and 81 draws")
    expected_browser = dict(kind="controlled-matched-local-inputs", pinnedOriginal=PIN, aircraft="a350-1000",
                            originalModelGitBlob=MODEL_BLOB, rawModelSHA256=MODEL_RAW, paint=mode)
    need(all(browser.get(k) == v for k, v in expected_browser.items()), "browser did not disclose the exact original exterior and requested paint lane")
    if mode == NEUTRAL:
        need(paint_evidence is None and native.get("paint") is None and "paintFactory" not in browser,
             "neutral capture cannot include a native finish or browser factory binding")
    else:
        need(mode == FACTORY and paint_evidence is not None and same(native.get("paint"), paint_evidence),
             "factory native finish hashes or Skin/Wing/Fin/accent slots are unmatched")
        need(same(browser.get("paintFactory"), BROWSER_FACTORY),
             "browser factory configuration, live canvas bindings or accent slots are unverified")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    lanes = cli.add_subparsers(dest="lane", required=True)
    inputs = lanes.add_parser("factory-inputs", help="Check locally supplied factory inputs, without rendering")
    inputs.add_argument("paint", type=Path)
    pair = lanes.add_parser("pair", help="Match independent paint receipt fields, without reading images")
    pair.add_argument("mode", choices=(NEUTRAL, FACTORY))
    pair.add_argument("native", type=Path)
    pair.add_argument("browser", type=Path)
    pair.add_argument("--paint", type=Path)
    args = cli.parse_args()
    if args.lane == "factory-inputs":
        factory_inputs(args.paint)
        mode = FACTORY
    else:
        need((args.paint is not None) == (args.mode == FACTORY),
             "provide the exact local paint folder only for the factory lane")
        proof = factory_inputs(args.paint) if args.paint else None
        admit(args.mode, document(read_file(args.native, 65_536)),
              document(read_file(args.browser, 65_536)), proof)
        mode = args.mode
    print(json.dumps(dict(gate=args.lane, paintMode=mode, paintInputsMatched=True, frameVerified=False)))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, TypeError) as exc:
        print("Paint not admitted:", str(exc), file=sys.stderr)
        raise SystemExit(1) from None
    except OSError:
        print("Paint not admitted: a required private local input is unavailable.", file=sys.stderr)
        raise SystemExit(1) from None

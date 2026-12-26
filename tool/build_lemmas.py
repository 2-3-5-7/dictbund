"""Build indexed offline dictionaries from a local Simplemma 2.0 checkout.

Usage: python tool/build_lemmas.py PATH_TO_SIMPLEMMA de en
Run in the project root. No Python dependencies are required in the app.
"""
import argparse
import struct
import sys
import zlib
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("checkout", type=Path)
parser.add_argument("languages", nargs="+")
args = parser.parse_args()
sys.path.insert(0, str(args.checkout.resolve()))
from simplemma.strategies.dictionaries.dictionary_factory import _read_decompressed
from simplemma.strategies.dictionaries.frontcode import _read_header, _iter_records

# One sparse index entry per group. The first word of each group is
# uncompressed to allow binary search without inflating adjacent groups.
def build(lang):
    raw = _read_decompressed(lang)
    reverse, count, start = _read_header(raw)
    if reverse:
        raise ValueError(f"Reversed lexicon not supported: {lang}")
    index = []
    blocks = bytearray()
    group = bytearray()
    prev = b""
    for i, (_, key, lemma) in enumerate(_iter_records(raw, start)):
        if i % 256 == 0:
            if group:
                blocks.extend(zlib.compress(group))
            index.append(len(blocks))
            blocks.append(len(key))
            blocks.extend(key)
            group.clear()
            prev = b""
            previous_lemma = None
        assert len(key) < 255 and len(lemma) < 255
        assert not prev or prev < key
        common = 0
        while common < len(prev) and prev[common] == key[common]:
            common += 1
        group.extend((common, len(key) - common))
        group.extend(key[common:])
        if lemma == previous_lemma:
            group.append(255)
        else:
            shared = 0
            while shared < min(len(key), len(lemma)) and key[shared] == lemma[shared]:
                shared += 1
            assert shared < 255
            group.extend((shared, len(lemma) - shared))
            group.extend(lemma[shared:])
        prev, previous_lemma = key, lemma
    assert count == i + 1
    blocks.extend(zlib.compress(group))
    index.append(len(blocks))
    header = struct.pack("<4sI", b"DBL1", len(index)-1)
    data = header + struct.pack(f"<{len(index)}I", *index) + blocks
    dest = Path("assets/lemmas") / (lang + ".bin")
    dest.parent.mkdir(exist_ok=True, parents=True)
    dest.write_bytes(data)
    print(lang, count, len(data), flush=True)

for lang in args.languages:
    build(lang)

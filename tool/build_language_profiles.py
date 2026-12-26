"""Rebuild from the project root with Python 3, wordfreq==3.1.1 and msgpack.
Only the packaged data files and attribution text are needed from wordfreq.
"""
from collections import Counter, defaultdict
from importlib.metadata import distribution
from pathlib import Path
import gzip
import json
import math
import msgpack

source = distribution("wordfreq")
assert source.version == "3.1.1"
credits = source.read_text("METADATA").split("## License")[1]
notice = """DictBund offline language profiles
Derived from wordfreq 3.1.1 by Robyn Speer and contributors.
https://github.com/rspeer/wordfreq/tree/v3.1.1
CC BY-SA 4.0 https://creativecommons.org/licenses/by-sa/4.0/
Changes: selected Latin words, grouped close frequencies into candidate
languages and calculated word-boundary trigram scores. This license applies
to this data asset. Upstream credits and sources follow.

""" + credits
languages = ["de", "en", "fr", "es", "it", "pt", "nl"]
words = defaultdict(dict)
scores = {}
for code in languages:
    path = source.locate_file(f"wordfreq/data/large_{code}.msgpack.gz")
    with gzip.open(path) as stream:
        header, *buckets = msgpack.unpack(stream)
    assert header["format"] == "cB"
    grams = Counter()
    for cost, bucket in enumerate(buckets):
        if cost > 610:
            break
        for word in bucket:
            if not word.isalpha() or any(ord(c) > 0x17f for c in word):
                continue
            words[word][code] = cost
            padded = "^" + word + "$"
            grams.update(padded[i:i + 3] for i in range(len(word)))
    total = sum(grams.values())
    scores[code] = {g: round(-10 * math.log10((count + 1) / total))
                    for g, count in grams.items() if count >= 2}

candidates = {}
for word, weights in words.items():
    best = min(weights.values())
    if best > 550:
        continue
    candidates[word] = "".join(code for code, cost in weights.items() if cost <= best + 85)
profiles = {g: [scores[c].get(g, 57) for c in languages]
            for g in sorted(set().union(*scores.values()))}
data = dict(notice=notice, languages=languages, words=candidates, trigrams=profiles)
encoded = json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode()
Path("assets/languages.json.gz").write_bytes(gzip.compress(encoded, mtime=0))
print(len(candidates), len(profiles))

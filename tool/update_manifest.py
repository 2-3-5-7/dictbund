"""Writes update.json, which the app reads to find a newer version.

Usage: python3 tool/update_manifest.py <folder with the packages>
"""

import hashlib
import json
import pathlib
import re
import sys

out = pathlib.Path(sys.argv[1])
version = re.search(
    r"^version: ([\d.]+)\+", pathlib.Path("pubspec.yaml").read_text("utf-8"), re.M
).group(1)
sections = re.split(
    r"^## +", pathlib.Path("CHANGELOG.md").read_text("utf-8"), flags=re.M
)[1:]
changes = []
for section in sections[:15]:
    name, _, notes = section.partition("\n")
    notes = re.sub(r"^- ", "· ", notes.strip(), flags=re.M)
    changes.append({"version": name.strip(), "notes": notes})

manifest = {"version": version, "changes": changes}
for system, name in [
    ("android", "dictbund-android.apk"),
    ("windows", "dictbund-windows.zip"),
]:
    data = (out / name).read_bytes()
    manifest[system] = {
        "file": name,
        "size": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
    }
(out / "update.json").write_text(
    json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", "utf-8"
)
print(f"{version}: {len(changes)} versions listed")

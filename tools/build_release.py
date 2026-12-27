#!/usr/bin/env python3
"""Build an installable QoL archive, excluding the optional soundpack."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import argparse
import re

ROOT = Path(__file__).resolve().parent.parent
MODS = ("aura_checker", "chat_helper", "fishing_diary", "garden_stats_alltime", "offering_journal", "sky_orb")
ALLOWED = {".lua", ".xml", ".md", ".txt", ".png"}

def build(version):
    if not re.fullmatch(r"v?\d+\.\d+\.\d+(?:-[a-zA-Z0-9.-]+)?", version):
        raise ValueError("Invalid semantic version")
    version = "v" + version.lstrip("v")
    out = ROOT / "dist" / f"Shorelands-QoL-{version}.zip"
    out.parent.mkdir(exist_ok=True)
    with ZipFile(out, "w", ZIP_DEFLATED) as z:
        for name in MODS:
            mod = ROOT / "mods" / name
            for required in ("mod.xml", "init.lua", "settings.lua"):
                if not (mod / required).is_file():
                    raise FileNotFoundError(mod / required)
            for p in sorted(mod.rglob("*")):
                if p.is_file() and not p.is_symlink() and p.suffix.lower() in ALLOWED and not any(part.startswith(".") for part in p.relative_to(mod).parts):
                    z.write(p, p.relative_to(ROOT / "mods").as_posix())
    with ZipFile(out) as z:
        assert z.testzip() is None
    return out

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", default="0.1.0")
    print(build(parser.parse_args().version))

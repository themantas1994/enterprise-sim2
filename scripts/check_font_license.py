#!/usr/bin/env python3
"""Fails unless every given export artifact carries the Antonio font notice and the full OFL 1.1 text.

The SIL Open Font License requires the copyright notice and the licence to travel with the font. The export presets pack
ui/themes/tng/fonts/OFL.txt and FONT-NOTICE.txt; this proves it on the real artifact: the whole file text must occur in the
artifact (a Linux or Windows executable with the embedded pck, a .pck, or an .apk/.aab, whose entries are opened and searched).
Usage: python3 -I scripts/check_font_license.py <artifact>...    Exit 1 when one lacks the text, 2 on a bad argument.
"""
import re
import sys
import zipfile
from pathlib import Path

FONTS = Path(__file__).resolve().parent.parent / "ui" / "themes" / "tng" / "fonts"
COPYRIGHT = b"Copyright 2013 The Antonio Project Authors"


def needles():
    ofl = (FONTS / "OFL.txt").read_bytes()
    notice = (FONTS / "FONT-NOTICE.txt").read_bytes()
    assert COPYRIGHT in ofl and b"SIL OPEN FONT LICENSE Version 1.1" in ofl and len(ofl) > 4000, "OFL.txt is not the full licence"
    return {"full OFL 1.1 text": ofl, "font notice": notice}


def blobs(path):
    """The byte strings to search: the file itself, or each entry of a zip (apk, aab) and, inside it, each nested archive."""
    data = path.read_bytes()
    yield str(path), data
    if zipfile.is_zipfile(path):
        with zipfile.ZipFile(path) as z:
            for info in z.infolist():
                yield f"{path}!{info.filename}", z.read(info)


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    want = needles()
    bad = 0
    for a in sys.argv[1:]:
        p = Path(a)
        if not p.is_file():
            print(f"FAIL: no such artifact: {a}", file=sys.stderr)
            return 2
        found = {}
        for where, data in blobs(p):
            for label, needle in want.items():
                if label not in found and needle in data:
                    found[label] = where
        missing = [k for k in want if k not in found]
        if missing:
            bad = 1
            print(f"FAIL: {a} lacks the {' and the '.join(missing)}", file=sys.stderr)
        else:
            print(f"font license: OK {a} ({', '.join(f'{k} in {v.split('!')[-1] if '!' in v else 'the file'}' for k, v in found.items())})")
    return bad


if __name__ == "__main__":
    sys.exit(main())

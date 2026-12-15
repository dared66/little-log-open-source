"""Pack the first 731 days of the pinned WHO Anthro tables into a Flutter asset.

Pass a directory containing the original weianthro.txt, lenanthro.txt and
hcanthro.txt files. Preserve their original line endings for hash verification.
"""

import csv
import hashlib
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
CHECK = (ROOT / "scripts/check_who_growth.dart").read_text()
NAMES = ("weianthro", "lenanthro", "hcanthro")


def pack(directory):
    tables = []
    for name in NAMES:
        filename = name + ".txt"
        data = (directory / filename).read_bytes()
        digest = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if not re.search(rf"'{re.escape(filename)}':\s*'{digest}'", CHECK):
            raise ValueError(f"{filename} differs from the reviewed WHO baseline")
        table = {}
        for row in csv.DictReader(data.decode().splitlines(), delimiter="\t"):
            day = int(row["age"])
            if 0 <= day <= 730:
                key = (int(row["sex"]), day)
                if key in table or row.get("loh", "L") != "L":
                    raise ValueError(f"Unexpected row in {filename} at {key}")
                table[key] = [row[c] for c in ("l", "m", "s")]
        tables.append(table)
    rows = [["sex", "day", "weightL", "weightM", "weightS", "lengthL", "lengthM", "lengthS",
             "headL", "headM", "headS"]]
    for sex in (1, 2):
        for day in range(731):
            rows.append([str(sex), str(day), *(v for table in tables for v in table[sex, day])])
    return "".join(",".join(row) + "\n" for row in rows)


if __name__ == "__main__":
    (ROOT / "assets/growth/who_lms.csv").write_text(pack(Path(sys.argv[1])))

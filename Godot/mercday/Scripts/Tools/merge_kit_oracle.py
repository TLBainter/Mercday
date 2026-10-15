#Merges DumpKitOracle output into the models.json oracle for the named labels only.
#Usage: python merge_kit_oracle.py <dump.json> <models.json> <label> [<label> ...]
#A label is a base id (f_acacia, cy_b19) or a variant id#v; shell-style patterns such as f_oak#* or *#* are allowed.
#A base id also replaces its ruins_raw entry when models.json has one. Only keys already in an entry are replaced.
import fnmatch
import json
import sys


def norm(v):
    if isinstance(v, float) and v.is_integer():
        return int(v)
    if isinstance(v, list):
        return [norm(x) for x in v]
    if isinstance(v, dict):
        return {k: norm(x) for k, x in v.items()}
    return v


def flat(doc):
    out = {}
    for mid, row in doc.get("models", {}).items():
        out[mid] = row
    for mid, rows in doc.get("variants", {}).items():
        for v, row in rows.items():
            out["%s#%s" % (mid, v)] = row
    return out


def main():
    if len(sys.argv) < 4:
        sys.exit("usage: merge_kit_oracle.py <dump.json> <models.json> <label> [<label> ...]")
    with open(sys.argv[1], encoding="utf-8") as f:
        dump = norm(json.load(f))
    with open(sys.argv[2], encoding="utf-8") as f:
        doc = json.load(f)
    have = flat(doc)
    got = flat(dump)
    picked = [k for k in have if any(fnmatch.fnmatchcase(k, p) for p in sys.argv[3:])]
    missing = [k for k in picked if k not in got]
    if missing:
        sys.exit("labels missing from the dump: %s" % ", ".join(missing[:10]))
    unmatched = [p for p in sys.argv[3:] if not any(fnmatch.fnmatchcase(k, p) for k in have)]
    if unmatched:
        sys.exit("labels missing from models.json: %s" % ", ".join(unmatched))
    changed = 0
    for label in picked:
        row = have[label]
        before = json.dumps(row)
        for k in row:
            if k in got[label]:
                row[k] = got[label][k]
        changed += before != json.dumps(row)
    raw = 0
    for label in picked:
        if label in doc.get("ruins_raw", {}):
            if label not in dump.get("ruins_raw", {}):
                sys.exit("ruins_raw %s missing from the dump" % label)
            raw += doc["ruins_raw"][label] != dump["ruins_raw"][label]
            doc["ruins_raw"][label] = dump["ruins_raw"][label]
    with open(sys.argv[2], "w", encoding="ascii", newline="\n") as f:
        f.write(json.dumps(doc, indent=1) + "\n")
    print("merge_kit_oracle: %d labels matched, %d changed, %d ruins_raw changed" % (len(picked), changed, raw))


if __name__ == "__main__":
    main()

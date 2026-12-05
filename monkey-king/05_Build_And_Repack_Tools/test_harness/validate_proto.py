"""Validasi pesan S2C hasil harness terhadap cs.proto (pengganti pbc.encode di PC)."""
import json, os, re, sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_CANDIDATES = [
    os.path.normpath(os.path.join(_HERE, "..", "..", "03_Local_Server_Emulator", "proto", "cs.proto")),
    os.path.normpath(os.path.join(_HERE, "..", "..", "..", "MonkeyKing_Project", "03_Server_Protocol", "proto", "cs.proto")),
]
PROTO = next((p for p in _CANDIDATES if os.path.exists(p)), _CANDIDATES[0])
src = open(PROTO, encoding="utf-8", errors="replace").read()
src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
src = re.sub(r"//[^\n]*", "", src)

messages, enums = {}, set()
stack = []
tok = re.finditer(r"(message|enum)\s+(\w+)\s*\{|\}|(required|optional|repeated)\s+([\w.]+)\s+(\w+)\s*=\s*(\d+)", src)
for m in tok:
    if m.group(1):
        stack.append((m.group(1), m.group(2)))
        if m.group(1) == "message":
            messages.setdefault(m.group(2), {})
        else:
            enums.add(m.group(2))
    elif m.group(0) == "}":
        if stack:
            stack.pop()
    elif m.group(3):
        msgs = [s for s in stack if s[0] == "message"]
        if msgs:
            messages[msgs[-1][1]][m.group(5)] = (m.group(3), m.group(4).split(".")[-1])

INT_U = {"uint32", "uint64", "fixed32", "fixed64"}
INT_S = {"int32", "int64", "sint32", "sint64", "sfixed32", "sfixed64"}
errors = []

def check_scalar(path, typ, v):
    if typ in INT_U:
        ok = isinstance(v, int) and not isinstance(v, bool) and v >= 0
    elif typ in INT_S:
        ok = isinstance(v, int) and not isinstance(v, bool)
    elif typ in ("float", "double"):
        ok = isinstance(v, (int, float)) and not isinstance(v, bool)
    elif typ == "bool":
        ok = isinstance(v, bool)
    elif typ in ("string", "bytes"):
        ok = isinstance(v, str)
    elif typ in enums:
        ok = isinstance(v, (int, str))
    else:
        return False
    if not ok:
        errors.append(f"{path}: tipe {typ} tidak cocok dengan nilai {v!r}")
    return True

def check_msg(path, name, obj):
    fields = messages.get(name)
    if fields is None:
        errors.append(f"{path}: message {name} tidak ada di proto")
        return
    if not isinstance(obj, dict):
        errors.append(f"{path}: {name} harus tabel, dapat {obj!r}")
        return
    for k, v in obj.items():
        if k not in fields:
            errors.append(f"{path}.{k}: field tidak ada di {name}")
            continue
        label, typ = fields[k]
        vals = v
        if label == "repeated":
            if isinstance(v, dict) and not v:
                vals = []
            if not isinstance(vals, list):
                errors.append(f"{path}.{k}: repeated harus array")
                continue
        else:
            vals = [v]
            if isinstance(v, list):
                errors.append(f"{path}.{k}: bukan repeated tapi array")
                continue
        for i, item in enumerate(vals):
            p = f"{path}.{k}" + (f"[{i}]" if label == "repeated" else "")
            if not check_scalar(p, typ, item):
                check_msg(p, typ, item)
    for k, (label, typ) in fields.items():
        if label == "required" and k not in obj:
            errors.append(f"{path}.{k}: field required hilang ({name})")

data = json.load(open(sys.argv[1], encoding="utf-8"))
seen = {}
for i, rec in enumerate(data):
    name = rec["name"]
    seen[name] = seen.get(name, 0) + 1
    msg = rec.get("msg") or {}
    check_msg(f"#{i}:{name}", name, msg)

print(f"proto: {len(messages)} message terbaca")
print("pesan divalidasi:", ", ".join(f"{k} x{v}" for k, v in sorted(seen.items())))
if errors:
    print(f"\n{len(errors)} MASALAH:")
    for e in dict.fromkeys(errors):
        print("  -", e)
    sys.exit(1)
print("\nSEMUA PESAN S2C SESUAI cs.proto")

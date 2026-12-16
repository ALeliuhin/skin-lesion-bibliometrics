import requests, json, sys
B = "http://127.0.0.1:3333"
S = requests.Session()
def token(): return S.get(B + "/command/core/get-csrf-token").json()["token"]
def create(path, name):
    opts = {"separator": ",", "headerLines": 1, "guessCellValueTypes": False, "encoding": "UTF-8"}
    r = S.post(B + "/command/core/create-project-from-upload", params={"csrf_token": token()},
               files={"project-file": open(path, "rb")},
               data={"project-name": name, "format": "text/line-based/*sv", "options": json.dumps(opts)}, allow_redirects=False)
    loc = r.headers.get("Location", ""); return loc.split("project=")[-1]
def apply_ops(pid, ops):
    return S.post(B + "/command/core/apply-operations", params={"csrf_token": token()}, data={"project": pid, "operations": json.dumps(ops)}).json()
def clusters(pid, col, ctype, func, params=None):
    c = {"type": ctype, "function": func, "column": col, "params": params or {}}
    return S.post(B + "/command/core/compute-clusters", params={"csrf_token": token()}, data={"project": pid, "engine": json.dumps({"facets": [], "mode": "row-based"}), "clusterer": json.dumps(c)}).json()
import re
def pick(cl):
    # Merge target: the most frequent value; ties go to the cleanest spelling
    # (no punctuation at the ends, no inner hyphenation breaks, singular where possible).
    def bad(v): return (bool(re.search(r"[^a-z0-9+ ()\-/]", v)) , bool(re.search(r"\w-\w", v)) and ' ' in v, v.endswith('s'), len(v))
    return sorted(cl, key=lambda x: (-x['c'], bad(x['v'])))[0]['v']
def mass_edit(pid, merges, label):
    ops = [{"op": "core/mass-edit", "engineConfig": {"facets": [], "mode": "row-based"}, "columnName": "keyword", "expression": "value",
            "edits": [{"from": [v for v in vals if v != to], "fromBlank": False, "fromError": False, "to": to}],
            "description": f"{label}: merge into '{to}'"} for to, vals in merges if any(v != to for v in vals)]
    return apply_ops(pid, ops), len(ops)

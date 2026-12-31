#!/usr/bin/env python3
"""NocoDB Agent Tasks board helper for Boat Codex.
Usage:
  board.py list [--limit N]          list records (default limit 5)
  board.py in-progress               show the In Progress row(s)
  board.py patch <Id> '<json>'       PATCH fields, e.g. patch 12 '{"Status":"Done"}'
Token: read from ~/astra/nocodb.env (mode 600) as XC_TOKEN=<token>.
The token value is never printed.
Board: base p4lq8dkd4pp67i0, table mr4cx7mh3q0f9e7 (Agent Tasks copy).
"""
import json, sys, os, urllib.request, urllib.error
HOST="https://nocodb-render-mvp.onrender.com"; TABLE="mr4cx7mh3q0f9e7"
ENVF=os.path.expanduser("~/astra/nocodb.env")
def token():
    try:
        for line in open(ENVF):
            line=line.strip()
            if line.startswith("XC_TOKEN="):
                v=line.split("=",1)[1].strip().strip('"').strip("'")
                if v: return v
    except FileNotFoundError: pass
    sys.exit("XC_TOKEN not set: put the NocoDB xc-token in ~/astra/nocodb.env (mode 600) as XC_TOKEN=<value>")
def call(method, path, data=None):
    req=urllib.request.Request(HOST+path, method=method, data=json.dumps(data).encode() if data is not None else None,
        headers={"Content-Type":"application/json","xc-token":token()})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            body=r.read().decode(); return json.loads(body) if body else {}
    except urllib.error.HTTPError as e:
        sys.exit("HTTP %s: %s" % (e.code, e.read().decode()[:500]))
def main():
    cmd=sys.argv[1] if len(sys.argv)>1 else "in-progress"
    if cmd=="list":
        lim=int(sys.argv[2]) if len(sys.argv)>2 else 5
        r=call("GET", f"/api/v2/tables/{TABLE}/records?offset=0&limit={lim}")
        for rec in r.get("list",[]): print(rec.get("Id"), "|", rec.get("Status"), "|", rec.get("Title"))
    elif cmd=="in-progress":
        r=call("GET", f"/api/v2/tables/{TABLE}/records?offset=0&limit=100")
        rows=[x for x in r.get("list",[]) if x.get("Status")=="In Progress"]
        print(json.dumps(rows, indent=1)[:4000] if rows else "no In Progress row")
    elif cmd=="patch":
        rec=json.loads(sys.argv[3]); rec["Id"]=int(sys.argv[2])
        print(json.dumps(call("PATCH", f"/api/v2/tables/{TABLE}/records", rec))[:1000])
    else: sys.exit(__doc__)
if __name__=="__main__": main()

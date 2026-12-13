#!/usr/bin/env python3
"""Publish one local agent's latest status to Relay. Python 3 standard library."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile
import time

def main():
    p = argparse.ArgumentParser()
    p.add_argument("provider")
    p.add_argument("id")
    p.add_argument("status", choices=["running","waiting","idle","failed","done","remove"])
    p.add_argument("--title")
    p.add_argument("--cwd",default=os.getcwd())
    p.add_argument("--url",default="")
    p.add_argument("--ttl",type=int,default=120)
    a = p.parse_args()
    if not a.id.isascii() or not all(ch.isalnum() or ch in "._-" for ch in a.id) or not 1 <= len(a.id) <= 128 or a.id in (".",".."):
        p.error("Use letters, digits, dots, dashes and underscores in the session ID.")
    if not a.provider.strip() or "|" in a.provider or (a.url and not a.url.startswith("https://")):
        p.error("Supply a provider name without pipes and an optional https URL.")
    root=Path.home()/"Library/Application Support/Relay/Providers"
    root.mkdir(exist_ok=True,parents=True,mode=0o700)
    file=root/(hashlib.sha256((a.provider+"|"+a.id).encode()).hexdigest()+".json")
    if a.status=="remove":
        file.unlink(missing_ok=True)
        return
    row=dict(vars(a),updatedAt=time.time(),title=a.title or a.id)
    with tempfile.NamedTemporaryFile(mode="w",dir=root,delete=False) as f:
        json.dump(row,f)
    os.replace(f.name,file)

if __name__=="__main__":
    main()

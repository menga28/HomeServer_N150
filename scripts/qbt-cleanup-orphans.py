#!/usr/bin/env python3
"""Rimuove da qBittorrent (categorie 'tv' e 'Movies') i torrent completati il
cui file non e' piu' agganciato (hardlink) alla libreria Sonarr/Radarr:
significa che un upgrade di qualita' lo ha gia' sostituito, quindi e'
superfluo tenerlo in seeding. I torrent ancora collegati alla libreria non
vengono mai toccati, quindi restano in seeding senza limiti di ratio/tempo.
"""
import argparse
import os
import time
from pathlib import Path

import requests

REPO_DIR = Path(__file__).resolve().parent.parent
ENV_FILE = REPO_DIR / ".env"
QBT_URL = "http://localhost:8080"
CONTENT_PREFIX = "/data/"
HOST_PREFIX = "/mnt/hdd_esterno/"
CATEGORIES = ["tv", "Movies"]
MIN_AGE_HOURS = 48  # margine di sicurezza per dare tempo a Sonarr/Radarr (o a un import manuale)


def load_env():
    env = {}
    for line in ENV_FILE.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        env[k] = v
    return env


def to_host_path(content_path):
    if content_path.startswith(CONTENT_PREFIX):
        return HOST_PREFIX + content_path[len(CONTENT_PREFIX):]
    return content_path


def is_orphan(host_path):
    """True se nessun file sotto questo path ha ancora un hardlink altrove (nlink <= 1)."""
    p = Path(host_path)
    if p.is_file():
        return os.stat(p).st_nlink <= 1
    if p.is_dir():
        files = [f for f in p.rglob("*") if f.is_file()]
        if not files:
            return False
        return all(os.stat(f).st_nlink <= 1 for f in files)
    return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true", help="mostra solo cosa verrebbe rimosso")
    args = parser.parse_args()

    env = load_env()
    session = requests.Session()
    session.post(
        f"{QBT_URL}/api/v2/auth/login",
        data={"username": env["QBT_USER"], "password": env["QBT_PASS"]},
    ).raise_for_status()

    now = time.time()
    removed = []
    for category in CATEGORIES:
        torrents = session.get(
            f"{QBT_URL}/api/v2/torrents/info", params={"category": category}
        ).json()
        for t in torrents:
            if t["progress"] < 1:
                continue
            if (now - t["completion_on"]) / 3600 < MIN_AGE_HOURS:
                continue
            if not is_orphan(to_host_path(t["content_path"])):
                continue
            if not args.dry_run:
                session.post(
                    f"{QBT_URL}/api/v2/torrents/delete",
                    data={"hashes": t["hash"], "deleteFiles": "true"},
                )
            removed.append((t["name"], t["size"]))
            action = "Da rimuovere" if args.dry_run else "Rimosso"
            print(f"{action} (superato da upgrade) [{category}]: {t['name']} ({t['size'] / 1e9:.2f} GB)")

    if removed:
        verb = "Libererebbe" if args.dry_run else "Totale liberato"
        print(f"{verb}: {sum(s for _, s in removed) / 1e9:.2f} GB ({len(removed)} torrent)")
    else:
        print("Nessun torrent orfano da rimuovere")


if __name__ == "__main__":
    main()

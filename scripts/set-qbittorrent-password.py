#!/usr/bin/env python3
"""Set the qBittorrent WebUI password and update everything that stores it.

What it does:
  1. Logs in to qBittorrent on servarr with the current password from
     ansible/secrets/apps.env.sops. On a fresh install (no password set yet),
     it uses the temporary password qBittorrent prints in its logs.
  2. Sets the new password in qBittorrent.
  3. Updates the qBittorrent download client in Sonarr, Radarr, Lidarr, and
     Prowlarr (API keys are read from each app's config.xml on servarr).
  4. Re-encrypts the new value into ansible/secrets/apps.env.sops.

Usage (new password is read from the terminal, never from the command line):
  scripts/set-qbittorrent-password.py

Needs: sops (with ~/.config/sops/age/keys.txt), ssh access to servarr, and
python3 on servarr (installed by the bootstrap role).
"""
import base64
import getpass
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SECRETS = REPO / "ansible" / "secrets" / "apps.env.sops"
AGE_KEY = os.environ.get("SOPS_AGE_KEY_FILE", str(Path.home() / ".config/sops/age/keys.txt"))


def servarr_target():
    """user@address of servarr. SERVARR overrides it; otherwise read the node's generated inventory."""
    if os.environ.get("SERVARR"):
        return os.environ["SERVARR"]
    node = os.environ.get("NODE", "pve")
    inventory = REPO / "ansible" / "inventory" / f"{node}.yml"
    if not inventory.exists():
        sys.exit(f"{inventory} not found. Run scripts/gen-inventory.py {node} after tofu apply, or set SERVARR=user@address.")
    out = subprocess.run(
        ["ansible-inventory", "-i", str(inventory), "--host", "servarr"],
        check=True, capture_output=True, text=True,
    ).stdout
    address = json.loads(out)["ansible_host"]
    admin = re.search(r"^admin_user:\s*(\S+)", (REPO / "ansible" / "group_vars" / "all.yml").read_text(), re.M)
    if not admin:
        sys.exit("admin_user is not set in ansible/group_vars/all.yml")
    return f"{admin.group(1)}@{address}"


SERVARR = servarr_target()

# Runs on servarr. Reads its input JSON from stdin.
REMOTE = r'''
import http.cookiejar, json, re, subprocess, sys, urllib.error, urllib.parse, urllib.request
inp = json.load(sys.stdin)
QB = "http://127.0.0.1:8080"
ARR = {"sonarr": (8989, "v3"), "radarr": (7878, "v3"), "lidarr": (8686, "v1"), "prowlarr": (9696, "v1")}

def key(app):
    xml = open(f"/docker/homelab/media/arr/{app}/config.xml").read()
    return re.search(r"<ApiKey>([^<]+)</ApiKey>", xml).group(1)

def qb_login(user, pw):
    """Returns an opener with the session cookie, or None if the login is rejected."""
    jar = http.cookiejar.CookieJar()
    op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
    data = urllib.parse.urlencode({"username": user, "password": pw}).encode()
    try:
        resp = op.open(QB + "/api/v2/auth/login", data=data, timeout=15)
    except urllib.error.HTTPError:
        return None  # 401 for a wrong password
    body = resp.read().decode().strip()
    ok = resp.status in (200, 204) and body != "Fails." and len(jar) > 0
    return op if ok else None

def temp_password():
    logs = subprocess.run(["docker", "logs", "qbittorrent"], capture_output=True, text=True).stdout
    found = re.findall(r"temporary password is provided for this session: (\S+)", logs)
    return found[-1] if found else None

result = {"steps": []}
op = qb_login(inp["user"], inp["old"])
if op is None:
    tmp = temp_password()
    if tmp:
        op = qb_login("admin", tmp)
        result["steps"].append("used temporary password from logs")
if op is None:
    print(json.dumps({"error": "could not log in to qBittorrent with the current or temporary password"}))
    sys.exit(1)

form = urllib.parse.urlencode({"json": json.dumps({"web_ui_username": inp["user"], "web_ui_password": inp["new"]})})
op.open(QB + "/api/v2/app/setPreferences", data=form.encode(), timeout=15).read()
result["steps"].append("qBittorrent password set")
if qb_login(inp["user"], inp["new"]) is None:
    print(json.dumps({"error": "login with the new password failed"}))
    sys.exit(1)
result["steps"].append("login with new password verified")

for app, (port, ver) in ARR.items():
    base = f"http://127.0.0.1:{port}/api/{ver}"
    headers = {"X-Api-Key": key(app), "Content-Type": "application/json"}
    req = urllib.request.Request(base + "/downloadclient", headers=headers)
    clients = json.load(urllib.request.urlopen(req, timeout=15))
    for c in clients:
        if c.get("implementation") != "QBittorrent":
            continue
        for f in c["fields"]:
            if f["name"] == "password":
                f["value"] = inp["new"]
        put = urllib.request.Request(f"{base}/downloadclient/{c['id']}", method="PUT",
                                     headers=headers, data=json.dumps(c).encode())
        urllib.request.urlopen(put, timeout=30).read()
        result["steps"].append(f"{app}: qBittorrent client '{c['name']}' updated")
print(json.dumps(result))
'''


def decrypt_env() -> dict:
    env = os.environ.copy()
    env["SOPS_AGE_KEY_FILE"] = AGE_KEY
    out = subprocess.run(
        ["sops", "--decrypt", "--input-type", "dotenv", "--output-type", "dotenv", str(SECRETS)],
        capture_output=True, text=True, check=True, env=env,
    ).stdout
    return dict(re.findall(r"^([A-Z_]+)=(.*)$", out, re.M))


def reencrypt(values: dict) -> None:
    """Write the decrypted values back to the encrypted file (plaintext never hits disk)."""
    body = "".join(f"{k}={v}\n" for k, v in values.items())
    env = os.environ.copy()
    env["SOPS_AGE_KEY_FILE"] = AGE_KEY
    enc = subprocess.run(
        ["sops", "--encrypt", "--filename-override", str(SECRETS.relative_to(REPO)),
         "--input-type", "dotenv", "--output-type", "dotenv", "/dev/stdin"],
        input=body, capture_output=True, text=True, check=True, env=env, cwd=REPO,
    ).stdout
    tmp = tempfile.NamedTemporaryFile("w", delete=False, dir=SECRETS.parent)
    tmp.write(enc)
    tmp.close()
    os.replace(tmp.name, SECRETS)


def main() -> int:
    current = decrypt_env()
    new = getpass.getpass("New qBittorrent password: ")
    if len(new) < 12:
        print("Use at least 12 characters.", file=sys.stderr)
        return 1
    if new != getpass.getpass("Repeat: "):
        print("Passwords do not match.", file=sys.stderr)
        return 1

    payload = json.dumps({"user": current["QBITTORRENT_USERNAME"],
                          "old": current["QBITTORRENT_PASSWORD"], "new": new})
    # The remote code travels as base64 in the command line; the password only goes over stdin.
    code_b64 = base64.b64encode(REMOTE.encode()).decode()
    remote_cmd = f'python3 -c "$(echo {code_b64} | base64 -d)"'
    proc = subprocess.run(["ssh", SERVARR, remote_cmd],
                          input=payload, capture_output=True, text=True)
    try:
        result = json.loads(proc.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        print("Remote step failed:", proc.stderr.strip()[-500:], file=sys.stderr)
        return 1
    if "error" in result:
        print("Error:", result["error"], file=sys.stderr)
        return 1
    for step in result["steps"]:
        print(" -", step)

    current["QBITTORRENT_PASSWORD"] = new
    reencrypt(current)
    print(" - ansible/secrets/apps.env.sops updated")
    print("Done. Run ansible-playbook with -e wire_apps=true only on a rebuild.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

"""Resolve only public fields. Git and OpenSSH own their respective file formats."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

MARKER = "# Managed by nix run .#provision"
INCLUDE = "Include hm-vcs.conf"


def output(*args):
    return subprocess.check_output(args, stderr=subprocess.DEVNULL, text=True)


def read(op, ref):
    value = output(op, "read", "--no-newline", ref)
    if not value.strip() or not value.isprintable() or "PRIVATE KEY" in value:
        raise ValueError("Invalid public field")
    return value


def public_key(value):
    kind, data, *_ = value.split()
    if not re.fullmatch(r"(?:sk-)?(?:ssh-|ecdsa-)[\w@.-]+", kind):
        raise ValueError("Invalid SSH key")
    key = f"{kind} {data}"
    subprocess.run(["ssh-keygen", "-lf", "-"], input=key + "\n", text=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    return key


def install(files):
    # Stage beside each destination. WSL may span two different filesystems.
    previous = {}
    staged = {}
    applied = []
    try:
        for path, content in files.items():
            previous[path] = path.read_bytes() if path.exists() else None
            if previous[path] == content.encode():
                continue
            path.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
                staged[path] = Path(tmp.name)
                tmp.write(content.encode())
        for path, temp in staged.items():
            temp.replace(path)
            applied.append(path)
    except BaseException:
        for path in reversed(applied):
            if previous[path] is None:
                path.unlink()
            else:
                path.write_bytes(previous[path])
        raise
    finally:
        for temp in staged.values():
            temp.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config", type=Path)
    parser.add_argument("profile")
    parser.add_argument("op")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    cfg = json.loads(args.config.read_text())
    if not cfg["enable"] and not args.dry_run:
        raise SystemExit("Configure and enable nix/identities.nix, then switch first.")

    home = Path.home()
    git = home / ".config/git"
    ssh_home = home
    if args.profile.endswith("-wsl2"):
        windows = output("cmd.exe", "/d", "/c", "echo %USERPROFILE%").strip()
        ssh_home = Path(output("wslpath", "-u", windows).strip())
        if not ssh_home.is_absolute() or not ssh_home.is_dir():
            raise SystemExit("Cannot locate the Windows profile.")
    ssh = ssh_home / ".ssh"
    if git.is_symlink() or ssh.is_symlink():
        raise SystemExit("Refusing to provision through a Git or SSH directory link.")

    files = {ssh / "hm-vcs.conf": MARKER + "\n" + cfg["ssh"]}
    accounts = cfg["identities"]
    for name in accounts:
        files[git / f"hm-{name}.gitconfig"] = None
        files[ssh / f"hm-{name}.pub"] = None
    for path in files:
        print(path)
        if path.is_symlink() or (path.exists() and (
            not path.is_file() or not path.read_bytes().startswith((MARKER + "\n").encode())
        )):
            raise SystemExit(f"Refusing to replace unmanaged {path}")

    config = ssh / "config"
    if not config.exists() and not config.is_symlink():
        print(config)
        files[config] = INCLUDE + "\n"
    else:
        first = next((line.strip() for line in config.read_text().splitlines()
                      if line.strip() and not line.lstrip().startswith("#")), "")
        if first != INCLUDE:
            raise SystemExit(f"Add '{INCLUDE}' before other settings in {config} and retry.")
    if args.dry_run:
        print("Preview only. No 1Password reads or writes.")
        return

    for name, refs in accounts.items():
        fields = {k: read(args.op, ref) for k, ref in refs.items()}
        auth = public_key(fields["authenticationKey"])
        signing = public_key(fields["signingKey"])
        if not re.fullmatch(r"[^@\s<>]+@[^@\s<>]+", fields["email"]):
            raise ValueError("Invalid email")
        files[ssh / f"hm-{name}.pub"] = f"{MARKER}\n{auth}\n"
        with tempfile.TemporaryDirectory() as work:
            identity = Path(work) / "identity"
            for key, value in (("name", fields["name"]), ("email", fields["email"]),
                               ("signingKey", signing)):
                output("git", "config", "--file", identity, f"user.{key}", value)
            files[git / f"hm-{name}.gitconfig"] = MARKER + "\n" + identity.read_text()
    install(files)


if __name__ == "__main__":
    os.umask(0o077)
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError):
        raise SystemExit("Provisioning failed. Check 1Password access, public fields and file permissions.") from None

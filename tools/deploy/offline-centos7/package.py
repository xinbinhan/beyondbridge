"""Build a fixed-payload offline archive and an ASCII self-extracting installer."""
import argparse
import base64
import gzip
import hashlib
import io
from pathlib import Path
import tarfile

PROGRAM_SHA = "34796435e729a3f77457684ccd5d4a8b3f3367b51edf4845025e592dee78a339"
NAME = "beyondbridge-relay-centos7-offline-v0.2.12"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--revision", required=True)
    args = parser.parse_args()
    program = args.binary.read_bytes()
    if digest(program) != PROGRAM_SHA:
        raise SystemExit("Program SHA-256 mismatch: refusing to package")
    root = Path(__file__).parent
    files = {name: (root / name).read_text(encoding="utf-8").replace("\r\n", "\n").encode()
             for name in ("install.sh", "uninstall.sh", "README_CN.txt")}
    files["beyondbridge-relay"] = program
    files["SOURCE_INFO.txt"] = (
        "Repository: xinbinhan/beyondbridge\n"
        f"Installer revision: {args.revision}\n"
        "Program release: v0.2.12\n"
        f"Program SHA-256: {PROGRAM_SHA}\n"
        "Program URL: https://github.com/xinbinhan/beyondbridge/releases/download/v0.2.12/ldq-remote-relay-v0.2.12-linux-amd64\n"
    ).encode("ascii")
    files["SHA256SUMS.txt"] = "".join(f"{digest(data)}  {name}\n" for name, data in sorted(files.items())).encode("ascii")
    archive = io.BytesIO()
    with gzip.GzipFile(filename="", fileobj=archive, mode="wb", mtime=0, compresslevel=9) as gz:
        with tarfile.open(fileobj=gz, mode="w", format=tarfile.USTAR_FORMAT) as tar:
            folder = tarfile.TarInfo(NAME)
            folder.type = tarfile.DIRTYPE
            folder.mode = 0o755
            tar.addfile(folder)
            for name, data in sorted(files.items()):
                entry = tarfile.TarInfo(f"{NAME}/{name}")
                entry.size = len(data)
                entry.mode = 0o755 if name.endswith(".sh") or name == "beyondbridge-relay" else 0o644
                tar.addfile(entry, io.BytesIO(data))
    payload = archive.getvalue()
    bootstrap = f'''#!/bin/bash
# Beyond Bridge fixed-version OFFLINE installer. ASCII-only for lrzsz transport.
# Includes P2P signaling + relay. No network download or online update.
set -euo pipefail
PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
umask 077
[[ $(id -u) == 0 ]] || {{ echo "Run as root: sudo bash $0" >&2; exit 1; }}
for cmd in base64 sha256sum tar mktemp awk tail readlink rm; do
  command -v "$cmd" >/dev/null || {{ echo "Missing command: $cmd" >&2; exit 1; }}
done
SELF=$(readlink -f -- "${{BASH_SOURCE[0]}}")
WORK=$(mktemp -d /var/tmp/bb-relay-offline.XXXXXX)
cleanup() {{
  local code=$?
  trap - EXIT
  if [[ "$WORK" == /var/tmp/bb-relay-offline.* && -d "$WORK" && ! -L "$WORK" ]]; then rm -rf -- "$WORK"; fi
  exit "$code"
}}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
LINE=$(awk '/^__BB_OFFLINE_PAYLOAD__$/ {{ print NR + 1; exit }}' "$SELF")
[[ "$LINE" =~ ^[0-9]+$ ]] || {{ echo 'Payload marker missing' >&2; exit 1; }}
tail -n +"$LINE" "$SELF" | base64 -d > "$WORK/payload.tar.gz"
printf '%s\n' '{digest(payload)}  payload.tar.gz' > "$WORK/archive.sha256"
(cd "$WORK" && sha256sum -c archive.sha256)
tar -xzf "$WORK/payload.tar.gz" -C "$WORK"
KIT="$WORK/{NAME}"
(cd "$KIT" && sha256sum -c SHA256SUMS.txt)
case "${{1:-}}" in
  --verify) [[ $# == 1 ]] || exit 2; echo 'Offline package verification passed. No service changes.' ;;
  --uninstall) shift; bash "$KIT/uninstall.sh" "$@" ;;
  *) bash "$KIT/install.sh" "$@" ;;
esac
exit 0
__BB_OFFLINE_PAYLOAD__
'''.encode("ascii")
    standalone = bootstrap + base64.encodebytes(payload)
    assert standalone.isascii()
    args.out.mkdir(parents=True, exist_ok=True)
    outputs = {f"{NAME}.tar.gz": payload, f"{NAME}.tar.gz.b64": base64.encodebytes(payload), f"{NAME}-install.sh": standalone}
    for name, data in outputs.items():
        (args.out / name).write_bytes(data)
        (args.out / f"{name}.sha256").write_text(f"{digest(data)}  {name}\n", encoding="ascii")
        print(f"{name}: {len(data)} bytes, SHA256={digest(data)}")
    # Verify every packaged member and the standalone encoding without extracting to disk.
    assert base64.decodebytes(standalone.split(b"\n__BB_OFFLINE_PAYLOAD__\n", 1)[1]) == payload
    with tarfile.open(fileobj=io.BytesIO(payload), mode="r:gz") as tar:
        for name, data in files.items():
            assert tar.extractfile(f"{NAME}/{name}").read() == data


if __name__ == "__main__":
    main()

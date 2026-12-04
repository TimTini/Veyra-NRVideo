"""Stage and verify a signed Veyra bundle. Run on macOS."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import plistlib
import re
import hashlib
import ssl


def run(*args):
    return subprocess.run(args, text=True, capture_output=True, check=True).stdout


def verify_loads(app):
    minimum = (0, 0)
    for binary in app.rglob("*"):
        if binary.is_symlink() or not binary.is_file():
            continue
        with binary.open("rb") as stream:
            if stream.read(4) not in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
                continue
        commands = run("otool", "-arch", "arm64", "-l", binary)
        for path in re.findall(r"cmd LC_RPATH\s+cmdsize \d+\s+path (.+?) \(offset", commands):
            if path.startswith("/") and not path.startswith(("/System/", "/usr/lib/")):
                run("install_name_tool", "-delete_rpath", path, binary)
        for version in re.findall(r"\bminos\s+([\d.]+)", commands):
            minimum = max(minimum, tuple(map(int, version.split("."))))
        output = run("otool", "-arch", "arm64", "-L", binary)
        for line in output.splitlines()[1:]:
            dependency = line.strip().split(" (compatibility")[0]
            if dependency.startswith(("/System/Library/", "/usr/lib/")):
                continue
            if dependency.startswith("@rpath/"):
                relative = dependency.removeprefix("@rpath/")
                if (app / "Contents/Frameworks" / relative).exists():
                    continue
                if binary.name == Path(relative).name:  # own install name
                    continue
            elif dependency.startswith("@loader_path/"):
                target = (binary.parent / dependency.removeprefix("@loader_path/")).resolve()
                if target.is_relative_to(app) and target.exists():
                    continue
            elif dependency.startswith("@executable_path/"):
                target = (app / "Contents/MacOS" / dependency.removeprefix("@executable_path/")).resolve()
                if target.is_relative_to(app) and target.exists():
                    continue
            raise ValueError(f"{binary.relative_to(app)} requires {dependency}")
    return ".".join(map(str, minimum))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("output_zip", type=Path)
    parser.add_argument("--macdeployqt", type=Path, required=True)
    parser.add_argument("--sign-identity", help="Explicit release identity or '-' for ad hoc; otherwise use the workspace development keychain when present")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    signing_dir = root / "work/local-signing"
    keychain = signing_dir / "Veyra.keychain-db"
    local_dev = args.sign_identity is None and signing_dir.exists()
    if local_dev:
        if not keychain.is_file():
            parser.error("Missing workspace development keychain")
        # The unlock secret must never appear in a CalledProcessError or a log.
        password = (signing_dir / "unlock").read_text().strip()
        unlocked = subprocess.run(["security", "unlock-keychain", "-p", password, keychain], capture_output=True)
        if unlocked.returncode:
            parser.error("Could not unlock the workspace development keychain")
        certificate = run("security", "find-certificate", "-p", "-c", "Veyra Local Development", keychain)
        fingerprint = hashlib.sha1(ssl.PEM_cert_to_DER_cert(certificate)).hexdigest()
    dest = args.output_zip.resolve()
    if dest.exists():
        parser.error("output already exists")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as stage:
        app = Path(stage) / "Veyra.app"
        run("ditto", args.app, app)
        contents = app / "Contents"
        deploy = subprocess.run([args.macdeployqt, app, f"-qmldir={root / 'apps/veyra-macos'}",
                                 f"-qmldir={root / 'qml'}",
                                 f"-executable={contents}/Helpers/veyra-media",
                                 f"-executable={contents}/Helpers/ffmpeg", "-no-strip"],
                                capture_output=True, text=True, check=True)
        # Qt Quick's optional LocalStorage plugin pulls in drivers for database
        # servers. Veyra uses none of those drivers.
        drivers = contents / "PlugIns/sqldrivers"
        if drivers.exists():
            shutil.rmtree(drivers)
        for line in (deploy.stdout + deploy.stderr).splitlines():
            if "ERROR:" in line and not any(lib in line for lib in ("libmimerapi", "libiodbc", "libpq.")):
                raise RuntimeError(line)
        notices = contents / "Resources/licenses"
        notices.mkdir(exist_ok=True)
        for name in ("LICENSE", "THIRD_PARTY_NOTICES.md"):
            shutil.copy2(root / name, notices / name)
        shutil.copytree(root / "licenses/remoteplay", notices / "remoteplay")
        port = root / "work/port"
        shutil.copy2(port / "ffmpeg-patched/COPYING.LGPLv2.1", notices / "FFmpeg-LGPL-2.1.txt")
        shutil.copy2(port / "ffmpeg-patched/LICENSE.md", notices / "FFmpeg-LICENSE.md")
        shutil.copy2(port / "zlib-source/README", notices / "zlib-README")
        dav1d = Path(run("brew", "--prefix", "dav1d").strip())
        shutil.copy2(dav1d / "COPYING", notices / "dav1d-COPYING")
        qt = args.macdeployqt.resolve().parents[1]
        for module in ("qtbase", "qtdeclarative", "qtmultimedia", "qtsvg"):
            for sbom in (qt / "sbom").glob(f"{module}-*.spdx.json"):
                shutil.copy2(sbom, notices / sbom.name)
        minimum = verify_loads(app)
        plist = contents / "Info.plist"
        with plist.open("rb") as stream:
            data = plistlib.load(stream)
        data["LSMinimumSystemVersion"] = minimum
        if local_dev:
            data["CFBundleIdentifier"] = "org.veyra.media.dev"
        with plist.open("wb") as stream:
            plistlib.dump(data, stream)
        run("codesign", "--force", "--deep", "--sign", args.sign_identity or "-", app)
        if local_dev:
            run("codesign", "--force", "--keychain", keychain, "--sign", fingerprint, app)
        run("codesign", "--verify", "--deep", "--strict", app)
        archive = Path(stage) / "archive.zip"
        run("ditto", "-c", "-k", "--keepParent", app, archive)
        # Same filesystem, no overwrite even when another packaging job wins.
        os.link(archive, dest)
        print(dest)


if __name__ == "__main__":
    main()

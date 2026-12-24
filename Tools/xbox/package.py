#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Packs a finished build into an Xbox app package, and optionally the installer zip.

Run it on the Windows PC that built the app. It needs Python 3.8 or later and the Windows SDK:

    python Tools\\xbox\\package.py --build build --rust <folder with slippi_rust_extensions.dll> \\
        --version 0.1.0.1 --zip

The package is signed with a certificate that is made for it and deleted again afterwards.
"""
import argparse
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
UWP = ROOT / "Source/Core/DolphinUWP"
INSTALLER = pathlib.Path(__file__).resolve().parent / "installer"
PUBLISHER = "CN=Dolphin Slippi Xbox Unofficial"
PACKAGE = "DolphinSlippiXbox.msix"
ZIP = "Slippi-for-Xbox-Installer.zip"
REPOSITORY = "https://github.com/chensational/dolphin-uwp"


def find_sdk(kits):
    folders = [p.parent for p in kits.glob("bin/10.*/x64/makeappx.exe")]
    if not folders:
        sys.exit(f"The Windows SDK was not found in {kits}. Use --kits to point to it.")
    return max(folders, key=lambda p: [int(n) for n in p.parent.name.split(".")])


def run(*command):
    result = subprocess.run([str(c) for c in command], capture_output=True, text=True,
                            errors="replace")
    if result.returncode:
        sys.exit(f"{pathlib.Path(str(command[0])).name} failed:\n{result.stdout}{result.stderr}")
    return result.stdout


def collect(layout, args):
    exe = args.build / "Binaries/DolphinUWP.exe"
    if not exe.is_file():
        built = [p for p in args.build.rglob("DolphinUWP.exe") if p.is_file()]
        if not built:
            sys.exit(f"DolphinUWP.exe was not found in {args.build}. Build dolphin-uwp first.")
        exe = max(built, key=lambda p: p.stat().st_mtime)
    rust = args.rust / "slippi_rust_extensions.dll"
    if not rust.is_file():
        sys.exit(f"{rust} was not found. Build Slippi's Rust library first.")
    shutil.copy2(exe, layout / "DolphinUWP.exe")
    shutil.copy2(rust, layout)
    ffmpeg = ROOT / "Externals/FFmpeg-uwp"
    for dll in (ffmpeg / "bin").glob("*.dll"):
        shutil.copy2(dll, layout)
    # Lets the app write crash dumps. It comes with the SDK's debugging tools, which are optional.
    dbgcore = args.kits / "Debuggers/x64/dbgcore.dll"
    if dbgcore.is_file():
        shutil.copy2(dbgcore, layout)
    (layout / "licenses/ffmpeg").mkdir(parents=True)
    shutil.copy2(ffmpeg / "LICENSE.txt", layout / "licenses/ffmpeg")
    shutil.copytree(UWP / "Assets", layout / "Assets")
    shutil.copytree(UWP / "Resources", layout / "resources")
    sys_folder = ROOT / "Data/Sys"
    shutil.copytree(sys_folder, layout / "Sys",
                    ignore=lambda folder, _: ["Themes"] if pathlib.Path(folder) == sys_folder else [])
    for language in (args.build / "Source/Core/DolphinUWP/Languages").rglob("*.mo"):
        target = layout / "Languages" / language.parent.name
        target.mkdir(parents=True, exist_ok=True)
        shutil.copy2(language, target)


def write_manifest(layout, version):
    """Gives the app its own name, so it installs beside the normal Dolphin app."""
    text = (UWP / "Package.appxmanifest").read_text("utf-8")

    def change(pattern, new):
        nonlocal text
        text, count = re.subn(pattern, lambda _: new, text)
        if not count:
            sys.exit(f"Package.appxmanifest has changed: nothing matches {pattern}")

    change(r'Name="DolphinEmulator\.DolphinUWP"\s+Publisher="[^"]*"\s+Version="[^"]*"',
           f'Name="Unofficial.DolphinSlippiXbox"\n    Publisher="{PUBLISHER}"\n'
           f'    Version="{version}"\n    ProcessorArchitecture="x64"')
    change(r'PhoneProductId="[^"]*"', 'PhoneProductId="6afd83e2-8b3b-4032-b819-193edeea9751"')
    change(r"<DisplayName>Dolphin</DisplayName>",
           "<DisplayName>Dolphin Slippi (unofficial)</DisplayName>")
    change(r"<PublisherDisplayName>[^<]*<", "<PublisherDisplayName>Unofficial test build<")
    change(r'\bDisplayName="Dolphin"', 'DisplayName="Dolphin Slippi (unofficial)"')
    change(r'ShortName="Dolphin"', 'ShortName="Dolphin Slippi"')
    change(r"\$targetnametoken\$\.exe", "DolphinUWP.exe")
    change(r'Name="dolphin">', 'Name="dolphin-slippi">')
    change(r"  </Dependencies>",
           '    <PackageDependency Name="Microsoft.VCLibs.140.00" MinVersion="14.0.33519.0" '
           'Publisher="CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, '
           'C=US" />\n  </Dependencies>')
    (layout / "AppxManifest.xml").write_text(text, "utf-8")


def write_resources(sdk, layout, work):
    """Indexes only the tile images. The app opens everything else by its path."""
    source, config = work / "pri", work / "priconfig.xml"
    source.mkdir()
    shutil.copytree(layout / "Assets", source / "Assets")
    shutil.copy2(layout / "AppxManifest.xml", source)
    run(sdk / "makepri.exe", "createconfig", "/cf", config, "/dq", "en-US", "/o")
    text = re.sub(r"<packaging>.*?</packaging>", "", config.read_text("utf-8-sig"), flags=re.S)
    config.write_text(text, "utf-8")
    run(sdk / "makepri.exe", "new", "/pr", source, "/cf", config, "/mn",
        source / "AppxManifest.xml", "/of", layout / "resources.pri", "/o")


def sign(sdk, package):
    powershell = ("powershell.exe", "-NoProfile", "-Command")
    thumbprint = run(*powershell, "(New-SelfSignedCertificate -Type Custom -KeyUsage DigitalSignature "
                     f"-Subject '{PUBLISHER}' -CertStoreLocation Cert:\\CurrentUser\\My "
                     "-NotAfter (Get-Date).AddYears(5) -TextExtension "
                     "'2.5.29.37={text}1.3.6.1.5.5.7.3.3','2.5.29.19={text}').Thumbprint").strip()
    if not re.fullmatch(r"[0-9A-Fa-f]{40}", thumbprint):
        sys.exit("A signing certificate could not be made.")
    try:
        run(sdk / "signtool.exe", "sign", "/fd", "SHA256", "/sha1", thumbprint, package)
    finally:
        run(*powershell, f"Remove-Item Cert:\\CurrentUser\\My\\{thumbprint} -DeleteKey")


def write_zip(package, target, version):
    top = "Slippi for Xbox Installer/"
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
        def add(name, data, mode=0o644):
            info = zipfile.ZipInfo(top + name, (2026, 1, 1, 0, 0, 0))
            info.create_system = 3  # so that a Mac keeps the permission to run the installer
            info.external_attr = (0o100000 | mode) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            archive.writestr(info, data)

        def text(path, newline):
            lines = path.read_bytes().replace(b"\r\n", b"\n")
            return lines.replace(b"\n", newline)

        add("Install on Mac.command", text(INSTALLER / "Install on Mac.command", b"\n"), 0o755)
        add("Install on Windows.bat", text(INSTALLER / "Install on Windows.bat", b"\r\n"))
        add("Read me first.txt", text(INSTALLER / "Read me first.txt", b"\r\n"))
        add("files/install.ps1", text(INSTALLER / "files/install.ps1", b"\r\n"))
        add("files/" + PACKAGE, package.read_bytes())
        add("files/licence/COPYING.txt", text(ROOT / "COPYING", b"\r\n"))
        for path in sorted((ROOT / "LICENSES").glob("*.txt")):
            add("files/licence/" + path.name, text(path, b"\r\n"))
        add("files/licence/Source code.txt",
            f"The source code of version {version} is at\r\n{REPOSITORY}/tree/v{version}\r\n".encode())


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--build", type=pathlib.Path, default=ROOT / "build",
                        help="CMake build folder (default: build)")
    parser.add_argument("--rust", type=pathlib.Path,
                        default=ROOT / "Externals/SlippiRustExtensions/target/x86_64-uwp-windows-msvc/release",
                        help="folder with slippi_rust_extensions.dll")
    parser.add_argument("--version", default="0.1.0.0", help="four numbers; raise it for every release")
    parser.add_argument("--out", type=pathlib.Path, default=pathlib.Path("."), help="output folder")
    parser.add_argument("--kits", type=pathlib.Path,
                        default=pathlib.Path(r"C:\Program Files (x86)\Windows Kits\10"),
                        help="Windows Kits folder")
    parser.add_argument("--zip", action="store_true", help="also make the installer zip")
    parser.add_argument("--package", type=pathlib.Path,
                        help="use this finished package and only make the installer zip")
    args = parser.parse_args()
    if not re.fullmatch(r"\d+\.\d+\.\d+\.\d+", args.version):
        parser.error("--version needs four numbers, such as 0.1.0.1")
    args.out.mkdir(parents=True, exist_ok=True)
    package = args.package or args.out / PACKAGE
    if not args.package:
        sdk = find_sdk(args.kits)
        with tempfile.TemporaryDirectory() as temp:
            work = pathlib.Path(temp)
            layout = work / "app"
            layout.mkdir()
            collect(layout, args)
            write_manifest(layout, args.version)
            write_resources(sdk, layout, work)
            run(sdk / "makeappx.exe", "pack", "/d", layout, "/p", package, "/o")
        sign(sdk, package)
        print(f"Made {package}")
    if args.zip or args.package:
        write_zip(package, args.out / ZIP, args.version)
        print(f"Made {args.out / ZIP}")


if __name__ == "__main__":
    main()

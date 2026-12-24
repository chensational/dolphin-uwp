# Building Slippi for Xbox

You need a Windows PC. Most people don't need this: see the [readme](Readme.md) for the installer.

## What the tested build used

Other versions may work.

- Visual Studio 2026 Build Tools with C++, CMake and Ninja
- Windows SDK 10.0.26100.0
- Rust 1.88.0 with the `rust-src` component
- Python 3.8 or later, for the packaging script
- Boost 1.88 and RapidJSON headers. CMake must be able to find them as packages that define the
  `Boost::headers` and `RapidJSON` targets.

Get the submodules first:

```bat
git submodule update --init --recursive
```

## 1. Slippi's Rust library

Run this in a normal **desktop** x64 developer prompt (`vcvarsall.bat x64 10.0.26100.0`). The build
fails in a `store` prompt, because Rust's build scripts run on your PC.

```bat
set RUSTC_BOOTSTRAP=1
cd Externals\SlippiRustExtensions
cargo +1.88.0 build --release -Z build-std=std,panic_abort --target x86_64-uwp-windows-msvc -p slippi_rust_extensions --no-default-features --features mainline
```

## 2. Dolphin

Run this from the top folder in a new **store** prompt (`vcvarsall.bat x64 store 10.0.26100.0`).
Replace `C:/deps` with the folder that holds Boost and RapidJSON, and `C:/src/slippi-xbox` with the
full path of this repository.

```bat
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_SYSTEM_NAME=WindowsStore -DCMAKE_SYSTEM_VERSION=10.0 -DCMAKE_SYSTEM_PROCESSOR=AMD64 ^
  -DCMAKE_PREFIX_PATH=C:/deps -DCMAKE_FIND_ROOT_PATH=C:/deps ^
  -DSLIPPI_RUST_UWP_DIR=C:/src/slippi-xbox/Externals/SlippiRustExtensions/target/x86_64-uwp-windows-msvc/release ^
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DUSE_SYSTEM_LIBS=OFF
ninja -C build dolphin-uwp
```

## 3. The app package

```bat
python Tools\xbox\package.py --version 0.1.0.1 --zip
```

This makes `DolphinSlippiXbox.msix` and `Slippi-for-Xbox-Installer.zip` in the current folder. Add
`--build` or `--rust` if your build folders are somewhere else, and raise the version for every
release. The script makes a certificate to sign the package and deletes it again afterwards.

The installer is in [Tools/xbox/installer](Tools/xbox/installer). When it runs from a copy of this
repository, it downloads the latest release unless you put your `DolphinSlippiXbox.msix` in its
`files` folder.

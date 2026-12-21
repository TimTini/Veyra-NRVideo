#!/bin/bash
set -euo pipefail
if [[ $(uname -s) != Darwin || $(uname -m) != arm64 || $# -ne 1 ]]; then
    echo "Usage on an Apple Silicon Mac: bash scripts/macos/build.sh /path/to/FFmpeg-9.0.1-slices256-dav1d-zlib-source.zip" >&2
    exit 2
fi
repo=$(cd "$(dirname "$0")/../.." && pwd)
archive=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
expected=49db22049f072bd5448faa664aa736074dccfe6e72b4a933f673d8ae954b0bb6
[[ $(shasum -a 256 "$archive" | cut -d' ' -f1) == "$expected" ]] || { echo "Unexpected FFmpeg source archive" >&2; exit 1; }
brew_prefix=$(brew --prefix)
root="$repo/work/port"
mkdir -p "$root/tmp"
cd "$root"
export TMPDIR="$root/tmp" UV_CACHE_DIR="$root/uv-cache" XDG_CACHE_HOME="$root/cache"
export PATH="$root/tools/bin:$brew_prefix/bin:$PATH"
export CMAKE_POLICY_VERSION_MINIMUM=3.5
[[ -x tools/bin/python ]] || uv venv --python "$(brew --prefix python@3.14)/bin/python3.14" tools
uv pip install --python tools/bin/python aqtinstall==3.3.0 cmake==4.4.5 ninja pkgconf==3.0.7.post0 protobuf==7.36.2 protoc-wheel-0==30.2
qt="$root/qt/6.8.3/macos"
[[ -x "$qt/bin/macdeployqt" ]] || aqt install-qt mac desktop 6.8.3 clang_64 -m qtmultimedia qtshadertools -O "$root/qt"
[[ -x "$qt/bin/qsb" ]] || aqt install-qt mac desktop 6.8.3 clang_64 -m qtshadertools --archives qtshadertools -O "$root/qt"
export PKG_CONFIG_PATH="$root/rp-deps/lib/pkgconfig:$root/ffmpeg/lib/pkgconfig:$root/zlib/lib/pkgconfig:$(brew --prefix opus)/lib/pkgconfig:$(brew --prefix dav1d)/lib/pkgconfig:$(brew --prefix openssl@3)/lib/pkgconfig"
if [[ ! -x ffmpeg/bin/ffmpeg ]]; then
    unzip -qo "$archive" 'zlib-source/*' 'ffmpeg-patched/*'
    (cd zlib-source && sh configure --static --prefix="$root/zlib" && make -j2 && make install)
    (cd ffmpeg-patched && chmod +x configure ffbuild/*.sh && cc ffbuild/bin2c.c -o "$root/tools/bin/bin2c" &&
        sh configure --prefix="$root/ffmpeg" --disable-debug --disable-doc --disable-ffplay --disable-autodetect \
            --enable-libdav1d --enable-zlib --enable-videotoolbox --enable-audiotoolbox --enable-avfoundation &&
        make -j2 && make install)
fi
export PATH="$root/ffmpeg/bin:$PATH"
checkout() {
    local path=$1 url=$2 revision=$3
    if [[ ! -d $path/.git ]]; then
        git init -q "$path"
        git -C "$path" fetch --depth=1 "$url" "$revision"
        git -C "$path" checkout --quiet FETCH_HEAD
    fi
    [[ $(git -C "$path" rev-parse HEAD) == "$revision" ]]
}
dependency() {
    local name=$1 url=$2 revision=$3 sub=$4
    shift 4
    checkout "$name-src" "$url" "$revision"
    cmake -S "$name-src/$sub" -B "$name-build" -G Ninja -DCMAKE_INSTALL_PREFIX="$root/rp-deps" \
        -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON "$@"
    cmake --build "$name-build" -j2
    cmake --install "$name-build"
}
dependency mini https://github.com/miniupnp/miniupnp.git bf4215a7574f88aa55859db9db00e3ae58cf42d6 miniupnpc
dependency json https://github.com/json-c/json-c.git 41a55cfcedb54d9c1874f2f0eb07b504091d7e37 .
dependency event https://github.com/libevent/libevent.git 5df3037d10556bfcb675bc73e516978b75fc7bc7 . \
    -DEVENT__DISABLE_OPENSSL=ON -DEVENT__DISABLE_TESTS=ON -DEVENT__DISABLE_SAMPLES=ON -DEVENT__DISABLE_BENCHMARK=ON
dependency sdl https://github.com/libsdl-org/SDL.git 147a8ee32dbf9ac02f3794964490687b6bbda1bc . \
    -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST_LIBRARY=OFF -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF
checkout chiaki-verify https://github.com/streetpea/chiaki-ng.git 0e16950165f06e5c3291537c2eeba6e852be7120
git -C chiaki-verify submodule update --init --recursive --depth=1 --jobs=2
if [[ ! -d chiaki-stage ]]; then
    cp -R chiaki-verify chiaki-stage
    for patch in "$repo"/scripts/remoteplay/patches/*.patch; do git -C chiaki-stage apply "$patch"; done
fi
mkdir -p "$root/openssl-headers"
ln -sfn "$(brew --prefix openssl@3)/include/openssl" "$root/openssl-headers/openssl"
export VEYRA_OPENSSL_HEADERS="$root/openssl-headers"
printf '%s\n' 'include_directories(BEFORE "$ENV{VEYRA_OPENSSL_HEADERS}")' > "$root/openssl-headers.cmake"
cmake -S "$repo" -B "$repo/work/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PROJECT_INCLUDE="$root/openssl-headers.cmake" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-$(sw_vers -productVersion | cut -d. -f1,2)}" \
    -DCMAKE_PREFIX_PATH="$qt;$root/rp-deps;$(brew --prefix opus);$(brew --prefix openssl@3)" \
    -DFFMPEG_TOOL="$root/ffmpeg/bin/ffmpeg" -DVEYRA_RP_CHIAKI_SOURCE_DIR="$root/chiaki-stage" \
    -DVEYRA_RP_CHIAKI_VERIFY_DIR="$root/chiaki-verify" -DPYTHON_EXECUTABLE="$root/tools/bin/python" \
    -DPython3_EXECUTABLE="$root/tools/bin/python" -DCURL_USE_OPENSSL=ON -DCURL_USE_LIBPSL=OFF
cmake --build "$repo/work/build" -j2 --target Veyra veyra-game-sample-test veyra-remote-core-test \
    veyra-game-clock-test veyra-export-timeline veyra-playback-probe veyra-mac-controller-test
ctest --test-dir "$repo/work/build" --output-on-failure --timeout 300

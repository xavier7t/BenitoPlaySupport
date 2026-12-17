#!/usr/bin/env bash
# Builds the native media libraries as dynamic .xcframeworks for iOS (device + Apple silicon simulator):
#
#   FFmpeg.xcframework  libavformat, libavcodec, libavutil, libswresample, libswscale (LGPL build),
#                       with dav1d for AV1 on devices without an AV1 hardware decoder
#   Libass.xcframework  libass + HarfBuzz + FriBidi + FreeType (subtitle rendering)
#   SMB2.xcframework    libsmb2 (SMB2/3 client)
#
# Output: Packages/BenitoPlayKit/Frameworks/*.xcframework (git-ignored; rebuild after a clone).
# Requirements: Xcode, and `brew install cmake meson ninja pkg-config`.
#
# Usage: Vendor/build.sh [ffmpeg|libass|smb2|all]   (default: all)
# Env:   SKIP_VERIFY=1  skip SHA-256 checks (only when upgrading a pinned version)
#        JOBS=N         parallel jobs (default: CPU count)
#
# The frameworks are dynamic on purpose: LGPL-2.1 lets users relink, and these scripts
# plus the pinned sources are what anyone needs to rebuild them.
set -euo pipefail

VENDOR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$VENDOR")"
# shellcheck source=versions.sh
source "$VENDOR/versions.sh"

SOURCES="$VENDOR/sources"
WORK="$VENDOR/build"
OUT="$ROOT/Packages/BenitoPlayKit/Frameworks"
JOBS="${JOBS:-$(sysctl -n hw.ncpu)}"
PLATFORMS=(ios sim)

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

for tool in cmake meson ninja pkg-config xcrun; do
    command -v "$tool" >/dev/null || die "$tool not found (brew install cmake meson ninja pkg-config)"
done

# --- platform helpers -------------------------------------------------------

sdk_name() { [[ $1 == ios ]] && echo iphoneos || echo iphonesimulator; }
sdk_path() { xcrun -sdk "$(sdk_name "$1")" --show-sdk-path; }
triple()   { [[ $1 == ios ]] && echo "arm64-apple-ios${IOS_MIN}" || echo "arm64-apple-ios${IOS_MIN}-simulator"; }
prefix()   { echo "$WORK/prefix/$1"; }
cflags()   { echo "-target $(triple "$1") -isysroot $(sdk_path "$1") -O2 -fPIC"; }

# --- sources ----------------------------------------------------------------

fetch() { # NAME (upper-case key in versions.sh)
    local url_var="$1_URL" sha_var="$1_SHA256" ver_var="$1_VERSION"
    local url="${!url_var}" sha="${!sha_var}" ver="${!ver_var}"
    local lower; lower="$(tr '[:upper:]' '[:lower:]' <<<"$1")"
    local ext="${url##*.tar.}"
    local archive="$SOURCES/${lower}-${ver}.tar.${ext}"
    mkdir -p "$SOURCES" "$WORK/src"
    if [[ ! -f $archive ]]; then
        log "Downloading $lower $ver"
        curl -fL --retry 3 -o "$archive.part" "$url"
        mv "$archive.part" "$archive"
    fi
    local actual; actual="$(shasum -a 256 "$archive" | cut -d' ' -f1)"
    if [[ ${SKIP_VERIFY:-0} == 1 ]]; then
        log "$lower checksum (not verified): $actual"
    elif [[ $actual != "$sha" ]]; then
        die "$lower checksum mismatch: expected $sha, got $actual"
    fi
    SRC_DIR="$WORK/src/${lower}-${ver}"
    if [[ ! -d $SRC_DIR ]]; then
        tar -xf "$archive" -C "$WORK/src"
    fi
}

# --- meson cross files ------------------------------------------------------

meson_cross_file() { # platform -> path
    local p=$1 file="$WORK/cross-$1.ini" sdk
    sdk="$(sdk_name "$p")"
    local subsystem; [[ $p == ios ]] && subsystem=ios || subsystem=ios-simulator
    local args; args="'-target', '$(triple "$p")', '-isysroot', '$(sdk_path "$p")'"
    cat >"$file" <<EOF
[binaries]
c = ['xcrun', '-sdk', '$sdk', 'clang']
cpp = ['xcrun', '-sdk', '$sdk', 'clang++']
objc = ['xcrun', '-sdk', '$sdk', 'clang']
ar = ['xcrun', '-sdk', '$sdk', 'ar']
strip = ['xcrun', '-sdk', '$sdk', 'strip']
pkg-config = 'pkg-config'

[built-in options]
c_args = [$args, '-fPIC']
cpp_args = [$args, '-fPIC']
objc_args = [$args, '-fPIC']
c_link_args = [$args]
cpp_link_args = [$args]
objc_link_args = [$args]

[properties]
needs_exe_wrapper = true

[host_machine]
system = 'darwin'
subsystem = '$subsystem'
kernel = 'xnu'
cpu_family = 'aarch64'
cpu = 'arm64'
endian = 'little'
EOF
    echo "$file"
}

meson_build() { # platform srcdir name [meson options...]
    local p=$1 src=$2 name=$3; shift 3
    local bdir="$WORK/meson/$p/$name"
    rm -rf "$bdir"
    PKG_CONFIG_LIBDIR="$(prefix "$p")/lib/pkgconfig" PKG_CONFIG_PATH="" \
        meson setup "$bdir" "$src" \
        --cross-file "$(meson_cross_file "$p")" \
        --prefix "$(prefix "$p")" --libdir lib \
        --buildtype release --default-library static -Db_ndebug=true \
        --wrap-mode nodownload \
        "$@" >"$WORK/logs/$name-$p-setup.log" 2>&1 \
        || die "meson setup $name ($p) failed, see $WORK/logs/$name-$p-setup.log"
    ninja -C "$bdir" -j "$JOBS" install >"$WORK/logs/$name-$p-build.log" 2>&1 \
        || die "build $name ($p) failed, see $WORK/logs/$name-$p-build.log"
}

# --- libraries --------------------------------------------------------------

build_dav1d() { # platform
    local p=$1
    fetch DAV1D
    log "dav1d $DAV1D_VERSION ($p)"
    meson_build "$p" "$SRC_DIR" dav1d \
        -Denable_tools=false -Denable_tests=false -Denable_examples=false -Denable_docs=false \
        -Dlogging=false
}

build_ffmpeg() { # platform
    local p=$1 sdk; sdk="$(sdk_name "$p")"
    build_dav1d "$p"
    fetch FFMPEG
    local bdir="$WORK/ffmpeg/$p"
    rm -rf "$bdir"; mkdir -p "$bdir"
    log "FFmpeg $FFMPEG_VERSION ($p)"
    (
        cd "$bdir"
        PKG_CONFIG_LIBDIR="$(prefix "$p")/lib/pkgconfig" PKG_CONFIG_PATH="" \
        "$SRC_DIR/configure" \
            --prefix="$(prefix "$p")" \
            --enable-cross-compile --target-os=darwin --arch=aarch64 \
            --cc="xcrun -sdk $sdk clang" --cxx="xcrun -sdk $sdk clang++" \
            --ar="xcrun -sdk $sdk ar" --ranlib="xcrun -sdk $sdk ranlib" --strip="xcrun -sdk $sdk strip" \
            --sysroot="$(sdk_path "$p")" \
            --extra-cflags="$(cflags "$p")" --extra-ldflags="$(cflags "$p")" \
            --enable-static --disable-shared --enable-pic \
            --disable-programs --disable-doc --disable-debug \
            --disable-avdevice --disable-avfilter \
            --disable-encoders --disable-muxers --disable-devices --enable-muxer=mp4,mov,matroska \
            --disable-network --disable-protocols --enable-protocol=file \
            --disable-autodetect \
            --enable-pthreads --enable-videotoolbox --enable-audiotoolbox \
            --enable-zlib --enable-bzlib --enable-iconv \
            --enable-libdav1d --pkg-config=pkg-config --pkg-config-flags=--static \
            >"$WORK/logs/ffmpeg-$p-configure.log" 2>&1 \
            || die "FFmpeg configure ($p) failed, see $WORK/logs/ffmpeg-$p-configure.log (and $bdir/ffbuild/config.log)"
        # Refuse to ship a GPL or non-free build by accident.
        grep -q '^#define CONFIG_GPL 0' config.h || die "FFmpeg was configured with GPL components"
        grep -q '^#define CONFIG_NONFREE 0' config.h || die "FFmpeg was configured with non-free components"
        make -j "$JOBS" install >"$WORK/logs/ffmpeg-$p-build.log" 2>&1 \
            || die "FFmpeg build ($p) failed, see $WORK/logs/ffmpeg-$p-build.log"
    )
}

build_libass() { # platform
    local p=$1
    fetch FREETYPE
    log "FreeType $FREETYPE_VERSION ($p)"
    meson_build "$p" "$SRC_DIR" freetype \
        -Dbrotli=disabled -Dbzip2=disabled -Dharfbuzz=disabled -Dpng=disabled -Dzlib=disabled -Dhvf=disabled \
        -Dtests=disabled

    fetch FRIBIDI
    log "FriBidi $FRIBIDI_VERSION ($p)"
    meson_build "$p" "$SRC_DIR" fribidi -Ddocs=false -Dbin=false -Dtests=false

    fetch HARFBUZZ
    log "HarfBuzz $HARFBUZZ_VERSION ($p)"
    meson_build "$p" "$SRC_DIR" harfbuzz \
        -Dglib=disabled -Dgobject=disabled -Dcairo=disabled -Dchafa=disabled -Dpng=disabled \
        -Dzlib=disabled -Dicu=disabled -Dfreetype=disabled -Dcoretext=disabled \
        -Draster=disabled -Dvector=disabled -Dgpu=disabled -Dgpu_demo=disabled -Dsubset=disabled \
        -Dtests=disabled -Dintrospection=disabled -Ddocs=disabled -Dutilities=disabled \
        -Dbenchmark=disabled

    fetch LIBASS
    log "libass $LIBASS_VERSION ($p)"
    meson_build "$p" "$SRC_DIR" libass \
        -Dfontconfig=disabled -Ddirectwrite=disabled -Dcoretext=enabled -Dasm=disabled \
        -Dlibunibreak=disabled -Dtest=disabled -Dcompare=disabled -Dprofile=disabled \
        -Dfuzz=disabled -Dcheckasm=disabled
}

build_smb2() { # platform
    local p=$1
    fetch LIBSMB2
    log "libsmb2 $LIBSMB2_VERSION ($p)"
    local bdir="$WORK/cmake/$p/libsmb2"
    rm -rf "$bdir"
    local sysroot; [[ $p == ios ]] && sysroot=iphoneos || sysroot=iphonesimulator
    cmake -S "$SRC_DIR" -B "$bdir" -G Ninja \
        -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$sysroot" \
        -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET="$IOS_MIN" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$(prefix "$p")" \
        -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DBUILD_SHARED_LIBS=OFF -DENABLE_EXAMPLES=OFF \
        -DCMAKE_DISABLE_FIND_PACKAGE_GSSAPI=ON \
        >"$WORK/logs/libsmb2-$p-setup.log" 2>&1 \
        || die "libsmb2 cmake ($p) failed, see $WORK/logs/libsmb2-$p-setup.log"
    ninja -C "$bdir" -j "$JOBS" install >"$WORK/logs/libsmb2-$p-build.log" 2>&1 \
        || die "libsmb2 build ($p) failed, see $WORK/logs/libsmb2-$p-build.log"
}

# --- frameworks -------------------------------------------------------------

framework_info_plist() { # name platform
    local supported; [[ $2 == ios ]] && supported=iPhoneOS || supported=iPhoneSimulator
    cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>en</string>
	<key>CFBundleExecutable</key><string>$1</string>
	<key>CFBundleIdentifier</key><string>com.arcavance.benitoplay.vendor.$(tr '[:upper:]' '[:lower:]' <<<"$1")</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>$1</string>
	<key>CFBundlePackageType</key><string>FMWK</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>CFBundleSupportedPlatforms</key><array><string>$supported</string></array>
	<key>MinimumOSVersion</key><string>$IOS_MIN</string>
</dict>
</plist>
EOF
}

# make_framework NAME PLATFORM "static libs" "link flags" [UMBRELLA]
# Headers must already be in $WORK/headers/NAME, including the umbrella header (default NAME.h).
make_framework() {
    local name=$1 p=$2 libs=$3 ldflags=$4 umbrella=${5:-$1.h}
    local fw="$WORK/frameworks/$p/$name.framework"
    rm -rf "$fw"; mkdir -p "$fw/Headers" "$fw/Modules"
    # shellcheck disable=SC2086
    xcrun -sdk "$(sdk_name "$p")" clang -dynamiclib $(cflags "$p") \
        -Wl,-all_load $libs $ldflags \
        -install_name "@rpath/$name.framework/$name" \
        -compatibility_version 1 -current_version 1 \
        -Wl,-dead_strip -o "$fw/$name"
    xcrun strip -x "$fw/$name"
    cp -R "$WORK/headers/$name/." "$fw/Headers/"
    # One module, no per-header submodules: some library headers (libsmb2) only compile
    # after the headers the umbrella includes before them.
    cat >"$fw/Modules/module.modulemap" <<EOF
framework module $name [system] {
    umbrella header "$umbrella"
    export *
}
EOF
    framework_info_plist "$name" "$p" >"$fw/Info.plist"
    # FFmpeg and libass call stat(), which needs a declared reason.
    if [[ $name != SMB2 ]]; then cp "$VENDOR/PrivacyInfo.xcprivacy" "$fw/"; fi
}

make_xcframework() { # NAME
    local name=$1 args=()
    for p in "${PLATFORMS[@]}"; do args+=(-framework "$WORK/frameworks/$p/$name.framework"); done
    rm -rf "$OUT/$name.xcframework"; mkdir -p "$OUT"
    xcodebuild -create-xcframework "${args[@]}" -output "$OUT/$name.xcframework" >/dev/null
    log "Wrote $OUT/$name.xcframework"
}

package_ffmpeg() {
    local h="$WORK/headers/FFmpeg" inc; inc="$(prefix ios)/include"
    rm -rf "$h"; mkdir -p "$h"
    for lib in libavformat libavcodec libavutil libswresample libswscale; do cp -R "$inc/$lib" "$h/"; done
    # Headers for other platforms' hardware APIs cannot compile on iOS.
    find "$h" \( -name '*d3d1*' -o -name '*d3d12*' -o -name '*dxva*' -o -name '*vulkan*' -o -name '*qsv*' \
        -o -name '*vdpau*' -o -name '*vaapi*' -o -name '*cuda*' -o -name '*opencl*' -o -name '*drm*' \
        -o -name '*mediacodec*' -o -name '*jni*' -o -name '*amf*' \) -delete
    # FFmpeg includes its own headers as "libavutil/x.h"; inside a framework they must be <FFmpeg/libavutil/x.h>.
    find "$h" -name '*.h' -exec sed -i '' -E \
        's@#include "(lib(avformat|avcodec|avutil|swresample|swscale)/[^"]+)"@#include <FFmpeg/\1>@' {} +
    cat >"$h/FFmpeg.h" <<'EOF'
// Umbrella header for the BenitoPlay FFmpeg framework (LGPL build).
#include <FFmpeg/libavformat/avformat.h>
#include <FFmpeg/libavformat/avio.h>
#include <FFmpeg/libavcodec/avcodec.h>
#include <FFmpeg/libavcodec/videotoolbox.h>
#include <FFmpeg/libavutil/avutil.h>
#include <FFmpeg/libavutil/channel_layout.h>
#include <FFmpeg/libavutil/display.h>
#include <FFmpeg/libavutil/hwcontext.h>
#include <FFmpeg/libavutil/hwcontext_videotoolbox.h>
#include <FFmpeg/libavutil/imgutils.h>
#include <FFmpeg/libavutil/mastering_display_metadata.h>
#include <FFmpeg/libavutil/opt.h>
#include <FFmpeg/libavutil/pixdesc.h>
#include <FFmpeg/libavutil/samplefmt.h>
#include <FFmpeg/libswresample/swresample.h>
#include <FFmpeg/libswscale/swscale.h>
EOF
    for p in "${PLATFORMS[@]}"; do
        local l; l="$(prefix "$p")/lib"
        make_framework FFmpeg "$p" \
            "$l/libavformat.a $l/libavcodec.a $l/libswresample.a $l/libswscale.a $l/libavutil.a $l/libdav1d.a" \
            "-framework VideoToolbox -framework AudioToolbox -framework CoreMedia -framework CoreVideo -framework CoreFoundation -framework CoreGraphics -framework Foundation -lz -lbz2 -liconv"
    done
    make_xcframework FFmpeg
}

package_libass() {
    local h="$WORK/headers/Libass" inc; inc="$(prefix ios)/include"
    rm -rf "$h"; mkdir -p "$h"
    cp "$inc/ass/ass.h" "$inc/ass/ass_types.h" "$h/"
    printf '// Umbrella header for the BenitoPlay libass framework.\n#include <Libass/ass.h>\n' >"$h/Libass.h"
    for p in "${PLATFORMS[@]}"; do
        local l; l="$(prefix "$p")/lib"
        make_framework Libass "$p" \
            "$l/libass.a $l/libharfbuzz.a $l/libfribidi.a $l/libfreetype.a" \
            "-framework CoreText -framework CoreGraphics -framework CoreFoundation -lc++ -liconv"
    done
    make_xcframework Libass
}

package_smb2() {
    local h="$WORK/headers/SMB2" inc; inc="$(prefix ios)/include"
    rm -rf "$h"; mkdir -p "$h"
    cp "$inc"/smb2/*.h "$h/"
    find "$h" -name '*.h' -exec sed -i '' -E 's@#include <smb2/([^>]+)>@#include <SMB2/\1>@' {} +
    # Not SMB2.h or LibSMB2.h: the file system is case-insensitive and libsmb2 ships smb2.h and libsmb2.h.
    cat >"$h/BPSMB2Umbrella.h" <<'EOF'
// Umbrella header for the BenitoPlay libsmb2 framework.
#include <stdint.h>
#include <time.h>
#include <poll.h>
#include <SMB2/smb2-errors.h>
#include <SMB2/smb2.h>
#include <SMB2/libsmb2.h>
#include <SMB2/libsmb2-raw.h>
#include <SMB2/libsmb2-dcerpc.h>
#include <SMB2/libsmb2-dcerpc-srvsvc.h>
EOF
    for p in "${PLATFORMS[@]}"; do
        make_framework SMB2 "$p" "$(prefix "$p")/lib/libsmb2.a" "-framework CoreFoundation" BPSMB2Umbrella.h
    done
    make_xcframework SMB2
}

# --- main -------------------------------------------------------------------

mkdir -p "$WORK/logs"
what="${1:-all}"
case "$what" in ffmpeg|libass|smb2|all) ;; *) die "unknown target '$what' (ffmpeg|libass|smb2|all)" ;; esac
if [[ $what == ffmpeg || $what == all ]]; then
    for p in "${PLATFORMS[@]}"; do build_ffmpeg "$p"; done
    package_ffmpeg
fi
if [[ $what == libass || $what == all ]]; then
    for p in "${PLATFORMS[@]}"; do build_libass "$p"; done
    package_libass
fi
if [[ $what == smb2 || $what == all ]]; then
    for p in "${PLATFORMS[@]}"; do build_smb2 "$p"; done
    package_smb2
fi
log "Done"

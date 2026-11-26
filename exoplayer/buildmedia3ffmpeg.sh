#!/bin/bash
#
# Build the AndroidX Media3 FFmpeg audio decoder AAR for SageTV MiniClient.
#
# This is the Media3 successor to buildffmpegext.sh, which built the ExoPlayer 2.x
# extension-ffmpeg AAR. Two reasons it had to be replaced:
#
#   1. Media3 renamed and repackaged the module (androidx.media3.decoder.ffmpeg), and
#      Google does not publish it to Maven -- androidx/media's own README says so, and
#      androidx/media3/media3-decoder-ffmpeg is a 404 on Google Maven. It must be built
#      from source.
#   2. The previously shipped libs/extension-ffmpeg-2.18.0.aar has 4 KB-aligned native
#      libraries (ELF PT_LOAD p_align 0x1000) and therefore fails to load on Android 15+
#      devices with 16 KB pages. NDK r27+ aligns to 16 KB by default; the explicit
#      linker flag below is belt-and-braces.
#
# Everything installs under ${HOME}/sagetv-media3-ffmpeg so no sudo and no system
# packages are required. Needs: git, make, gcc, g++, cmake, ninja, curl, python3.
#
# Usage: ./buildmedia3ffmpeg.sh [tools|media3|ffmpeg|buildffmpeg|buildaar|verify|deploy|all]

set -euo pipefail

if [ $# -lt 1 ]; then
    echo "Action required: $0 [tools|media3|ffmpeg|buildffmpeg|buildaar|verify|deploy|all]"
    exit 1
fi
ACTION="$1"

#------------------------------------------------------- Configuration -----------------------------------------------------#

MEDIA3_VERSION="1.11.1"
FFMPEG_BRANCH="release/6.0"     # version androidx/media currently recommends
NDK_VERSION="r27c"
ANDROID_ABI=21                  # native min API; must not exceed the app's minSdk
HOST_PLATFORM="linux-x86_64"

# Byte-identical to the ENABLED_DECODERS list in buildffmpegext.sh. dca, mlp and truehd
# are beyond Media3's documented default set and are the whole reason SageTV needs this
# module: AndroidMiniClientOptions reports these to the SageTV server via
# FfmpegLibrary.supportsFormat(), so dropping one silently changes what the server sends.
ENABLED_DECODERS=(vorbis opus flac alac pcm_mulaw pcm_alaw mp3 amrnb amrwb aac ac3 eac3 dca mlp truehd)

ROOT="${HOME}/sagetv-media3-ffmpeg"
DL="${ROOT}/downloads"
TOOLS="${ROOT}/tools"
BUILD="${ROOT}/build"

MEDIA3_DIR="${BUILD}/media"
FFMPEG_MODULE_PATH="${MEDIA3_DIR}/libraries/decoder_ffmpeg/src/main"
# androidx/media sets buildDir=buildout in gradle.properties
AAR_OUTPUT="${MEDIA3_DIR}/libraries/decoder_ffmpeg/buildout/outputs/aar/lib-decoder-ffmpeg-release.aar"

NDK_PATH="${TOOLS}/android-ndk-${NDK_VERSION}"
export JAVA_HOME="${TOOLS}/jdk17"
export ANDROID_HOME="${TOOLS}/android-sdk"
export ANDROID_SDK_ROOT="${ANDROID_HOME}"
export ANDROID_NDK_HOME="${NDK_PATH}"
export PATH="${JAVA_HOME}/bin:${PATH}"

# Where the finished AAR is copied to in the MiniClient repo.
DEPLOY_NAME="media3-decoder-ffmpeg-${MEDIA3_VERSION}.aar"

echo "MEDIA3_VERSION:     ${MEDIA3_VERSION}"
echo "FFMPEG_BRANCH:      ${FFMPEG_BRANCH}"
echo "NDK_VERSION:        ${NDK_VERSION}"
echo "ANDROID_ABI:        ${ANDROID_ABI}"
echo "ROOT:               ${ROOT}"
echo "ENABLED_DECODERS:   ${ENABLED_DECODERS[*]}"

mkdir -p "$DL" "$TOOLS" "$BUILD"

#--------------------------------------------- unzip replacement (no system unzip) -----------------------------------------#
# python3's zipfile loses the unix mode bits and turns symlinks into regular files, both
# of which break an extracted NDK. This restores them from the zip's external attributes.

pyunzip() {
    python3 - "$1" "$2" <<'PYEOF'
import os, stat, sys, zipfile

src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(src) as z:
    for info in z.infolist():
        mode = info.external_attr >> 16
        target = os.path.join(dst, info.filename)
        if stat.S_ISLNK(mode):
            link_to = z.read(info).decode()
            os.makedirs(os.path.dirname(target), exist_ok=True)
            if os.path.lexists(target):
                os.remove(target)
            os.symlink(link_to, target)
            continue
        z.extract(info, dst)
        if mode and not info.is_dir():
            os.chmod(target, mode & 0o7777)
PYEOF
}

#---------------------------------------------------------- tools ----------------------------------------------------------#

if [ "$ACTION" = "tools" ] || [ "$ACTION" = "all" ]; then

    echo "=== Extracting JDK 17 ==="
    if [ ! -x "${JAVA_HOME}/bin/javac" ]; then
        rm -rf "${JAVA_HOME}" && mkdir -p "${JAVA_HOME}"
        tar -xzf "${DL}/jdk17.tar.gz" -C "${JAVA_HOME}" --strip-components=1
    fi
    "${JAVA_HOME}/bin/java" -version

    echo "=== Extracting Android NDK ${NDK_VERSION} ==="
    if [ ! -d "${NDK_PATH}/toolchains/llvm/prebuilt/${HOST_PLATFORM}/bin" ]; then
        rm -rf "${NDK_PATH}"
        pyunzip "${DL}/ndk.zip" "${TOOLS}"
    fi
    # Prove the toolchain is actually executable after a non-unzip extraction.
    "${NDK_PATH}/toolchains/llvm/prebuilt/${HOST_PLATFORM}/bin/clang" --version | head -1

    echo "=== Extracting Android cmdline-tools ==="
    if [ ! -x "${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" ]; then
        mkdir -p "${ANDROID_HOME}/cmdline-tools"
        pyunzip "${DL}/cmdline-tools.zip" "${ANDROID_HOME}/cmdline-tools"
        mv -f "${ANDROID_HOME}/cmdline-tools/cmdline-tools" "${ANDROID_HOME}/cmdline-tools/latest"
    fi

    echo "=== Installing SDK packages ==="
    yes | "${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" --licenses > /dev/null 2>&1 || true
    "${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" \
        "platform-tools" \
        "platforms;android-36" \
        "build-tools;36.0.0" \
        "cmake;3.22.1"
fi

#--------------------------------------------------------- media3 ----------------------------------------------------------#

if [ "$ACTION" = "media3" ] || [ "$ACTION" = "all" ]; then

    echo "=== Checking out androidx/media ${MEDIA3_VERSION} ==="
    if [ -d "${MEDIA3_DIR}/.git" ]; then
        cd "${MEDIA3_DIR}"
        git fetch --depth=1 origin "refs/tags/${MEDIA3_VERSION}:refs/tags/${MEDIA3_VERSION}" || true
        git reset --hard "${MEDIA3_VERSION}"
    else
        rm -rf "${MEDIA3_DIR}"
        git clone --depth=1 --branch "${MEDIA3_VERSION}" \
            https://github.com/androidx/media.git "${MEDIA3_DIR}"
    fi
    cd "${MEDIA3_DIR}" && git log --oneline -1
fi

#--------------------------------------------------------- ffmpeg ----------------------------------------------------------#

if [ "$ACTION" = "ffmpeg" ] || [ "$ACTION" = "all" ]; then

    echo "=== Checking out FFmpeg ${FFMPEG_BRANCH} ==="
    # Must live at jni/ffmpeg: both CMakeLists.txt and decoder_ffmpeg's build.gradle.kts
    # key off that exact path (the native build is skipped if it is absent).
    FFMPEG_PATH="${FFMPEG_MODULE_PATH}/jni/ffmpeg"
    if [ -d "${FFMPEG_PATH}/.git" ]; then
        cd "${FFMPEG_PATH}" && git reset --hard && git clean -fdx
    else
        rm -rf "${FFMPEG_PATH}"
        git clone https://github.com/FFmpeg/FFmpeg.git --branch "${FFMPEG_BRANCH}" \
            --depth=1 "${FFMPEG_PATH}"
    fi
    cd "${FFMPEG_PATH}" && git log --oneline -1
fi

#------------------------------------------------------- buildffmpeg -------------------------------------------------------#

if [ "$ACTION" = "buildffmpeg" ] || [ "$ACTION" = "all" ]; then

    echo "=== Building FFmpeg static libs (all four ABIs) ==="
    # Upstream build_ffmpeg.sh builds armeabi-v7a, arm64-v8a, x86 and x86_64 in sequence.
    # We build all four unpatched: the x86 targets pass --disable-asm so no yasm/nasm is
    # needed, and the app's own abiFilters drops what it does not ship.
    cd "${FFMPEG_MODULE_PATH}/jni"
    ./build_ffmpeg.sh \
        "${FFMPEG_MODULE_PATH}" "${NDK_PATH}" "${HOST_PLATFORM}" "${ANDROID_ABI}" \
        "${ENABLED_DECODERS[@]}"

    echo "=== FFmpeg static libs produced ==="
    find "${FFMPEG_MODULE_PATH}/jni/ffmpeg/android-libs" -name '*.a' | sort
fi

#--------------------------------------------------------- buildaar --------------------------------------------------------#

if [ "$ACTION" = "buildaar" ] || [ "$ACTION" = "all" ]; then

    echo "=== Building the decoder_ffmpeg AAR ==="
    cd "${MEDIA3_DIR}"

    # 16 KB page alignment. NDK r27+ links with -Wl,-z,max-page-size=16384 by default, so
    # no flag injection should be needed -- but that is an assumption about the NDK, not a
    # guarantee about the output, so the `verify` step below measures the actual ELF
    # p_align and fails if it is under 16 KB. If a future NDK regresses this, apply
    # FORCE_PAGE_SIZE=1 to inject the flag through an init script rather than editing
    # upstream sources.
    GRADLE_EXTRA=()
    if [ "${FORCE_PAGE_SIZE:-0}" = "1" ]; then
        INIT_SCRIPT="${BUILD}/force-page-size.gradle"
        cat > "${INIT_SCRIPT}" <<'INITEOF'
// Injects explicit 16 KB page alignment into the decoder_ffmpeg native link step.
allprojects {
    plugins.withId("com.android.library") {
        if (project.name == "lib-decoder-ffmpeg") {
            project.extensions.configure("android") { ext ->
                ext.defaultConfig.externalNativeBuild.cmake.arguments(
                    "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,-z,max-page-size=16384,-z,common-page-size=16384"
                )
            }
        }
    }
}
INITEOF
        GRADLE_EXTRA+=("--init-script" "${INIT_SCRIPT}")
        echo "FORCE_PAGE_SIZE=1: injecting explicit alignment flags"
    fi

    ./gradlew --no-daemon "${GRADLE_EXTRA[@]+"${GRADLE_EXTRA[@]}"}" :lib-decoder-ffmpeg:assembleRelease

    ls -la "$(dirname "${AAR_OUTPUT}")"
fi

#---------------------------------------------------------- verify ---------------------------------------------------------#

if [ "$ACTION" = "verify" ] || [ "$ACTION" = "all" ]; then

    echo "=== Verifying ${AAR_OUTPUT} ==="
    [ -f "${AAR_OUTPUT}" ] || { echo "FAIL: AAR not found"; exit 1; }

    WORK="${BUILD}/verify"
    rm -rf "${WORK}" && mkdir -p "${WORK}"
    pyunzip "${AAR_OUTPUT}" "${WORK}"

    echo "--- classes in classes.jar ---"
    CLASSES="${WORK}/classesjar"
    mkdir -p "${CLASSES}" && pyunzip "${WORK}/classes.jar" "${CLASSES}"
    find "${CLASSES}" -name '*.class' | sed "s|${CLASSES}/||" | sort

    echo "--- module registration (Media3 renamed this from goog.exo.ffmpeg) ---"
    if strings "${CLASSES}/androidx/media3/decoder/ffmpeg/FfmpegLibrary.class" 2>/dev/null \
            | grep -qE "media3\.decoder\.ffmpeg"; then
        echo "OK: registers module 'media3.decoder.ffmpeg'"
    else
        echo "FAIL: FfmpegLibrary does not carry the media3.decoder.ffmpeg module tag"
        exit 1
    fi

    echo "--- ELF page alignment ---"
    # The 16 KB page requirement applies to 64-bit ABIs only: every 16 KB-page Android
    # device is 64-bit-only, and 32-bit ABIs still run on 4 KB pages. Forcing 16 KB on
    # armeabi-v7a/x86 would only pad the binaries. This is the bug that made the old
    # extension-ffmpeg-2.18.0.aar unloadable: its arm64-v8a lib was 4 KB aligned.
    READELF="${NDK_PATH}/toolchains/llvm/prebuilt/${HOST_PLATFORM}/bin/llvm-readelf"
    FAILED=0
    for so in $(find "${WORK}/jni" -name '*.so' | sort); do
        ABI="$(basename "$(dirname "${so}")")"
        ALIGN=$("${READELF}" --program-headers "${so}" | awk '/LOAD/ {print $NF; exit}')
        ALIGN_DEC=$((ALIGN))
        case "${ABI}" in
            arm64-v8a|x86_64) REQUIRED=16384 ;;
            *)                REQUIRED=4096  ;;
        esac
        if [ "${ALIGN_DEC}" -ge "${REQUIRED}" ]; then
            STATUS="OK"
        else
            STATUS="FAIL (needs >= ${REQUIRED})"
            FAILED=1
        fi
        printf "%-14s p_align=%-10s required=%-8s %s\n" "${ABI}" "${ALIGN}" "${REQUIRED}" "${STATUS}"
    done
    [ "${FAILED}" -eq 0 ] || { echo "FAIL: page alignment requirement not met"; exit 1; }

    echo "--- FFmpeg revision built from ---"
    # Read from the checkout rather than scraping the stripped binary: the .so contains no
    # clean version string, and an earlier attempt to grep one out of it produced the
    # nonsense "FFmpeg version to" (a fragment of an unrelated diagnostic message).
    git -C "${FFMPEG_MODULE_PATH}/jni/ffmpeg" describe --always --tags 2>/dev/null || echo "unknown"

    echo "--- enabled decoders actually linked in ---"
    # Guards the highest-consequence silent failure in the whole migration:
    # AndroidMiniClientOptions reports FfmpegLibrary.supportsFormat() results to the SageTV
    # server, so a decoder that quietly went missing means the server sends streams the
    # client cannot play -- and nothing logs an error at the decision point.
    # ff_<name>_decoder is the AVCodec symbol FFmpeg emits per enabled decoder, so this is
    # a direct read of what got linked, not a heuristic name scan.
    SO_ARM64="$(find "${WORK}/jni/arm64-v8a" -name '*.so' | head -1)"
    SYMS="$(strings "${SO_ARM64}" | grep -oE '^ff_[a-z0-9_]+_decoder$' | sort -u)"
    echo "decoder symbols in arm64-v8a binary: $(echo "${SYMS}" | grep -c .)"
    MISSING=""
    for dec in "${ENABLED_DECODERS[@]}"; do
        if echo "${SYMS}" | grep -qx "ff_${dec}_decoder"; then
            printf "  %-12s OK\n" "${dec}"
        else
            printf "  %-12s MISSING\n" "${dec}"
            MISSING="${MISSING} ${dec}"
        fi
    done
    if [ -n "${MISSING}" ]; then
        echo "FAIL: requested decoders absent from the binary:${MISSING}"
        echo "      Shipping this would change what the client advertises to the SageTV"
        echo "      server, which surfaces later as specific titles failing to play."
        exit 1
    fi

    echo "VERIFY PASSED"
fi

#---------------------------------------------------------- deploy ---------------------------------------------------------#

if [ "$ACTION" = "deploy" ] || [ "$ACTION" = "all" ]; then

    if [ -z "${MINICLIENT_LIBS:-}" ]; then
        echo "Set MINICLIENT_LIBS to the MiniClient repo's libs/ directory, e.g."
        echo "  MINICLIENT_LIBS=/mnt/e/development/sagetv-miniclient/libs $0 deploy"
        exit 1
    fi
    cp -v "${AAR_OUTPUT}" "${MINICLIENT_LIBS}/${DEPLOY_NAME}"
fi

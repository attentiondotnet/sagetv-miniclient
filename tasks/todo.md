# Toolchain modernization — progress

Full plan: `C:\Users\Bill\.claude\plans\swift-chasing-scroll.md`

Pinned: Gradle **8.14.8** · AGP **8.13.2** · JDK **17** · compileSdk **35** · Mockito **5.24.0**
Target end state: Gradle 9.9.2 · AGP 9.5.3 · compileSdk/targetSdk 36 · minSdk 23 · Media3 1.11.1

---

## Phase 0 — green on `core` alone — DONE

- [x] `JAVA_HOME` — turned out to be fine persistently (registry = jdk-17.0.19); only this
      shell session inherited a stale value. No machine change was needed.
- [x] Replaced the Gradle **1.7** `gradle-wrapper.jar` + both scripts with 8.14.8
- [x] `gradle.properties`: dropped `-XX:MaxPermSize`, `enableJetifier`, `enableDexingArtifactTransform`
- [x] `core`: `java` -> `java-library`, `compile` -> `api`, `jar.baseName` -> `jar.archiveBaseName`
- [x] Mockito `mockito-all:1.10.19` -> `mockito-core:5.24.0`; `Matchers` -> `ArgumentMatchers`
- [x] **Gate: `./gradlew :core:test` = 29/29, 0 failures, 0 errors**

## Phase 1 — debug APK, API level frozen — DONE to the device gate

- [x] AGP 4.0.2 -> 8.13.2; compileSdk 29 -> 35; targetSdk held at 30; minSdk held at 21
- [x] `namespace` in both modules; `package=` removed from both manifests
- [x] Stray `<meta-data>` moved inside `<application>`
- [x] Signing configs rewritten — debug now falls back to `~/.android/debug.keystore`
- [x] Firebase made optional at **build** time (plugins applied only if `google-services.json` exists)
- [x] Firebase made optional at **runtime** (`Logger.java` resolves Crashlytics once, guarded;
      `MiniclientApplication.onCreate` wrapped)
- [x] `abiFilters` -> `armeabi-v7a`, `arm64-v8a` only
- [x] DSL cleanup: un-nested `android{}`, dropped `buildToolsVersion` x3, `ndkVersion`,
      `lintOptions` -> `lint`, library `signingConfig`, nonexistent `proguard-rules.pro`,
      `fileTree(dir:'libs')`, root-dir-deleting `clean`, `jcenter()` x4, robovm, `defJavaVesion*`
- [x] Dropped `exoplayer-testutils` from `api`; deleted `ijkplayer-exo` AAR
- [x] Unified the conflicting guava declarations
- [x] **Not in the original Phase-1 scope, forced by jetifier removal:** Glide 3.8.0 -> 5.0.5
      (3.8.0 references `android.support.v4.app.Fragment`). 5.0.10 rejected: needs compileSdk 37.
- [x] **Not anticipated:** AGP 8's `nonTransitiveRClass` broke 7 resource references
      (1 appcompat style, 6 cross-module drawables). Fixed by addressing the owning module's R.
- [x] **Not anticipated:** kotlin-stdlib-jdk7/jdk8 1.6.21 vs kotlin-stdlib 1.8.20 duplicate
      classes. Forced the split artifacts to 1.8.20.
- [x] Rungs 0-5: Gradle 8.14.8/JVM 17 · `:core:test` 29/29 · `core` jar · `android-shared` AAR
      · APK signed `CN=Android Debug` · only arm64-v8a + armeabi-v7a, `libffmpegJNI.so` present
- [x] **Rung 6 PASSED** — installs and launches. Firebase-optional works exactly as designed:
      `W/FirebaseApp: Default FirebaseApp failed to initialize` followed by
      `I/MiniClient: Crashlytics unavailable; crash reporting disabled: IllegalStateException`
      and the app carries on. Before the guard this was a hard crash on the first log line.
- [x] **Rung 7 PASSED** — connected to SageTV at 192.168.1.120:31099
      (`Connection accepted by server`), full Gemstone UI rendered via the OpenGL renderer.
- [x] Glide 3.8.0 -> 5.0.5 migration verified visually: backgrounds load and swap per card.
- [x] Cross-module `R` fix verified visually: the `sage_logo_256` SageTV badge renders.
- [x] **FOUND AND FIXED A CRASH — see Regression below.**
- [x] Device: `AFTSS` / `sheldon`, Android 9 (API 28), Fire OS 7.7.1.7,
      `abilist = armeabi-v7a,armeabi`, no `/system/lib64`. **This is a Fire TV Stick 3rd gen,
      32-bit only — NOT a 4K.** It cannot exercise the arm64 path.
- [ ] Codec-advertisement baseline — **not captured.** Fire OS sets `persist.log.tag=I`
      device-wide, which suppresses DEBUG/VERBOSE at emit time for every app (0 `D/` lines
      from anything); `setprop log.tag V` did not lift it. Worked around via the app's own
      file appender (`log_level=debug` + `use_log_to_sdcard=true` ->
      `/storage/emulated/0/Download/sagetv-miniclient.txt`), which does produce DEBUG lines —
      but driving the leanback UI to connect via `adb input keyevent` did not register, so the
      capability handshake never re-ran. Needs a human with the remote.
- [ ] `getMediaTimeMillis()` instrumentation across a seek — same blocker.
- [ ] GDX renderer probe — `am start` on `MiniClientGDXActivity` is refused:
      `Permission Denial: ... not exported from uid 10042`. Has to be reached through the
      in-app `use_opengl_ui` toggle.

### Regression found by the device gate, and fixed

Live TV (PUSH, AC3-in-TS) crashed instantly:

```
java.lang.AbstractMethodError: abstract method "void
  com.google.android.exoplayer2.extractor.TrackOutput.sampleData(ParsableByteArray, int)"
    at ...extractor.ts.Ac3Reader.consume(Ac3Reader.java:134)
```

Root-caused at the dex level. `TrackOutput.sampleData(ParsableByteArray,int)` is a **default
interface method**. Below API 24 D8 must desugar it, and under AGP 8's per-artifact dexing it
injected the synthetic bridge only into implementors inside the interface's own artifact:

| class | artifact | 2-arg `sampleData` |
|---|---|---|
| `DummyTrackOutput` | `exoplayer-extractor` (same AAR as interface) | `0x1001 PUBLIC SYNTHETIC` |
| `SampleQueue` | `exoplayer-core` (different AAR) | **absent** |

The old build hid this with `android.enableDexingArtifactTransform=false`, which forced
whole-program dexing. AGP 8 removed that property with no replacement — so removing it
(mandatory) re-exposed the bug.

**Fix: minSdk 21 -> 24.** At API 24+ ART supports default interface methods natively, D8 does
no desugaring, and the bug class cannot occur. Verified in the dex: the 2-arg methods changed
from `PUBLIC ABSTRACT` to `PUBLIC` (default body retained). Re-tested on device: zero
`AbstractMethodError`, no FATAL. Every target is >= 24 anyway (4K is API 25, 4K Max 28).

This supersedes the earlier minSdk 23 decision, and it is why Phase 1 exists.

## Phase 2 — subtract — NOT STARTED

- [ ] **GDX renderer deletion deferred to the Phase 1 device test** (decision 2026-11-26) —
      the justification I originally gave was wrong, see Review
- [ ] Delete `desktop/`, `upload-tv.gradle`, `.travis.yml`, `android-shared/project.properties`
- [ ] Delete the 5 stale `extension-ffmpeg-2.1*.aar` blobs

## Phase 6 — rebuild the FFmpeg decoder — IN PROGRESS (pulled forward)

Done out of order because it needs no device, and because it turned out to be **mandatory
regardless of Media3**: the shipped `libs/extension-ffmpeg-2.18.0.aar` has 4 KB-aligned
natives (`p_align 0x1000`) and so fails to load on Android 15+ 16 KB-page devices. Media3
also publishes no prebuilt decoder (`media3-decoder-ffmpeg` is a 404 on Google Maven).

Recipe committed at `exoplayer/buildmedia3ffmpeg.sh` (Media3 successor to
`buildffmpegext.sh`). Built in WSL Ubuntu 24.04 — Docker Desktop's Linux engine was not
running. Everything installs under `$HOME`, so no sudo and no system packages: WSL had no
`unzip`, so the script carries a small python3 unzip that preserves mode bits and symlinks
(a plain `python3 -m zipfile` extraction produces an unusable NDK).

- [x] Toolchain: Temurin JDK **17.0.21.1**, NDK **r27c** (clang 18.0.3), cmdline-tools,
      cmake 3.22.1 + ninja, build-tools 36.0.0, platform android-36
- [x] `androidx/media` **1.11.1** (`8c6678b`), FFmpeg **release/6.0** (`573f2b8`)
- [x] FFmpeg static libs for **all four** ABIs. Built unpatched rather than trimming
      `build_ffmpeg.sh` to two: the x86 targets pass `--disable-asm` so the missing
      yasm/nasm is irrelevant, and the result matches the old AAR's ABI set.
      Configured LGPL v2.1+ (no `--enable-gpl`), matching the old AAR.
- [x] `ENABLED_DECODERS` kept byte-identical to `buildffmpegext.sh`, including
      `dca`/`mlp`/`truehd`
- [x] `:lib-decoder-ffmpeg:assembleRelease` — 3.6 MB AAR in 6m10s (Gradle 9.1.0)
- [x] **Gate PASSED.** 7 classes under `androidx.media3.decoder.ffmpeg`; registers module
      `media3.decoder.ffmpeg`; page alignment correct per ABI; all 15 requested decoders
      linked in (verified via `ff_<name>_decoder` AVCodec symbols, 16 found incl. a bonus
      `aac_latm`); FFmpeg `573f2b8`.
- [x] Deployed to `libs/media3-decoder-ffmpeg-1.11.1.aar`
- [ ] Diff `supportsFormat()` against the Phase 1 codec baseline — **blocked on the device**,
      since the baseline has to be captured from the working ExoPlayer 2.18.1 build first

**The alignment result — the whole reason this was mandatory:**

| ABI | old `extension-ffmpeg-2.18.0.aar` | new AAR | required |
|---|---|---|---|
| arm64-v8a | `0x1000` — would fail to load on 16 KB-page devices | **`0x4000`** | 16384 |
| x86_64 | `0x1000` | **`0x4000`** | 16384 |
| armeabi-v7a | `0x1000` | `0x1000` | 4096 (32-bit is fine at 4 KB) |
| x86 | `0x1000` | `0x1000` | 4096 |

Three bugs in my own verification, each caught by running it rather than reading it:
1. `-PcmakeArgs=...` is not a real AGP property — would have silently done nothing.
   Alignment now comes from NDK r27c's default and is *measured*, with `FORCE_PAGE_SIZE=1`
   as an init-script fallback.
2. The gate first demanded 16 KB on *all four* ABIs and failed the build. Wrong: the
   requirement is 64-bit-only, since every 16 KB-page Android device is 64-bit-only.
3. The decoder scan reported all 15 decoders missing from a binary that in fact contained
   every one. Replaced the guessed name patterns with the `ff_<name>_decoder` symbol read,
   and made a genuine miss a hard failure.

## Phases 3-5, 7-8 — NOT STARTED

3. minSdk 23 / compileSdk 36 / targetSdk 36 + `android:exported`
4. Gradle 9.9.2 + AGP 9.5.3
5. AndroidX / logback currency
7. ExoPlayer 2.18.1 -> Media3 1.11.1
8. IJKPlayer decision + signed release AAB

---

## Review

**What works now that did not before:** the project builds. `./gradlew test` is green at 29/29
and `./gradlew :android-tv:assembleDebug` produces a 30.9 MB signed debug APK from a clean
state. Before this, no Gradle task could run at all on this machine.

**Three things the plan did not predict**, all found by building rather than reading:

1. `nonTransitiveRClass` (AGP 8 default) broke 7 resource references. The research pass
   explicitly rated this low-risk after checking `android-shared` for cross-module R use — but
   the real direction was `android-tv` referencing `android-shared` drawables.
2. Glide 3.8.0 could not survive jetifier removal, forcing a library bump inside the
   "libraries frozen" phase. Glide 5.0.10 then turned out to require compileSdk 37.
3. The Kotlin stdlib split-artifact collision, which only appears at dex time.

**Correction to record — the GDX deletion rationale was wrong.** I reported that
`android-shared/libs/` tracks `libgdx.so` for 32-bit ABIs only, and concluded the GDX renderer
could not load on a 64-bit stick. The built APK disproves this: it contains
`lib/arm64-v8a/libgdx.so`. The never-wired `copyAndroidNatives` task resolves its configuration
during *every* build's configuration phase and writes the missing ABIs into
`android-shared/libs/` as untracked files. Only the 32-bit copies were ever committed.
GDX is still not the default renderer (`ServerInfoUtil.java:73`) and deleting it still removes
one of two duplicated player-selection sites, but "it is already broken" is not true and should
not be the reason.

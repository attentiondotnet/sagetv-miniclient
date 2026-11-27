# Phase 1 baseline — ExoPlayer 2.18.1, captured 2026-11-26

Captured on the **working ExoPlayer 2.18.1 build** before the Media3 migration. This is the
oracle for Phase 7: after migrating, re-capture and diff. A silent change here is the
highest-consequence failure mode in the project, because `AndroidMiniClientOptions` reports
these results **to the SageTV server** — advertise something the client can't actually decode
and the server sends it, which surfaces weeks later as one specific title going black.

How to re-capture (logcat will NOT work — see Notes):

```
adb -s <dev> shell run-as <pkg> ...            # set log_level=debug, use_log_to_sdcard=true
adb -s <dev> pull /storage/emulated/0/Download/sagetv-miniclient.txt
```

## Device

| | |
|---|---|
| model / device | `AFTSS` / `sheldon` — **Fire TV Stick 3rd gen, not a 4K** |
| Android / API | 9 / **28** |
| Fire OS | 7.7.1.7 |
| `ro.product.cpu.abilist` | `armeabi-v7a,armeabi` — **32-bit only**, no `/system/lib64` |

This device cannot exercise the arm64 path, which is where the 16 KB-page-aligned FFmpeg work
matters. Everything below is the 32-bit path.

## Audio codecs advertised

Added because supported by the FFmpeg extension (`Setting FFmpeg Extension to On`):

```
AAC  AC3  ALAC  DOLBYTRUEHD  DTS  DTS-HD  EAC3  FLAC  MP3  OPUS  VORBIS
```

Supported by the Android device directly: `PCM`

Automatic but NOT supported: `AC4  MP2  MPEG1  WMA`

`DTS`/`DTS-HD` map to the `dca` decoder and `DOLBYTRUEHD` to `truehd`/`mlp` — the three
decoders beyond Media3's documented defaults, and all three are confirmed present in the
rebuilt `libs/media3-decoder-ffmpeg-1.11.1.aar`.

## Wire-level capability handshake — the strongest oracle

Captured on **AFTKA (Fire TV Stick 4K Max)**, Fire OS 7.7.1.3. These are the literal
`GetProperty` responses the SageTV server reads, so they are the contract itself rather than
the client's internal reasoning. After the Media3 migration these four strings must be
unchanged, or every difference must be explained.

```
VIDEO_CODECS=MPEG2-VIDEO,MPEG2-VIDEO@HL,H.263,MPEG4-VIDEO,MSMPEG4-VIDEO,H.264,HEVC,VP8,VP9
AUDIO_CODECS=MP3,MPG1L3,VORBIS,AAC,AAC-HE,FLAC,ALAC,PCM,PCM_S16LE,DTS,DCA,DTS-HD,DTS-MA,
             AC3,EAC3,EC-3,DOLBYTRUEHD,OPUS
PULL_AV_CONTAINERS=MATROSKA,MP4,QUICKTIME,FLASHVIDEO,OGG,MP3,AAC,WAV
PUSH_AV_CONTAINERS=MPEG1-PS,MPEG2-PS,MPEG,MPEG2-TS
STREAMING_PROTOCOLS=file,stv
FIXED_PUSH_MEDIA_FORMAT=container=matroska;videobitrate=4000000;fps=SOURCE;bframes=0;
                        resolution=SOURCE;audiocodec=ac3;audiobitrate=128000;
FIXED_PUSH_REMUX_FORMAT=container=matroska;videocodec=COPY;audiocodec=COPY;
PUSH_BUFFER_SEEKING=TRUE   FRAME_STEP=TRUE   OPENURL_INIT=TRUE
GFX_RESOLUTION=1920x1080   GFX_SUPPORTED_ASPECTS=16:9
```

To re-capture: `grep "GetProperty: \(VIDEO_CODECS\|AUDIO_CODECS\|PULL_AV\|PUSH_AV\)"` over the
app's own file log. Note the client reports a UI surface of 1280x720 to SageTV
(`Notifying SageTV about the Resize Event: Dimension{height=720, width=1280}`) while the
canvas is 1920x1080 — unchanged behaviour, recorded so it is not mistaken for a regression.

## Video codecs advertised

```
H263  H264  HEVC  MPEG2  MPEG4  VP8  VP9
```

## Containers advertised

| mode | containers |
|---|---|
| Pull | `AAC  FLASHVIDEO  MATROSKA  MP3  MP4  OGG  WAV` |
| Push | `MPEG1-PS  MPEG2-PS  MPEG2-TS` |

## PUSH seek / `getMediaTimeMillis()` contract

The behaviour `README_VIDEO_PLAYERS.md` warns about, observed directly across three seeks:

```
Flush called on pushMode.  Setting last server time to -1
FLUSH()
getMediaTimeMillis(): Player seeking or waiting for data, returning 0
Last server time is -1, and serverMuxtime > 0.  ServerMuxTime: 40:33 (2433176)
After Flush was called Current Playback Position: 0:00
```

So on every PUSH seek: `lastServerTime` is reset to -1, the ExoPlayer position resets to 0,
and the client re-syncs from the server's mux time. **Media3 must preserve this exact
ordering.** If `getCurrentPosition()` resets at a different point relative to the flush, the
result is `lastServerTime + stale_position`: the timebar jumps and the resume position is
written wrong into the *server's* database, with no exception and no log line.

## Media actually exercised

```
stv://192.168.1.120/push:f=MPEG2-TS;dur=1047;br=2905000;
  [bf=vid;f=MPEG2-Video;w=1920;h=1080;fps=29.97;]
  [bf=aud;f=AC3;br=384000;ch=6;lang=eng;main=yes;]
  [bf=aud;f=AC3;br=96000;ch=2;lang=spa;]
```

3 loads, all PUSH / MPEG2-TS, via `Exo2PushDataSource`. Decoder selection reached
`getDecoderInfos MimeType=audio/ac3` and `video/mpeg2`.

**This is the exact case that crashed before the minSdk 24 fix** (TS + AC3 ->
`TsExtractor` -> `Ac3Reader` -> `AbstractMethodError`). It now runs clean.

## PULL path — verified

An imported MP4 played from **Videos** exercises PULL. Note PULL URLs carry no `pull:f=`
prefix (they are plain `stv://host/<path>`), so grepping for that prefix wrongly suggests
PULL never ran.

```
load(): url: stv://192.168.1.120/\\px6-300d\movies\SageImport\...\
             Home Town - s01e01 - Big Renovation in a Small Town.mp4
Send Command: OPEN \\px6-300d\...mp4   -> Got Bytes 2 Back with data [OK]
Send Command: SIZE                     -> [1068437472 1068437472]
Open: Offset: 0, Requested Length: -1, Size: 1068437472
Close()
Send Command: CLOSE                    -> [OK]
Open: Offset: 1065033138, Requested Length: -1, Size: 1068437472
```

The seek is the reopen at a new byte offset (~99.7% of a 1 GB file), matching the OPEN/SIZE/
READ/CLOSE protocol in `README_VIDEO_PLAYERS.md`. Full-screen transition to 1920x1080 also
succeeded. No crash.

## GDX renderer — DECISION: keep it (2026-11-27)

Kept deliberately as a fallback, and libgdx stays pinned at 1.9.14 on the basis that a
frozen fallback does not need upgrading.

GDX is the pre-2018 renderer; OpenGL replaced it and is what actually runs
(`use_opengl_ui` defaults to true in `ServerInfoUtil`). The reason the toggle exists at all
is in CHANGELOG.md:

```
1.4.0 (2018-12-30)  - sls: new UI renderer
1.4.1 (2018-12-30)  - sls: fix: Amazon Fire TV and MiBox could not use OpenGL renderer
                      due to using some invalid GL calls for those devices.
```

The new renderer shipped broken on **Amazon Fire TV specifically** and was hotfixed the next
day. That is the exact hardware this project targets, so the fallback guards a failure mode
with precedent rather than a hypothetical one. By 1.4.3 the author notes the two "share 90%
same code".

An earlier claim in this document that deleting GDX would halve the player-editing surface
was **wrong**: the Media3 migration touched neither renderer. They only construct the player
implementations; all seven changed files were under `video/`.

Fixed alongside this decision: `prefs.xml` declared `use_opengl_ui` with
`android:defaultValue="false"` while `ServerInfoUtil` reads it with a default of `true`. The
checkbox therefore displayed unchecked while OpenGL was active, and toggling it on then off
silently moved the user onto the legacy renderer. The XML default now matches the code.

## GDX renderer — works (earlier probe)

Probed by setting `use_opengl_ui=false` via `run-as` and reconnecting:

```
mCurrentFocus = .../sagex.miniclient.android.gdx.MiniClientGDXActivity
MiniClientGDXRenderer: GFXCMD_INIT() / VIEWPORT 1920x1080 / SCALE 1.0
RESIZE SCREEN: width: 1920; height: 1080   (negotiated with SageTV)
Live TV (push:f=MPEG2-TS) played.
UnsatisfiedLinkError / dlopen failures: 0.  Crashes: 0.
```

The APK ships `libgdx.so` for **both** `arm64-v8a` (generated by `copyAndroidNatives`) and
`armeabi-v7a` (committed). The earlier claim that GDX could not load on a 64-bit device was
wrong, and so was the inference that it was already broken. **Deleting the GDX renderer is
now purely a maintenance-surface decision, not a repair.** Pref restored to `true` (OpenGL).

## Verified on both devices

| | AFTSS (Stick 3rd gen) | AFTKA (Stick 4K Max) |
|---|---|---|
| install + launch | pass | pass |
| Firebase-optional, no `google-services.json` | pass | pass |
| connect + capability handshake | pass | pass |
| PUSH — Live TV, MPEG2-TS + AC3 | pass, 3 seeks | pass, 3 seeks |
| PULL — 1 GB MP4 | pass, seek | pass, 20 OPEN cmds, seeks |
| `AbstractMethodError` / FATAL | **0** | **0** |

PUSH seek produces the identical contract on both (`last server time -> -1`, position -> 0,
re-sync from `serverMuxTime`). PULL seek is a close-and-reopen at a new byte offset on both.
The 4K Max's codec advertisement was byte-identical across two separate runs, so the oracle
is reproducible rather than incidental.

## Non-fatal errors seen, with cross-device counts

Recorded so Phase 7 can tell a regression from existing noise. None stopped playback.

| message | AFTSS run 1 | AFTSS run 2 | AFTKA |
|---|---|---|---|
| `Error render the track, TrackType=1, GroupIndex=257` | 1 | 1 | 1 |
| `Error w/ Media Thread` | 0 | 1 | 3 |
| `Failed to start MiniClient service` | 0 | 0 | 1 |

- **`Error render the track`** is deterministic and device-independent — exactly once per
  session, on dual-AC3-track content, right after `setAudioTrack`. Strong candidate for
  pre-existing.
- **`Error w/ Media Thread`** scales with the number of media transitions (0/1/3 against 1/2/4
  loads), so it reads as teardown noise on player switch.
- **`Failed to start MiniClient service`** fires once at startup on the 4K Max only, before
  any connection, immediately after crypto detection. Most likely Android 8+ background
  service start restrictions, unrelated to this migration — but unproven either way.

All three are *unattributed*, not *dismissed*: there is no pre-migration baseline on this
hardware, because the repo never built here. Treat a change in these counts after Media3 as
signal.

## Phase 7 result — Media3 1.11.1 diffed against this baseline

Verified on AFTKA (Stick 4K Max), 2026-11-27. PUSH (Live TV, MPEG2-TS + AC3 5.1 eng /
2.0 spa) and PULL (1 GB MP4, AAC + AVC) with seeks in both. **Zero crashes**, no
`AbstractMethodError`, `NoSuchMethodError` or `NoClassDefFoundError`.

**Capability handshake — all four strings byte-identical.** This was the highest-consequence
silent failure in the whole migration and it did not occur:

```
VIDEO_CODECS        identical
AUDIO_CODECS        identical  (incl. DTS, DTS-HD, DOLBYTRUEHD)
PULL_AV_CONTAINERS  identical
PUSH_AV_CONTAINERS  identical
```

**PUSH seek contract preserved.** Structurally unchanged; only the ServerMuxTime values
differ, which is just where the seeks landed:

```
Flush called on pushMode.  Setting last server time to -1
After Flush was called Current Playback Position: 0:00     <- still resets to 0
Last server time is -1, and serverMuxtime > 0.             <- still re-syncs from mux time
```

So `getMediaTimeMillis() = lastServerTime + position` still holds, i.e. the failure
`README_VIDEO_PLAYERS.md` warns about did not materialise.

**FFmpeg decoder confirmed live, not merely linked.** `Setting FFmpeg Extension to On` plus
all 11 `supported by FFmpeg ext` codecs, which requires `FfmpegLibrary.isAvailable()` to be
true — so the rebuilt `libffmpegJNI.so` loads and its JNI bridge works under Media3. The
arm64 slice in the APK carries `p_align 0x4000`.

**Non-fatal error counts, before -> after:**

| message | ExoPlayer 2.18.1 | Media3 1.11.1 |
|---|---|---|
| `Error render the track, TrackType=1, GroupIndex=257` | 1 | 1 |
| `Error w/ Media Thread` | 3 | 3 |
| `Failed to start MiniClient service` | 1 | 0 |
| `Error w/ event thread` | 0 | **1** |

`Error w/ event thread` is new in this comparison. It occurs only on the teardown path
during an orderly disconnect, and the `CLOSE` command still returned `[OK]` from the server,
so the connection closed cleanly. Same class as the existing `Error w/ Media Thread` teardown
noise, and note `Failed to start MiniClient service` moved the other way — these track
session flow rather than code. Not demonstrated to be a regression, not demonstrated to be
benign either. Re-check whether it reproduces.

## Phase 3 result — targetSdk 30 -> 36

Verified on AFTKA, 2026-11-27, same PUSH + PULL script. **0 crashes, 0 SecurityExceptions
from this package.** The only `Permission Denial` lines in logcat belong to Netflix and
Amazon system apps.

- capability handshake: all four strings still byte-identical to the ExoPlayer baseline
- PUSH seek contract: unchanged
- surface reported to SageTV: `Dimension{height=720, width=1280}` — **identical to baseline**,
  so the system-bar rewrite is behaviourally equivalent, not merely crash-free
- `GFX_RESOLUTION=1920x1080` — unchanged
- lint: 0 errors in both modules
- `android:exported="true"` present on both launcher activities in the final APK, and
  `cmd package query-activities` confirms the leanback launcher resolves the app

Error counts vs the Media3 run: `Error render the track` 1 -> 1, `Error w/ event thread`
1 -> 1, `Error w/ Media Thread` 3 -> 4 (tracks media transitions, as before).

### System-bar handling had to be rewritten

`View.setSystemUiVisibility()` and the `SYSTEM_UI_FLAG_*` constants were deprecated at API 30
and are a **no-op from API 35**, where edge-to-edge is enforced. At targetSdk 36 the old code
would have silently stopped hiding the status and navigation bars. `AppUtil` now uses
`WindowCompat` + `WindowInsetsControllerCompat`, which behaves the same on the API 28 devices
available here. The visual result on an API 35+ device is **unverified** — no such hardware.

### Pre-existing scoped-storage hazard, surfaced but not introduced

`AppUtil.getLogDir()` returns
`Environment.getExternalStoragePublicDirectory(DIRECTORY_DOWNLOADS)` and logback writes to
that raw path. Scoped storage blocks this at targetSdk 30+ **on API 29+ devices**. It works
here only because both sticks are API 28, where legacy storage still applies. The app was
already targetSdk 30, so this is not new, and raising to 36 does not make it worse — but it
will fail on any modern device and neither test device can reveal it. Fixing it means moving
to `getExternalFilesDir()` or MediaStore.

## Phase 4 result — Gradle 9.9.2 + AGP 9.5.3

Verified on AFTKA, 2026-11-27, same PUSH + PULL script. **0 crashes.**

- capability handshake: all four strings still byte-identical to the ExoPlayer baseline
- PUSH seek contract: unchanged
- surface reported to SageTV: `Dimension{720, 1280}` — unchanged
- error counts identical to the Phase 3 run (`render the track` 1, `Media Thread` 4,
  `event thread` 1), so AGP 9 introduced nothing new
- APK 45.8 -> **40.8 MB**, lint 0 errors in both modules, tests 29/29

**The `flatDir` risk did not materialise.** All five locally-built AARs — the four ijkplayer
ones and `media3-decoder-ffmpeg-1.11.1` — resolve under AGP 9, and every native library is
packed into the APK. They were additionally converted from multi-string
`api(name:, ext:)` to single-string `api(":x@aar")` notation, which removes a
"will fail in Gradle 10" deprecation from the most fragile part of the build.

### Three AGP 9 breakages, for the record

1. **AGP 8.x cannot run on Gradle 9.6+.** It uses
   `org.gradle.api.problems.internal.InternalProblems`, which Gradle removed, so Gradle and
   AGP had to be bumped in the same step rather than separately as planned.
2. **`getDefaultProguardFile('proguard-android.txt')` was removed** (it bundles
   `-dontoptimize`). Replaced with `proguard-android-optimize.txt`. No runtime effect here
   because `minifyEnabled` is false in every build type.
3. **AGP 9 separates api/implementation more strictly on the compile classpath.**
   `androidx.core` dropped from 1.7.0 to **1.2.0** at compile time, breaking the
   `WindowInsetsControllerCompat` code added in Phase 3 — which had compiled under AGP 8
   only because a newer `core` leaked in transitively. Now declared explicitly at 1.7.0,
   matching what the runtime classpath already resolved, so nothing changed at runtime.
   This is the same class of latent bug as the appcompat one found in Phase 1.

### Known Gradle 10 work, deliberately deferred

Groovy space-assignment syntax (`namespace 'x'` rather than `namespace = 'x'`) is deprecated
and will fail in Gradle 10. It is pervasive and purely mechanical, so it belongs in its own
change rather than inside this one.

## Phase 5 result — AndroidX, logback and Firebase currency

Verified on AFTKA, 2026-11-27, same PUSH + PULL script. **0 crashes.** Handshake still
byte-identical, PUSH-seek contract unchanged, surface unchanged, and non-fatal error counts
identical to the Phase 3 and Phase 4 runs.

| | before | after |
|---|---|---|
| slf4j-api | 1.7.6 | 2.0.20 |
| logback-android | `-core` + `-classic` 1.1.1-6 | 3.0.0 (consolidated) |
| appcompat | 1.1.0 / 1.3.1 | 1.8.0 |
| leanback | 1.0.0 | 1.2.0 |
| recyclerview | 1.2.1 | 1.4.0 |
| preference | 1.1.1 | 1.2.1 |
| androidx.core | 1.7.0 | 1.18.0 |
| Firebase BoM | 30.0.0 (2022) | 35.2.0 |
| firebase-crashlytics | pinned 18.2.10 | 21.1.0, via the BoM |
| guava | 31.0-jre | 33.8.0-jre |

**The kotlin-stdlib `force` workaround added in Phase 1 is now deleted.** The stale Firebase
BoM was the source of the `kotlin-stdlib-jdk7/-jdk8:1.6.21` artifacts that collided at dex
time; bumping it fixed the cause, so the resolution hack is no longer needed. Verified by
removing it and running a clean rebuild plus an explicit
`checkDebugDuplicateClasses --rerun-tasks`.

The logback/slf4j bump was the one change here that fails *silently* — a mismatched binding
degrades to a NOP logger and logging simply stops. logback-android 3.0.0 ships both
`org/slf4j/impl/StaticLoggerBinder` (1.x) and
`META-INF/services/org.slf4j.spi.SLF4JServiceProvider` (2.x), so it binds either way. It was
confirmed on device rather than assumed: the app's own file log kept being written, which is
also the mechanism all of this verification depends on.

`androidx.core` is capped at **1.18.0** — 1.19.x requires compileSdk 37, the same trap as
Glide 5.0.10.

**libgdx deliberately left at 1.9.14.** It is renderer code with no test coverage, the
`FrameBuffer` constructor is version-sensitive, and the GDX keep-or-delete question is still
open. Bumping it belongs with that decision.

## Phase 8 — IJKPlayer DECISION: keep it (2026-11-27)

The rebuilt FFmpeg decoder did **not** make IJKPlayer redundant, and an earlier note in this
document saying the fallback case had weakened was reasoning about audio only.

`Exo2MediaPlayerImpl` uses a stock `DefaultRenderersFactory` with `setExtensionRendererMode`,
which discovers the FFmpeg **audio** renderer. The AAR does contain
`ExperimentalFfmpegVideoRenderer`, but `DefaultRenderersFactory` does not wire it — it is
experimental and would need manual plumbing. So Media3 + the rebuilt decoder replaced
IJKPlayer's software *audio* decoding only.

For *video*, IJKPlayer remains the sole software-decoding path, and
`README_VIDEO_PLAYERS.md` names the failure mode it guards:

> ExoPlayer is Google's actively developed player, but it lacks software decoding, which is
> problematic if the hardware decoders on devices are defective, which happens more than you
> would think.

The trade is explicit: IJKPlayer gives software video decode but **no audio passthrough**;
Media3 gives passthrough but no software video decode. `default_player` lets the user pick.
Same reasoning as the GDX decision, with a documented failure mode behind it. Cost of
keeping: ~15 MB and four unrebuildable 2018 AARs.

## Phase 8 — release build path verified (unsigned)

`:android-tv:bundleRelease` and `:android-tv:assembleRelease` both succeed under Gradle 9.9.2
/ AGP 9.5.3. This path had never been exercised on the new toolchain.

```
android-tv-release.aab              28.7 MB
android-tv-release-unsigned.apk     40.5 MB
```

The bundle is well-formed: `base/{dex,lib,assets,res}`, both `arm64-v8a` and `armeabi-v7a`,
all native libraries present (`libffmpegJNI`, `libijk*`, `libgdx`). Release identity is
`jvl.sage.miniclient.android.tv.debug`, label `SageTV Android Client`, minSdk 24,
targetSdk 36.

### Two blockers before this can be published

1. **No signing material.** `keystore.properties` is absent, so the output is unsigned. The
   build correctly falls through rather than failing — supply `keystore.properties` with
   `keyAlias` / `storeFile` / `storePassword` / `keyPassword`, or pass `-Pkeystore -PstorePass
   -Palias -PkeyPass`, and the release signing config appears automatically.

2. **`versionCode` is unchanged at 2101102, which is already published as 1.14.0.** Play
   rejects a duplicate versionCode. Note also what the scheme encodes — the comment in
   `android-tv/build.gradle` reads `versionCode API (2 digits), SCREEN (2 digits), VERSION
   (3 digits)`, so `2101102` is `21 | 01 | 102`, and that leading `21` is the old minSdk.
   With minSdk now 24 the next value should presumably be `2401xxx`.

Also worth stating plainly before any upload: **minSdk 21 -> 24 removes the app from
Android 5.0/5.1/6.0 devices.** Existing users on those will stop receiving updates. The
README hardware claims still say "Android 4.4 and higher" / "Android 5.0 and higher" and
have not been corrected.

`minifyEnabled` is `false` in both build types, unchanged from before this work. R8 is
therefore not shrinking or obfuscating the release build. Enabling it would need keep rules
for Media3, libgdx and ijkplayer and is a separate piece of work.

## Gaps — still unverified

- Resume-after-exit, subtitles, audio passthrough to an AVR, 4K HEVC: not tested.
- **arm64 path: untestable on this hardware.** Both sticks run `zygote32` /
  `armeabi-v7a` only, including the 4K Max. The 16 KB-aligned arm64 FFmpeg library is
  therefore never loaded here, and remains unvalidated.

## Anomaly observed, attribution unknown

```
ERROR s.m.a.v.e.Exo2MediaPlayerImpl - Error render the track, TrackType= 1,
                                      GroupIndex= 257, TrackIndex= 0
```

Fires right after `Player.STATE_READY - setAudioTrack getting called`, on content with two
AC3 tracks (eng 5.1 + spa 2.0). TrackType 1 is audio. Playback continued.

Reproduced identically under **both** the OpenGL and GDX renderers, so it is renderer-
independent and deterministic rather than a flake. **Whether it is pre-existing or new is
unknown** — there is no pre-migration baseline on this hardware to compare against, which is
the cost of the repo never having built here. Re-check after Media3 and treat a change in
frequency as signal.

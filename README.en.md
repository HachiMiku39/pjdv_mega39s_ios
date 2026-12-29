# PJDV M39 · iPadOS / iOS / macOS

[简体中文](README.md) | **English**

## Installation and updates

Choose a version on [GitHub Releases](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases). Starting with 0.3.0b2, each release provides a complete macOS DMG and iPhone/iPad IPA. After a fresh install, import your own XCI and keys in the launcher.

| Platform | How to install or update |
| --- | --- |
| Apple Silicon Mac | Open the DMG, quit the existing app and drag `PJDVM39.app` to the same location. Choose Replace and launch the installed copy. Users on 0.3.0b1 or earlier need to do this once. |
| Mac running 0.3.0b2 or later | The launcher checks automatically. You can also select **Check for Mac updates…**. When you accept an update, the updater prefers a delta for the installed build and falls back to the full download if a matching delta is unavailable or fails validation. Return to the launcher to install and relaunch. |
| iPhone or iPad | Download the full unsigned IPA and sign it with the same team and application identifier. Install over the existing app to retain imported resources, mods and saves. Back up important saves first. |

**Selected an XCI in LiveContainer, but PJDV can’t read it?** A player resolved this by installing PJDV directly on their device. First back up any saves you want to keep from LiveContainer. Download the original IPA from this project’s GitHub Releases, then sign and install it directly on your iPhone or iPad, for example with AltStore Classic. Open the newly installed **PJDV M39** from the Home Screen, go to **Game resources**, and select `prod.keys` and the same XCI again.

## [0.3.0b11](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b11) · Mod combinations and iPad imports

**The adapted X Song Pack and Electric Angel can now load together.** Select both in the launcher's Mod manager and choose Load. If cover IDs blocked this combination before, retry after updating.

- The merger assigns unused IDs to colliding images and updates the matching title animation references. Song PV IDs and the save format are unchanged. Incompatible content still reports a conflict.
- Fixed a false rejection when Files on iPhone or iPad returned two paths to the same folder. Foreground conversion keeps the screen awake and shows which video is being processed.
- **Test coverage**　On an M4 iPad, adding Electric Angel to ten packs, then adding the PJSK movie pack, showed 11 and 12 packs ready. Removing both restored the original ten selections. On Mac, both selection orders produced identical hashes for all 889 files and the same save profile ID. Testing stopped at launch readiness. Full songs and score writes were not retested.

## [0.3.0b10](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b10) · High song IDs, save profiles and chart fixes

**Compatible song mods can keep their original IDs above 999.** When a library grows past 300 songs, extra tracks keep their best scores, maximum combos and completion rates in a separate file. The original save table stays the same size.

- **Missing a score after switching mods?** Restore the same packs, chart versions and difficulty. Changing selection order keeps the same records. A different combination or a replacement chart can select a separate save. Back up your saves and original packs before updating.
- **Completion rates** below 1% now display correctly in song selection. A saved 0.24% could previously appear as 4.00%. You do not need to replay the song.
- **STRIKE 3 (PV 1380)** fixes a backwards lyric event in the two identified HARD and EXTREME chart files from EdenDarkPack. Notes and judgment timing are unchanged. If you have the older 24-song subset, reconvert the full original pack to include this song. Enable only one version at a time.
- **Test scope** on an M3 Max Mac with JP 1.0.9 included two sampled libraries of 320 and 321 songs. In an isolated test profile, Worlders retained 766,070 points and 101.11% after restarting and switching back. STRIKE 3 scored 501,310 points and 101.16% in the other profile. Release builds discard AutoPlay scores. iPhone and iPad builds passed compilation. Full-song device tests are pending.

Packs with custom gameplay, Windows plugins or conflicting song IDs still need separate compatibility work. Scores lost in older versions cannot be recovered automatically.

## [0.3.0b9](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b9) · Visual style selection and pipeline warm-up

Choose **Game Settings → Visual style** in the launcher and start the game. In the in-game output menu, an arrow links the active style to the checked style for the next game launch. Switching styles preserves resolution, frame rate, MetalFX and HDR. Benchmark settings stay locked during a run.

| Style | Devices | Appearance |
| --- | --- | --- |
| MEGA39’s | Mac, iPhone, iPad | Original cel shading and character materials |
| Future Tone | Mac, iPhone, iPad | The game's alternate character shading with more pronounced highlights on hair, clothing and skin |
| Future Tone HD | Mac only | Future Tone characters with higher-resolution stage textures for Ghost Rule |

The first time you choose **Future Tone HD**, select `stgpv266.farc` from your Steam copy when prompted. You can also place the verified file beside the Mac app. The installer does not include it. The higher-resolution stage textures currently apply to Ghost Rule only. Other songs use Future Tone character materials with their existing stages. If verification fails, the original stage remains available. A mod for the same stage takes priority.

Mac prepares 153 Metal pipelines in the background, including two previously created on demand near the opening and 103 seconds into Ghost Rule. This update also adjusts fill light in shadowed areas of the character and optimizes the depth-of-field shader. All styles use this project's Metal renderer. Exact visual parity with the PC game is unverified.

[Read the M3 Max full-screen test with audio](Reports/GHOST-RULE-STYLES-0.3.0b9.md#english) · [Downloads and checksums](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b9)

## 0.3.0b8 · GameBanana mod catalog

On iPhone, iPad and Mac, open **MOD Manager → GameBanana** to go directly to the [Mega Mix+ mod list](https://gamebanana.com/mods/games/16522). Select a mod to view the author's page. Existing mods, game resources and saves need no migration.

Mac users on 0.3.0b7 can use the automatic delta update or install the full DMG. On iOS and iPadOS, sign the full IPA using the same identity and app ID as before and install it over the existing app.

[Download 0.3.0b8](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b8)

## 0.3.0b7 · Mac 4K output and high-refresh rhythm UI

- **4K Output (Experimental)**　On a supported Mac with a 4K display, select internal 1080p and SDR, disable Low Power Mode, then turn on 4K Output in the experimental settings. MetalFX Spatial scales 1920×1080 to 3840×2160. The window size is a separate setting.
- **120 Hz notes and UI (Experimental)**　On a 120 Hz display, flying notes, target rings and timing hands can update between main frames. The song clock and judgment timing stay unchanged. Static screens and sections without moving notes do not generate duplicate frames.
- **Rendering and loading**　Reduced trails along moving edges and added three pipelines to warm-up. The lightweight presets offer original resolution or 720p and can restore your previous settings.
- **iPhone and iPad**　Choose original resolution or internal 720p. MetalFX Spatial scales up to 1920×1080. This build adds the iPhone ProMotion declaration. On a 120 Hz display, enable the experimental 120 Hz notes and UI option in the launcher graphics menu. Use native 60 FPS and SDR with Low Power Mode off. Full-frame interpolation stops during rhythm gameplay. Low Power Mode suspends the extra note updates.
- **Mod manager**　Fixed a background download-list refresh that kept the closed screen in memory on both platforms.

In a full foreground Ghost Rule EXTREME AutoPlay run on M3 Max at internal 1080p and 4K output with full-frame interpolation off, main frames were produced at 60.00 FPS. Actual presentation including note updates rose from 102.35 to **111.09 FPS**. Intervals over 20 ms fell from 771 to 394, while the worst interval grew from 30.40 to 37.49 ms. Sustained 120 FPS remains a target. Some scenes still draw fewer than 60 distinct 3D frames per second.

On a physical M4 iPad Pro, Ghost Rule EXTREME completed with 715 COOL, PERFECT and 101.21%. With MetalFX scaling 720p to 1080p and high-refresh notes enabled, 18 in-song display readings ranged from 60.0 to 90.5 FPS, with a median of 78.1 FPS. These are samples, not a full-song average.

[Download 0.3.0b7](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b7) · [Test notes](Reports/RELEASE-0.3.0b7.md)

## 0.3.0b6 · iOS and iPadOS rendering and concurrency fixes

- Prewarm 39 Metal pipelines in the background, reuse identical shader constants and skip depth and stencil attachments only when the entire pass can omit both. Two character material variants now get fill lighting that preserves highlights.
- Fix five data races involving GPU completion, display timing, warm-up settings, submission thread identity and presentation counts. Reject stale requests after suspension and preserve the native frame-rate preference when switching frame generation.
- Map presentation timestamps to the current session and prevent late GPU callbacks from overwriting newer timing data.

**Validation**　Before the concurrency fixes, an M4 iPad completed Ghost Rule EXTREME twice at 720p with MetalFX output at 1080p. Presented FPS averaged 59.66 and 59.46. The final IPA passed the build and focused concurrency checks. A full-song device rerun is pending. Improved frame pacing has not been established.

**Installation**　Back up saves, sign the IPA with the same team and application ID, and install over the existing app. Mac retains the b5 rendering behavior. Mac b5 users can install the signed delta through the updater. The full DMG is also available. Packages exclude XCI files, keys, the game resource library and personal saves.

[Download 0.3.0b6](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b6)

## 0.3.0b5 · Mac graphics and character lighting

In the Mac launcher, open **Quality → PC graphics (experimental)** and select **Future Tone · 900p → 1080p MetalFX**. On supported displays and hardware, choose a mode under **900p upscaling**. The selection takes effect the next time you start the game.

- **MetalFX Spatial** upscales the 3D scene before notes and menus are drawn. Try this mode first if fast motion leaves trails.
- **Temporal (experimental)** uses same-frame depth and estimated motion on supported Macs running macOS 14.4 or later. It falls back to spatial upscaling when usable depth is unavailable.
- **Adaptive 810–900p (experimental)** adjusts scene resolution under sustained GPU load while keeping the UI target at 1080p. This build also reduces repeated depth buffer allocations and warms up more rendering pipelines.
- Updated Future Tone skin lighting reduces gray shadows under blue lights and excessive redness in warm light. An optional, verified Steam stage file (`stgpv266.farc`) can be selected for Ghost Rule. The file is separate from the app and is optional for the character lighting changes.

**Test coverage**　An M3 Max ran Ghost Rule on EXTREME in the foreground with AutoPlay, 900p Temporal → 1080p, the HD stage, SDR and a native 60 FPS target. Over 201.40 seconds, presented frames averaged 59.92 FPS. P95 and P99 were both 16.67 ms, with a maximum interval of 25.00 ms. This run preceded the last skin adjustment. After that change we checked the PVs for 39 Music!, Love Is War and Ghost Rule. A brief flash in Ghost Rule still clips highlights in the final composite.

**Updating**　Mac build 4 can download a signed delta through the launcher. Other versions can use the full DMG. The accompanying unsigned IPA keeps the previous mobile rendering assets. The new graphics options are Mac-only. Existing iOS users can skip this update if they only want these options.

### Mobile priorities

- **iOS / iPadOS**　Check note clarity and rapid touch input with 720p scenes upscaled to 1080p. Compare long frames, memory use and thermals on M1 and M4, then check skin lighting on original and modded characters under cool and warm stage lights.
- **[Android](https://github.com/HachiMiku39/pjdv_mega39s_android)**　Improve Vulkan pipeline warm-up and cache handling after driver updates. Compare 720p and 1080p in the same song, difficulty and gameplay mode on Adreno, Mali and both foldable displays. Track internal resolution, presented FPS and P95 / P99 frame times separately.

These mobile items are plans for future builds.

## 0.3.0b4 · Import an XCI and keys from one folder

On iPhone or iPad, open **Game resources → Import XCI and keys from one folder**, go into the folder containing your files, then tap **Open** in the top right. On first import, a folder with one XCI and one key file starts importing immediately. An existing saved key file takes priority. When the folder contains multiple XCIs, PJDV asks you to pick one.

If the files are in different locations, select them separately with **Import XCI** and **Choose / replace prod.keys**. You can select the XCI first and cancel and reopen the key picker. The resource screen keeps the selected XCI until you supply the keys.

## 0.3.0b3 · File import on iPhone and iPad

Open **Game resources**, select **Choose / replace prod.keys**, then **Import XCI**. The resource screen shows the result when Files returns. You can cancel and reopen either picker. If a provider shows the file in grey, use the corresponding folder option and select the file inside the app.

An M4 iPad Pro completed a fresh import of a 42.72 GB XCI and reached the title screen after relaunch. An A16 iPad simulator passed cancel-and-reselect tests for both file types. The reported M1 iPad running iPadOS 18 still needs confirmation. [Release notes](Reports/RELEASE-0.3.0b3.md#english) · [Validation report](Reports/IOS-IMPORT-20261210.md#english)

## 0.3.0b1 · Ghost Rule full-song benchmark

Open **Home → Experiments → Performance test → Start test**. The app selects the highest available Ghost Rule chart in your library and plays it through to the results screen using AutoPlay and a temporary save. After a first import, turn AutoPlay off and play normally until the game creates a save. Keep the game in the foreground. The benchmark starts at the device’s highest available internal 3D resolution and targets native 60 FPS.

- **Graphics recommendations** use both stage and displayed FPS and the slowest continuous five seconds, including the end of the song. Going into the background, incomplete sampling or high temperature triggers a retest prompt. If the report recommends a lower resolution, you can retest from the results screen. Cancelling preserves the last valid recommendation.
- **Results and exit.** The benchmark now detects when the game enters its results screen. Choosing **Cancel performance test** during the song also releases the temporary save and returns to the launcher. Regular scores and graphics settings are preserved. If you open the test panel during resource checks, **Start test** becomes available as soon as the checks finish.
- **iPad updates** recognize previously processed XCI and key files across installations. Migrating an old import record can require one verification. On the second installation, the M4 recognized the existing files in 3.2 seconds and skipped rereading 41.95 GB.

Both devices ran the EXTREME chart from the Japanese 1.0.9 game in the foreground before release. Over the final 201.3-second sample, the M4 iPad displayed **59.76 FPS** at internal 720p with 1080p MetalFX output and qualified to keep 720p. The M3 Max displayed **59.71 FPS** at native 1080p. Two of its three runs had a P95 frame interval of 25 ms, prompting a 720p retest. The release notes cover long frames, cancellation on a full disk and shader differences in the public update. [Full results and release notes](Reports/RELEASE-0.3.0b1.md#english)

**Install.** Earlier versions of the launcher check for IPA or DMG attachments. Download the update ZIP for your platform manually from GitHub Releases. The offline tools take your **original 0.2.0 build 1 DMG or unsigned IPA** as input. On Mac, extract the ZIP and open `Update-PJDVM39-Mac.command`. For iPhone or iPad, generate the IPA on your computer, sign it with your existing app identifier and identity, and install it over the previous version. [Download 0.3.0b1](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b1)

## 0.2.3 · build 9

**Graphics and frame pacing.** iPhone and iPad offer the original scene resolution or internal 720p. Mac also offers internal 1080p. iPhone and iPad output is capped at 1080p. Compatible Macs can opt in to experimental 4K output. The Mac window can independently use 720p, 1080p, 1440p, 2160p or Match Display. Enable MetalFX, PV frame interpolation and 120 Hz notes and UI under Experiments.

On the same 84-second stretch of Ghost Rule EXTREME, the M3 Max rendered the stage at 59.84 FPS at 720p and 59.69 FPS at 1080p. With high-refresh notes on, the OS presented 111.27 and 111.14 FPS respectively. Character, stage, depth and antialiasing passes were verified at 1920×1080. [Image comparison](Reports/0.2.3/character-720-vs-1080.png) · [Measurements and limitations](Reports/RELEASE-0.2.3.md#english)

**Install.** Download the offline update ZIP for your platform. On Mac, run Update-PJDVM39-Mac.command and select your original 0.2.0 build 1 DMG and an output directory. For iPad or iPhone, run the command below with Python 3.9 or later, then sign the resulting IPA using your existing application identifier and signing identity. Both updates use the original build 1 file. [Download 0.2.3](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.2.3)

```sh
python3 pjdv_ios_update.py /path/to/build1-unsigned.ipa PJDVM39-0.2.0b1-to-0.2.3-iOS-host-update.zip /path/to/PJDVM39-0.2.3-iOS-unsigned.ipa
```

## 0.2.2 · build 8

With **Game Settings → Game font → Google Sans** enabled, the MORE MORE JUMP! wardrobe now displays all of 花里みのり (Hanasato Minori) in the bundled Noto Sans CJK font and shows the final character of 日野森雫 (Hinomori Shizuku). On Mac, we checked both names and the song title 愛Dee / 爱Dee in Simplified Chinese with MORE MORE JUMP! and X Song Pack active together. Existing font caches can be kept during the upgrade. [Mac screenshot comparison](Reports/RELEASE-0.2.2.md#english)

### Updating to 0.2.2

Download the ZIP for your platform from the release page. The 0.2.1 update checker only recognizes IPA or DMG attachments, so download this update manually. Both tools require Python 3.9 or later and your **original 0.2.0 build 1 package**. Use that original file even if you already have 0.2.1 installed. [Download 0.2.2](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.2.2)

**Apple Silicon Mac.** Extract `PJDVM39-0.2.2-macOS-update-from-b1.zip`, open `Update-PJDVM39-Mac.command`, then choose the original build 1 DMG and an output folder. Quit the previous version and open the generated `PJDVM39-0.2.2.app`. Alternatively, run this command in the extracted folder, choosing a new output path.

```sh
python3 pjdv_macos_update.py "/path/to/PJDVM39-0.2.0b1-macOS.dmg" "/path/to/PJDVM39-0.2.2.app"
```

**iPhone or iPad.** On a computer, extract `PJDVM39-0.2.2-iOS-update-from-b1.zip`, leave the inner patch ZIP intact, and run this command from the extracted folder. Supply the original unsigned build 1 IPA. Back up your saves, then sign the new IPA with the same app identifier and signing identity as your existing installation and install it in place.

```sh
python3 pjdv_ios_update.py "/path/to/build1-unsigned.ipa" PJDVM39-0.2.0b1-to-0.2.2-iOS-host-update.zip "/path/to/PJDVM39-0.2.2-iOS-unsigned.ipa"
```

For a first installation or a different base package, use your own game copy and follow the local build guide. [Build requirements](BUILDING.md)

### Importing mods

Import the MEGA39’s base game first. In **MOD Manager**, choose **Add ZIP or RAR**, or place an extracted mod folder in the app’s `mods/` directory and tap the package name in the manager. On iPhone and iPad, use **Files → On My iPhone/iPad → PJDV M39 → mods**. On Mac, you can also select a folder on an external drive.

The app checks the files and converts supported resources locally. Select one or more ready packages and tap **Load**. Supported inputs include data-only RomFS overlays for the Japanese game, prepared packages, and supported PC costume and song formats. The manager names required Windows plug-ins. Single-volume ZIP, RAR4 and RAR5 archives are supported. For 7z, split or encrypted archives, extract the files first and select the main mod folder.

Open **MOD Manager → GameBanana** to browse the [Mega Mix+ mod list](https://gamebanana.com/mods/games/16522). Select a mod and choose **Manual Download → Download** or **Diva Mod Manager · 1-Click Install** when the author offers it. The app saves the archive and tries to install it. Select the ready mod and tap **Load** to enable it. Open **MOD Manager → Mod Files** to see each archive's name, size and download date, reinstall it, export it, or delete the download. Installed mods remain playable after you delete their archives. [Download and installation tests](Reports/RELEASE-0.2.0b6.md#downloads-and-display)

**On Mac**, the app opens a centered window with a 1920×1080-pixel content area. On a 2× Retina display this is 960×540 points, plus the title bar. The window scales down at 16:9 if the desktop has less room.

Final game output is capped to the current display’s physical pixels for standard scaling, MetalFX, and desktop matching. Moving the game to a smaller display updates the effective size in the quality menu and the on-screen output indicator. Moving it back restores the selected preset. A 3840×2400 display can show up to 3840×2160 of 16:9 game content. The default remains 1920×1080.

### Previous releases

#### 0.2.1 · build 7

The mod installer shows file names and destinations during extraction, followed by conversion progress. When installation finishes, choose **Back** to return to the list. If a mod requires a Windows plug-in, the installer names the DLL. [Download 0.2.1](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.2.1)

On an M3 Max Mac, we installed Racing Miku 2024 from the author’s ZIP, equipped it in the wardrobe and saw it on stage in “Ai Kotoba” (NORMAL). The iPhone 18 Pro simulator also passed the install, Windows plug-in rejection and return-to-list checks. Testing on physical iPhones and iPads is still pending. [Test results and screenshots](Reports/RELEASE-0.2.1.md#english)

##### Updating to 0.2.1

Both offline update ZIPs use your **original 0.2.0 build 1 installer**. If your device is already on build 6, use the original build 1 file to generate 0.2.1 directly. You can keep build 6 installed during this step. The update checkers in builds 1 and 6 only recognize direct IPA or DMG assets, so download the ZIP for your platform from the release page. [0.2.1 release](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.2.1)

**Apple Silicon Mac.** Extract `PJDVM39-0.2.1-macOS-update-from-b1.zip`, open `Update-PJDVM39-Mac.command` and choose the original build 1 DMG and an output folder. The updater requires Python 3.9 or later. After it creates `PJDVM39-0.2.1.app`, quit the running version and open the new app. You can also run the command below from the extracted directory. An unmodified build 1 `.app` also works as the first argument. Choose a new output path.

```sh
python3 pjdv_macos_update.py "/path/to/PJDVM39-0.2.0b1-macOS.dmg" "/path/to/PJDVM39-0.2.1.app"
```

**iPhone and iPad.** Extract `PJDVM39-0.2.1-iOS-update-from-b1.zip` and keep the inner update ZIP intact. On a computer with Python 3.9 or later, run the command below from the extracted directory with your original unsigned build 1 IPA. Back up your saves, sign the resulting IPA with the same identity and application identifier as your current installation, then install it over the existing app.

```sh
python3 pjdv_ios_update.py "/path/to/local-build1-unsigned.ipa" PJDVM39-0.2.0b1-to-0.2.1-iOS-host-update.zip "/path/to/PJDVM39-0.2.1-iOS-unsigned.ipa"
```

**First installation or missing base package.** Follow the build guide to prepare the local inputs from your own game copy. [Local build guide](BUILDING.md)

**0.2.0 build 6 · November 25, 2026**

Large mod combinations can now keep both song lists and their cover art while adding more costumes. An M3 Max Mac loaded **13 model packs and 2 song packs** together. The combined game data contained **49 added costumes and 34 added songs**. [Build 6 release](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.2.0b6) · [Validation and wardrobe screenshot](Reports/RELEASE-0.2.0b6.md#english)

- Hinomori Shizuku was equipped in the “Ghost Rule” wardrobe and still appeared at song select after a normal restart. The combination used its own save, and the original save checksums were unchanged.
- The adapted X Song Pack 1.21 and Tonny’s pack contributed 32 and 2 songs respectively. All five cover indexes retained entries from both packs. The full set of 34 songs was verified in the database. The hands-on test sampled the wardrobe and song select.
- In build 6, the last character in 日野森雫 appears as a square with Google Sans enabled in Simplified Chinese. Version 0.2.2 fixes this issue. The model and portrait render correctly. Testing this 15-pack combination on physical iPhones and iPads is still pending.

**0.2.0 build 1 · November 25, 2026**

This release updates mod import, costume combinations and in-game fonts. It also fixes the upside-down scene in “Calc.” with the adapted X Song Pack.

- **Models.** Five of the six original GameBanana model archives passed import. Install Racing Miku 2024 and 2025 directly from their authors’ ZIPs and enable them together. Each keeps its own costume and hair. Rekka Kohane from Sekai Mini Pack 7 appeared on stage in “Ai Kotoba” in the iPhone simulator.
- **Songs.** The three original song archives tested still require adaptation. A developer sample played the Wonderlands×Showtime cover of “Miracle Paint”. “Hajimari no Mirai (Ergo ver.)” completed its full 4:20 HARD chart. The report lists the original import results, missing resources and authors’ download pages. [Nine-archive test report and screenshots](Reports/RELEASE-0.2.0b1.md#english)
- **Fonts.** Select **Game Settings → Game font → Google Sans** for lyrics, costume names and song titles. Regional Noto Sans CJK glyphs supply Chinese, Japanese and Korean characters. The original game font is the default. [Missing-glyph comparison in “Calc.”](Reports/images/release-0.2.0b1/calc-lyrics.png)

**0.1.5 build27 lightweight preview · November 25, 2026**

Choose **Quality → Internal 1080p Rendering (Experimental)** in the launcher. It defaults to off, takes effect when the next game session starts, and can be set independently of output resolution and MetalFX. The main character and stage targets render at 1920×1080. Shadows and bloom retain their original resolutions.

On an M3 Max running the iPad Pro simulator, sampled shots from “Hand in Hand”, “Love Is War”, “Ghost Rule” and “39 Music!” rendered at 1080p through character and depth passes, tone mapping, FXAA and final composition. The character viewport in the “Love Is War” opening increased from 960×540 to 1920×1080. A roughly 45-second “Ghost Rule” EXTREME gameplay sample averaged 60.00 displayed FPS with a 19.37 ms P95 frame interval. Sustained performance and thermals on physical phones and tablets still need testing.

[Download build27](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b27) · [Four-song test and image comparison](https://github.com/HachiMiku39/pjdv_mega39s_ios/blob/v0.1.5b27/Reports/INTERNAL-1080P-20261125.md)

**0.1.5 build26 lightweight preview · November 25, 2026**

- Opening shots in “39 Music!”, “Hand in Hand” and “Teo” now draw characters at 1280×720, up from 880×495 with the verified stock Japanese v1.0.9 assets. Automatic enables this on Apple GPU family 9 and later. Players can also choose High Quality in the launcher.
- High Quality reduces motion trails in “Hand in Hand” and “Teo”. Short simulator samples measured about 60 FPS in “Hand in Hand” and 55.7 FPS in “Teo”. Keep Automatic if you prefer the original PV update cadence for rhythm play.
- Enumerating layered resource directories takes less time. “Hand in Hand” still takes about 16.4–17.2 seconds from confirmation to a clearly visible stage. “Love Is War” played through to the end, with characters in the opening shot still drawn at 960×540.

[Download build26](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b26) · [Screenshots, loading and stress tests](https://github.com/HachiMiku39/pjdv_mega39s_ios/blob/v0.1.5b26/Reports/RELEASE-build26-20261125.md)

**0.1.5 build25 lightweight preview · November 21, 2026**

- When two windows import an XCI into the same destination, the second import reports that the directory is busy. Concurrent requests for the same Mod combination reuse the completed cache.
- Fixed missed wakeups and premature worker startup when resuming after a failed exit. Controller snapshots now have unique sample numbers across concurrent readers.
- Metal now waits for the relevant presentation callback before releasing frame resources during display pacing changes, shutdown and frame drops. Late callbacks preserve newer frame timestamps.
- Fixed the concurrent launch issue found in the source audit. While one window prepares a game, another window cannot take over its input or clear its temporary save. Launch can be retried if the native thread fails to start.

On an Apple Silicon Mac, the game started twice from the resource screen. During the first run, output switched from 2048 × 1152 to 1280 × 720 as submitted frames increased from 428 to 761. After process termination and relaunch, the game retained 720p and submitted 357 frames. Both runs entered nnMain and started the 48 kHz stereo audio engine.

On the 11-inch iPad Pro (M5) simulator, AutoPlay completed “愛言葉” in Arcade mode on NORMAL using an isolated save. The result was PERFECT with 296/296 COOL and 100.71% completion. Notes, stage and lyrics continued through mid-song native 60 → 30 → 60 FPS and 1080p → 720p → 1080p switches, with nonzero Core Audio buffers. The ordinary save directory was empty before and after the song. Confirming save and exit in the game menu returned to the launcher. Audio renderer, audio output, open file, directory and mount counts returned to zero. Starting again in the same process restored the copyright screen and nonzero audio output.

The full song was played by AutoPlay on the simulator. Physical iPhone and iPad touch judgement, audio/video sync, sustained frame rate and thermals still need device testing. Audio was checked through buffer data.

[Download build25](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b25) · [Test results and known issues](https://github.com/HachiMiku39/pjdv_mega39s_ios/blob/v0.1.5b25/Reports/RELEASE-build25-20261121.md)

**0.1.5 build24 lightweight preview — November 19, 2026**

- Redesigned launcher: a wide-window sidebar, character artwork and start action, resource status, grouped game settings and experiments. Narrow windows use one column. System light/dark appearance and five UI languages are supported.
- Uses a native Liquid Glass start button on supported systems and compatible controls on older systems. Reuses the existing artwork without repainting. Import, Mods, language, AutoPlay and game-session rules are retained.
- Mac/iOS Release builds pass; the captured Mac launch log has no constraint conflict or crash. **The preview connection failed, so no screenshot was captured. Resize/theme visuals and button interaction remain unqualified.** This round does not add game graphics, FPS or physical-device acceptance results.

[Download build24 lightweight preview](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b24) · [Changes and validation scope](Reports/LAUNCHER-UI-20261119.md)

**0.1.5 build23 lightweight preview — November 19, 2026**

- The launcher checks GitHub for updates. Mac supports signed delta updates. iPhone and iPad offer a download link for the complete IPA. Offline play stays available.
- Every Apple Silicon Mac can manually select desktop-pixel or window-pixel 1:1 output while retaining 16:9. This matches the final output surface using ordinary scaling; **the internal 3D scene is not rendered natively at desktop resolution**. Conservative defaults, M1/M2 advanced-effect restrictions and mobile resolution caps remain.
- Resource preflight runs off the main thread. Bundled shader checks run fully once per process and then reuse success; external resources are rechecked. Repeated shader-preflight median measured about 168.67 ms → 0.0032 ms. **This is not a full-song loading or FPS improvement measurement.**
- Mac/iOS Release builds and update, display-policy and shader-validation tests pass. M3 Max checks covered live GitHub access, window/full-screen behavior and output-mode round trips. No M1/iPad device or full-song performance qualification was performed this round.

[Download build23 lightweight preview](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b23) · [Implementation and validation boundaries](Reports/UPDATE-DISPLAY-20261119.md)

**0.1.5 build22 lightweight preview — November 8, 2026**

- Fixes integrated Handheld availability and operation-mode gating behind native Touch Play animations without judgments. With AutoPlay off and the host pad hidden, native simulator taps score and Catch the Wave EXTREME drags produce 14560 SLIDE points.
- Missing `complete.json` now identifies the affected path and offers recovery without bypassing validation. **Base import needs only XCI + prod.keys; bundled DLC is imported with the base. Mods use a separate entry and require a complete base first.** No separate DLC files or manually created JSON are required.
- Updates import explanations in all five UI languages and retains original XCI, existing resources and saves. Reports distinguish simulator observations from pending physical-device multitouch, prolonged timing and internal graphics-equivalence acceptance. No new graphics features or universal MOD compatibility are claimed.

[Download build22 lightweight preview](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b22) · [Release scope](Reports/RELEASE-build22-20261108.md) · [Touch evidence](Reports/TOUCH-PLAY-20261108.md) · [Import/recovery guide](Reports/IMPORT-COMPLETION-20261108.md)

**Installation:** Re-sign the unsigned IPA with your own valid signing. The arm64 Mac DMG is ad-hoc signed, not notarized. Lightweight installers/source only; no game/MOD payloads, keys, saves or development profiles. Back up saves and update in place to retain resources.

**Inherited build21 features and limits — November 1, 2026**

Adds in-App ZIP/folder recognition and conversion for supported resource-only PC models and conventional movie-song packages, beyond the exact Leo/need 1.0.2 sample. Includes streamed USM/VP9 conversion with a bounded software fallback. Fixes paired CJK lyric atlases, independent song-list composition, incorrectly rejected fractional timebases and Cosmos’ 1916-pixel video-loading crash. Folder copies prefer independent APFS clones where supported, otherwise bounded copying; verification, cancellation and rollback remain.

MOD Manager → Add ZIP/folder → Convert → select available packages → Load. Failure retains the previous configuration; load with none selected to restore the original game. Lightweight unsigned IPA and ad-hoc-signed Mac DMG only: no game/MOD payloads, XCI, keys, saves or development profiles. Import your own assets; back up saves and update in place.

Raw Kimagure Mercy model and Tonny’s movie-song ZIPs received Mac samples. Complete developer-adapted Eden Heavy Metal/Rock registered 33 songs and four random EXTREME songs completed. **Eden IDs above 999 still need developer preparation; raw complete-pack import and universal MOD compatibility are not implemented.** The complete new import/composition/manual-play/normal-score/restart device flow remains unqualified. Windows DLLs, New Classics, complex real-time stages, Calc’s inverted shots and SPiCa’s crash remain limited. Generated Eden trial copies were cleaned; originals remain.

[Download build21 lightweight preview](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b21) · [Release scope](Reports/RELEASE-build21-20261101.md) · [Raw model/song evidence](Reports/NATIVE-RESOURCE-MODS-20261101.md) · [Eden samples/cleanup](Reports/EDEN-FULL-PACKS-20261101.md)

## Development validation history

**Complete Eden pack sampling and cleanup, November 1, 2026 — unpublished source candidate:** Complete developer-adapted Heavy Metal (14 songs / 37 charts) and Rock (19 / 35) folders were independently imported and combined inside the App. Four preselected random EXTREME songs completed. Fixed Cosmos' 1916-pixel client-video layout crash and an incorrectly rejected valid IVF timebase; all three platform targets built. **Developer ID preparation remains necessary; direct raw Eden-pack import is not complete.** Generated trial copies from this and the previous Eden round were deleted as requested, measuring about 38.22 GB reclaimed while retaining original Mods, XCI, saves and evidence. [Bilingual results, screenshots and cleanup scope](Reports/EDEN-FULL-PACKS-20261101.md)

The following entries retain their original dated version status. “Local candidate / public installer remains build19” describes that historical stage; the 0.2.2 section above describes the current release.

**Eden single-song composition, November 1, 2026 — unpublished source candidate:** One developer subset each from Beginner, Catchy Pop and Vibes was independently converted inside the App and enabled together. HARD/HARD/EXTREME completed with 686/607/665 COOL in disposable AutoPlay saves. Missing Chinese glyphs and independent playlist collisions were corrected; jackets, sampled subtitles and cold-launch selection were checked, and ordinary-save hashes stayed unchanged. **Temporary IDs 800–802 do not establish complete raw Eden import; persistent IDs, Core, module and 3D/Edit adapters remain pending.** [Bilingual evidence, screenshots and timing limits](Reports/EDEN-PLAYBACK-20261101.md)

**Eden and import storage audit, November 1, 2026 — local source candidate:** Found 15 PC Eden Project packages totaling about 14.65 GiB. Nine predominantly video-PV packs still exceed the native importer's 999 song-ID limit; the remainder needs model-registration, 3D or Core-capability work. Full checks preceded lossless sharing of 554 inactive test-media paths, reclaiming about 3.59 GiB on the development volume. Folder-import and converter copies now prefer independent APFS clones; cross-volume paths still stream. Original Mods, XCI, baselines and saves remain intact. **Unpublished; complete native Eden import is not implemented.** [Bilingual inventory, storage results and integration plan](Reports/EDEN-STORAGE-20261101.md)

**Broader native resource-MOD import, November 1, 2026 — local source candidate after build20:** Newly downloaded GameBanana samples Kimagure Mercy Miku Module 1.1 and Tonny’s Song Pack 1.2 were converted from raw ZIPs and combined inside the Mac App, without a computer-premerged overlay. The model's name, portrait, equipment and Ai Kotoba 3D gameplay were sampled. Let's Drop Dead / くたばろうぜ EXTREME completed with 642 COOL / 642 combo in a disposable AutoPlay save. Adds streamed VP9 conversion with a bounded software-decoder fallback. The scope is supported resource models and conventional movie-only FT songs; complex 3D stages, New Classics, code plugins and unknown layouts still need adapters. **This is an unpublished source candidate, not universal MOD support; public build20 does not contain this expansion. Physical-device import and human synchronization remain unqualified.** [Bilingual scope, measurements and validation](Reports/NATIVE-RESOURCE-MODS-20261101.md)



**Catch the Wave background fix, November 1, 2026 — local candidate:** Reproduced on iPhone Air at 1080p with HDR off and no MODs. The movie producer and postprocess chain used different active-region origins. The shared NVN→Metal path is corrected; device PV backgrounds display again, including playback/retry and sampled Spatial/HDR output. The Simulator has not been redeployed; this does not establish all-song compatibility or sustained performance. The public installer remains build19. [Bilingual evidence, validation limits and screenshots](Reports/CATCH-WAVE-VIDEO-ORIGIN-20261101.md)

**Native raw-PC model import, October 31, 2026 — local candidate:** The App can recognize, convert and cache the exact Leo/need Module Pack 1.0.2 ZIP/folder, then let the player select and load it without Python or Xcode. DLC registry overrides causing missing portraits were corrected; Ichika was equipped and played Ai Kotoba in the Simulator. Other raw models/versions/songs still need adaptation; this is not universal PC-MOD support. The public installer remains build19. [Bilingual implementation, measurements and screenshots](Reports/NATIVE-PC-MODEL-IMPORT-20261031.md)

**Local MOD inventory and loading work, October 31, 2026 — local candidate:** All 50 local folders are classified separately as gameplay samples, offline checks, conversion conflicts or unported Windows/New Classics dependencies. New gameplay samples cover four models and ten video-song packages, plus lyrics/alternate vocals. Single-package preparation no longer repeats its resource checks: median **118.45→60.52 ms for this phase**, not a 49% whole-song loading improvement. A bounded offline USM/VP9→MP4 helper is included; automatic in-App conversion of raw PC packages remains unfinished. Developer results stay in reports, outside the player manager. The public installer is still build19. [Bilingual package matrix/screenshots](Reports/LOCAL-MOD-MATRIX-20261031.md) · [Loading measurements, changes and next steps](Reports/LOADING-OPTIMIZATION-20261031.md)

**Native multi-MOD loading and recovery, October 31, 2026 — local candidate:** Independently select converted packages and tap Load; the App merges them and commits the configuration only on success. Failure/cancellation retains the previous configuration. A damaged manifest is isolated without hiding healthy packages. Full file re-verification can detect same-size corruption in large media. The local Simulator completed a five-package combination, one equipped model from each model pack, and Ai Dee NORMAL (458 COOL / 458 combo in a temporary AutoPlay save). **Raw-PC conversion, manifest v2, upgrade/save migration and New Classics remain pending; the public installer is still build19.** Player installation/recovery takes priority over further graphics experiments. [Bilingual report, screenshots and next acceptance gates](Reports/MOD-NATIVE-MULTISELECT-20261031.md)

**Native prepared-package import, October 30, 2026 — local candidate:** On the M4, a ZIP completed extraction, full inventory/hash verification and registration in the selectable list. Duplicate import did not overwrite content; the source ZIP and current selection were preserved. A system-path alias false rejection was corrected. This accepts already converted packages; raw PC MODs still need adaptation. No new installer has been released. [Workflow and acceptance](Reports/MOD-APP-WORKFLOW-20261029.md)

**Historical five-package validation, October 30, 2026 — local candidate:** X Song and all four model packs run in one prepared combination with 17 remapped module entries. One model from each pack passed name/portrait/equipment checks. Ichika completed 39Music EXTREME with 771 COOL / 771 combo; normal save hashes remained unchanged. F2nd's SPiCa still crashes and three Charts packs require New Classics gameplay. **General in-App raw-PC conversion and arbitrary multi-selection/merging are unfinished; a prepared five-pack trial is not universal compatibility.** [Bilingual report/screenshots](Reports/MULTI-MOD-VALIDATION-20261030.md) · [No-Xcode workflow and conflict handling](Reports/MOD-APP-WORKFLOW-20261029.md)

**Combined MOD and foundation research, October 29, 2026:** A local M4 candidate loaded X Song + LeoNeed together. Ichika's name, portrait and equipped model worked; Ai Dee NORMAL completed with 458 COOL / 458 combo, and normal save hashes remained unchanged. Gameplay captures showed about 42 FPS, not stable60. Only this prepared combination was tested; arbitrary multi-selection and New Classics gameplay are not integrated. [Combination report/screenshots](Reports/COMBINED-MOD-TRIAL-20261029.md) · [New Classics / MikuMikuSwitchPlugin research](Reports/NEW-CLASSICS-FOUNDATION-20261029.md)

**M4 hardware MOD sampling, October 29, 2026:** Five packages completed their selected model/song tests. F2nd Song still crashes at SPiCa startup and is quarantined; three Charts packages still require New Classics. Ichika's incorrect name and missing bottom portrait were corrected. This is a local research candidate, with no new installer release. [Bilingual report and screenshots](Reports/MOD-IPAD-VALIDATION-20261029.md)

**Build 19 lightweight preview, October 29, 2026:** Adds an in-app GameBanana browser, streamed ZIP extraction/CRC validation and download retry. Two actual downloads were imported by the App and remain inactive. Offline converters were used for isolated model/song trials; Electric Angel NORMAL completed, as did X Song's Strangers and Umiyuri Kaiteitan. **Only selected model/song samples were tested; compatibility is not universal. Calc's inverted MV remains unresolved, and X Charts' New Classics mechanics are not integrated.** [Report and screenshots](Reports/MOD-DOWNLOAD-CONVERSION-20261029.md) · [Local converters](Tools/pc_mods/README.md)

**Historical Build 18 verification, October 25, 2026:** The launcher now offers MOD Manager (Experimental) for structural inspection and source registration of ZIP/ZIP64 or extracted folders. Extract 7z/RAR first. MODs are not copied, extracted or loaded. Mac UI flows and all three platform builds passed; the iPad device entry remains untested.

**Retained build 17 improvements:** AutoPlay workload testing, hardware diagnostics and hot-switch recovery; see the final build17 section for measured scope. retains build 15's native Touch Play fixes for rapid repeated touches and out-of-order snapshots, plus layout editing for all 18 virtual controls. Adds an M4 device research path for ProMotion 60→120: the source game remains at 60 FPS, real and generated frames are counted separately, and actual drawable presentations are measured. Normal launches still default to native 60 FPS. Stage screens, hair outlines and rhythm-game timing under interpolation have not passed acceptance testing. Research mode no longer hides advanced resolutions or forces ordinary 1080p scaling; both real and generated frames can use MetalFX Spatial. **1440p and screen-matched output require an M3 or newer Mac/iPad with Apple GPU family 9+. iPhone and family 7/8 devices remain capped at 1080p in build 17.** The reported 40–50 FPS in “39みゅーじっく！” on M1 still needs testing on that device. Reduced power consumption through interpolation is not established.

An Apple Silicon compatibility-port research project for the **Japanese Switch v1.0.9** release of *Hatsune Miku: Project DIVA MEGA39’s*. The original ARM64 program runs through a Horizon service compatibility layer, with **NVN → Metal** graphics output.

**0.1.5, build 18 · validation preview · October 25, 2026.** Releases contain lightweight installers only, without game assets, keys or personal saves. Full packages are no longer produced automatically.

**Build 10 import changes, October 22:** the importer recognizes content belonging to MEGA39’s Title ID `0100F3100DA46000`. It no longer requires fixed NCA filenames, v1.0.9 resource fingerprints or exactly 27 DLC entries. CNMT metadata determines the update, the actual DLC set and complete language resources. Existing difficulties and costumes included in the imported content are unlocked. Unsupported language choices fall back to Japanese.

The runtime still uses the adapted JP v1.0.9 program; it does not execute arbitrary NSOs from a newly imported XCI. Removing import version restrictions does **not** establish runtime compatibility with every resource version or other regional executables. The launcher flags unknown resource versions as unverified. New imports record their contents in `game-content.json`; existing v1.0.9 folders remain supported. Separate ticket/TitleKey encryption needs further work. Missing required keys, conflicting updates and incomplete packages stop the import without modifying the source XCI.

[Historical build 19 preview](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b19) · [Build 18](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b18) · [Build 17](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b17) · [Build 14](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b14) · [Build 10](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5b10) · [Original build 7](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.1.5) · [Installation guide](#installing-021)

[Demo video on bilibili](https://www.bilibili.com/video/BV1KGni6YEZd/)

**Known compatibility gaps:** base v1.0.0 resources can be imported and reach rhythm gameplay, but their 3D PVs remain black and some help images are missing. JP v1.0.9 is the recommended resource baseline. macOS 11 is a deployment target, not a completed Big Sur/M1 hardware qualification. Presentation-rate accounting on the classic drawable fallback still needs verification.

## 0.1.5 changes and validation scope

- **Lower deployment requirements:** iOS/iPadOS 17.0+, Apple GPU family 7 minimum (the A14/M1 generation), including iPhone. iOS uses the standard Metal command-queue submission path. Build 10 lowers the Mac deployment target to M1/macOS Big Sur 11; actual older-system qualification remains pending.
- **Native touch and layouts, builds 15/16:** rapid reuse of a touch ID no longer merges a new press into an older touch. Cross-thread snapshots are published in revision order. All 18 virtual controls can be moved and scaled individually; shoulder buttons retain their aspect ratio. Layouts are saved per device profile. Turn off the virtual controller when testing native Touch Play so its button regions do not intercept touches.
- **Lower GPU tier, families 7/8:** first launch defaults to 720p/standard quality, with a 1080p output cap. HDR, ray tracing and 60→120 are disabled. MetalFX Spatial is offered according to actual device support. Lower-tier resolution and quality preferences are separate; old high-tier settings cannot bypass the cap.
- **Standalone simulator 30→60 experiment:** an iPhone 18 Pro/iOS 27.2 synthetic scene passed midpoint readback, on/off comparison, scene-cut, pause/resume and re-entry checks. With no MetalFX framework in that simulator, it uses an explicitly identified fallback algorithm. This is neither a real-game test nor qualification of Apple's frame interpolation. The standalone experiment requires iOS 26. A real-game interpolation research path exists from build 9, but its image quality has not passed acceptance testing; it remains unavailable during normal build 10/16 launches.

**This is a compatibility preview.** iOS, Simulator and Mac builds pass. A forced family 7 profile on the iPhone 18 Pro simulator displays the introduction, title and main menu at 720p/1080p. **Actual iOS 17, M1/A14 devices have not been qualified.** Stability on 4 GB devices, all-song performance, and HDR/RT regression on the revised iOS Metal 3 submission path remain unverified. A roughly 60 FPS simulator menu is not a performance measurement for older hardware.

## Recent improvements

- **Scenes and depth of field:** corrected alpha control flow in two fragment shaders and the NVN-to-Metal depth-range conversion. Sampled “39みゅーじっく！” shots regained cube surfaces, luminous rings, screen content and character focus. This does not establish complete lighting or all-song visual fidelity.
- **Loading:** the base game and 27 DLC packages share a native FARC/gzip decoding path. Content verification passed for 477,748 compressed entries. Benefits depend on each song's resources; instant loading for every song is not guaranteed.
- **Self-contained rendering dependencies:** lightweight packages include matching Metal shaders and reflection caches. Imported resources do not depend on the developer machine's cache directories.
- **Experimental iPhone support:** devices meeting Apple GPU family 7 requirements are eligible for the compatibility preview. Build 16 caps output at 1080p/60 FPS and hides 1440p, screen-matched and 120 FPS options. Phone and folding layouts were initially checked in the simulator.
- **Folding layouts:** expanded mode centers the game; closed mode uses landscape; tabletop mode separates the upper game area from the lower controller. Original proportions are retained, with system status indicators using the natural letterbox area. Simulator support is not qualification of physical folding hardware.
- **All virtual controls:** before starting the game, open **Virtual controls: size & position** on the launcher (called **Virtual controller layout** in build 16 and earlier). Resize and move any of the 18 buttons/sticks. Phone, tablet and folding profiles save separately; folding profiles have smaller default sticks.
- **Language matching:** selecting Japanese, Simplified Chinese or Traditional Chinese sets both host and game to that language. Finding an English string table does not establish complete English menus: this JP package mixes in Japanese menu images, so English and Korean choices are currently hidden. Previously saved selections for those languages fall back to Japanese. Some low-level diagnostics retain technical text.
- **Controller glyphs:** the physical controller type can select in-game glyphs. Xbox melody previews use **Y, X, A, B in up, left, down, right order**. PlayStation reuses the original symbol assets; arrow mode and existing input mappings remain intact. Diagnostic Xbox glyph selection on M4 iPad verified menu/settings footers, the YXAB preview and button settings. This round did not connect a physical Xbox controller; hot-plug detection and complete charts need more testing. Some baked help images, the title's “Press A” prompt and the central controller diagram still show original artwork.

## Hardware support and graphics options

| Item | Current status |
| --- | --- |
| OS | iOS/iPadOS 17+; build 10 targets M1/macOS Big Sur 11+ through Mac Catalyst 14. Actual iOS 17/Big Sur startup still needs corresponding hardware testing. |
| GPU | Apple GPU family 7+ (A14/M1 generation). Families 7/8 use the lower tier; actual performance is unqualified. |
| iPhone | Experimental; maximum1080p, default native60. build17 allows60→120 research on family9+ devices with an actual120Hz display; phone rhythm regression is pending. |
| Game resolution and Mac window | Version 0.2.3 offers original or internal 720p on iPhone and iPad. Macs also offer internal 1080p when the display can fit it. Enable MetalFX spatial upscaling and PV frame interpolation under Experiments. Game output is capped at 1080p. Mac window sizes are 720p, 1080p, 1440p, 2160p or Match Display, proportionally limited to the current display’s usable physical pixels. |
| 120 Hz notes and UI (experimental) | On a 120 Hz-capable display, enable this in the in-game graphics menu under Experiments. During rhythm play, the stage targets native 60 FPS. Moving notes can be drawn between stage frames, preserving the game's input and judgment timing. The option defaults to off, uses SDR, and falls back when paused, outside rhythm play, or in Low Power Mode. |
| MetalFX Spatial | Integrated into game output scaling, including its UI. This is neither native high-resolution 3D rendering nor temporal reconstruction. |
| Game HDR mapping | Disabled on the lower tier. Experimental and off by default on family 9+. Expands highlights from the original floating-point scene while retaining the SDR tonal baseline; assets are not native HDR. Independent EDR output and a character-scene sample passed on M4 in 0.1.4. The revised iOS Metal 3 path, UI protection and more songs still need device/frame comparisons. |
| 30→60 / 60→120 | Real-game research uses an image optical-flow algorithm, **not MetalFX frame interpolation**, and defaults to off, with explicit menu opt-in. M4 ProMotion has shown source60 + generated60 and about 120 actual presentations/s. Visual quality and rhythm timing remain unqualified. Standalone MetalFX frame interpolation requires iOS/Mac Catalyst 26. The lower tier has no120FPS; build17 permits60→120 on eligible120Hz family9+ iPhones. |
| Ray tracing | Disabled on the lower tier. Experimental single-light, opaque-stage shadows require family 9+ and the actual ray-tracing APIs. Off by default; this is not global illumination or full character ray tracing. |
| Audio | AudioRenderer → CoreAudio, 48 kHz stereo. Introduction, menu and song audio have been tested. |
| Input | Switch-layout virtual controller, keyboard, DualSense and Xbox. Connecting a physical controller automatically hides the virtual pad; it can also be toggled manually. |
| Rumble | A user confirmed DS5 continuous long-slide feedback in “Catch the Wave” on hardware. Ordinary short slides do not establish that the same vibration event occurred. |
| Unlocked content | All existing difficulties, costumes and accessories in the installed content are initially available. Scores and settings are preserved; the original save is backed up before modification. |
| Exit | Only the original eShop entry is remapped to “Exit game.” Confirmation saves and shuts down the session. |
| Monitoring | Floating FPS, CPU and RAM display. Simulator rates and sustained device performance are evaluated separately. |

The baseline for the earlier 0.1.5 build 7 was **JP v1.0.9 / 589824, Title ID 0100F3100DA46000, one base game + one update + 27 DLC**. Build 10 removes filename, version-number and DLC-count restrictions for imports with the same Title ID; other regional programs and resource versions require separate runtime validation. Full visual fidelity across every song/costume, audiovisual synchronization and sustained real 60 FPS remain under investigation.

## Installing 0.2.2

| What you already have | How to install |
| --- | --- |
| Matching original Mac build 1 package | Apply the Mac offline update to generate a separate 0.2.2 app. |
| Matching original iOS/iPadOS build 1 package | Apply the iOS offline update locally, sign the resulting IPA and install it on an authorized device. |
| First installation or a different base package | Build the app from source with the program, rendering inputs and game resources you supply locally. [Build requirements](BUILDING.md) |

### Optional game font

Before starting the game, open **Game Settings → Game font → Google Sans**. The choice applies to live lyrics, costume names and song titles in the base game, imported DLC and active mods. The original font is the default. Select it again in the launcher to switch back. Text baked into cover art, images or videos stays part of those assets.

Latin text uses Google Sans. Chinese, Japanese and Korean text uses the corresponding regional face from Noto Sans CJK. Lyrics keep the language supplied by the song. [Google Sans](https://github.com/googlefonts/googlesans) · [Noto Sans CJK](https://github.com/notofonts/noto-cjk)

## Installing on iPad and launching for the first time

1. Sign the locally generated IPA with your own valid development identity and install it on an authorized iPad or iPhone.
2. Enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) when required by the OS. If asked to trust a developer, use **Settings → General → VPN & Device Management** for the corresponding identity.
3. Open PJDV M39 and import an XCI or connect prepared resources using the methods below. **Start game** stays disabled until resources are ready.
4. Select **Start game**. Use virtual A, keyboard D or the physical controller's confirm button. A can skip the opening movie.

Private development signatures have an expiration date and cover only registered devices; a different iPad needs a suitable signature. Prefer installing updates over the existing app. Back up saves before uninstalling.

**Version note:** build 14 includes root-folder auto import, the folder-picker fallback and the import-memory fix. Historical build 10 does not include these newer entry points.

### Method 1: automatic import from the app root, build 13+

1. Open the installed app at least once. In Files, go to **On My iPad/iPhone → PJDVM39** (the OS may display **PJDV M39**). This is the app's exposed Documents root.
2. Copy your unarchived MEGA39’s `.xci` and your own `prod.keys` into that root, alongside each other:

   ```text
   PJDVM39/
   ├── MEGA39s.xci       # The filename can differ; use the .xci extension.
   ├── prod.keys
   └── GameResources/   # Created by the importer.
   ```

3. Wait until Files/Finder finishes copying. Return to PJDV's **launcher** and keep it in the foreground. Every two seconds it checks the root. Once file sizes and modification times have remained unchanged for at least four seconds, it opens resource management, validates the keys, and begins XCI preflight/extraction.
4. Wait for **Import complete**, then choose **Done → Start game**. A keys-only batch saves the keys first. If valid local keys are already stored, a later XCI can be imported on its own.

You can also use **Finder → iPad/iPhone → Files → PJDV M39** to copy both files to the app root. XCI filenames are flexible; contents must still have the supported MEGA39’s Title ID `0100F3100DA46000`.

- Only regular `.xci`/`.keys` files directly in the root are detected. Source files inside `GameResources` or other subfolders do not trigger automatic import.
- Multiple XCI/key candidates open an app-owned selection list. Extract ZIP/7z archives first; fully download cloud files before importing.
- Four seconds of stable metadata only allows inspection to begin; it does not prove that a large copy has finished. A truncated file or integrity failure stops the import. Once copying finishes, use **Detect XCI/keys in the app root** in resource management to retry.
- Successfully imported batches are not imported again on the next launch. The app does not scan during gameplay or import in the background.

### Method 2: choose an XCI manually, including external drives

1. Open **Import XCI / Resource management**. On first use, select **Choose/change prod.keys** and choose your own keys. Skip this step if valid keys are already stored.
2. Select **Import XCI** and choose the MEGA39’s `.xci`. The source can remain on an external drive.
3. Keep the app in the foreground until base resources, the selected update merge and the actual included DLC finish importing. Then select **Done → Start game**. Keep an external drive connected throughout the import.

### Method 3: folder fallback when tapping files does nothing, build 13+

Use this if the system picker shows files but tapping an XCI/key does not close the window or select it:

1. Open resource management and choose **Fallback: choose keys from a folder**.
2. Navigate to the containing folder in the system picker and select **Open**. Then choose the `.keys` file in the **app's own file list**.
3. Repeat with **Fallback: choose XCI from a folder**, opening the containing folder before selecting the `.xci` in the app list.

This authorizes access to the containing directory, then reads the selected source file directly. M1/iPadOS 18 users can prioritize this route or root-folder auto import for retesting. The fix is not yet confirmed on that reported device.

### Import progress, storage and retry

From build 13, preflight shows the current phase and an activity indicator. Once total resource size is known, it shows **percentage and completed/total bytes**. **Read/write rates, cumulative bytes and elapsed time** refresh every 0.5 seconds. Reads include XCI data and verification of existing resources; writes count successfully written resource data. Verified files reused during resume do not inflate write totals. These application-level rates include caching and are not physical-SSD benchmarks.

The source XCI stays where you selected it. It is not moved or copied in full before extraction; keys placed in the root also remain there. Extracted data goes separately into `GameResources` and needs additional storage. The tested v1.0.9 + 27 DLC set produces about **41.94 GB** of resources. Reserve **45 GB** for output, plus about **42.72 GB** if you also keep that source XCI on the device.

Cancellation retains completed work; choosing the same XCI again can resume. Insufficient space, a disconnected drive, integrity failure or a conflicting destination resource version produces an error while preserving the source and existing resources. Retry with **Detect XCI/keys in the app root** or select the XCI again manually.

### Method 4: connect existing extracted resources

A device that already has complete resources normally needs only the IPA update, not another resource transfer.

1. Prepare your own complete, successfully imported `GameResources` folder.
2. Install/open the app once. Connect the iPad to your Mac and copy the whole folder using **Finder → iPad → Files → PJDV M39**.
3. Wait for the transfer to finish. In resource management, select **Use resources already copied to this device**. You may also connect a prepared resource directory through Files.

Keep all preparation manifests and the directory structure. Copying only `rom` is insufficient:

```text
PJDV M39 Documents/
└── GameResources/
    ├── game-content.json       # Written by build 10+ imports; optional for old v1.0.9 folders.
    ├── romfs/                 # The legacy name MEGA39-v1.0.9 is also accepted.
    │   ├── preparation.json
    │   ├── complete.json
    │   ├── files.jsonl
    │   ├── rom/
    │   ├── rom_switch/
    │   ├── shader/
    │   └── ...
    └── DLC/
        ├── manifest.json
        ├── 1/
        ├── 2/
        └── ...                # Example only: follow manifest.json; do not renumber.
```

Prepared resources can remain on an external drive if it stays connected during play. Copy the complete directory locally first if you want local-storage access.

### If import crashes or stalls, build 14+

The importer shows current process memory and its sampled peak. “7 GB written” describes processed resources, **not 7 GB of RAM consumption**. Every five seconds it saves progress, I/O totals and memory samples to `PJDV-import-diagnostics.jsonl` in the app root. A retry retains the previous session as `PJDV-import-diagnostics.previous.jsonl`. These logs stay local and contain no key values, game-file paths or personal saves.

If the app still exits, retain both small logs and the corresponding `JetsamEvent` or PJDV crash report from **Settings → Privacy & Security → Analytics & Improvements → Analytics Data**. Device RAM capacity alone cannot determine why the process terminated. M1/iPadOS 18 needs direct retesting. Do not delete the source XCI or personal saves merely to retry.

## Mac installation and import

- Place the locally generated PJDV M39 app in Applications or another permanent location. A first installation needs your own game resources. An existing installation can keep using its imported data.
- The app is ad hoc signed and not Apple-notarized. Review and approve this app according to [Apple's instructions for unnotarized applications](https://support.apple.com/102445).
- In resource management, choose your own `prod.keys`, then the XCI, then the resource destination. An external SSD is supported; the app remembers the location after import.
- To use existing resources, select **Connect extracted resource folder** and choose the parent containing both `romfs` (or `MEGA39-v1.0.9`) and `DLC`.
- Keep an external resource drive connected while playing. Reselect its folder if saved access is no longer valid.

## Keyboard mappings

Mac keyboards and iPad Magic Keyboard/external keyboards share these fixed physical QWERTY mappings. There is currently no remapping panel.

| Keyboard | Switch input |
| --- | --- |
| W | X, upper face button |
| A | Y, left face button |
| D | A, right face button / confirm |
| S | B, lower face button / back |
| Arrow keys ↑ / ↓ / ← / → | D-pad up / down / left / right |
| I / K / J / L | D-pad up / down / left / right |
| Q / E | L / R |
| Space | Press/release X, Y, A and B together |
| Delete / Backspace, including Forward Delete, or P | + / pause |
| Enter / Return, including keypad Enter, or M | − |

**Return does not confirm; use D to confirm.** ZL/ZR and both sticks have no keyboard mappings and are not keyboard-editable. Holds and chords are supported. Focus loss clears held input.

## Controller and touch testing

- **DualSense:** circle maps to Switch A/confirm; cross maps to Switch B/back. A user has checked basic D-pad, stick, four-face-button and L1/R1 operation.
- Test game rumble with successfully judged continuous long slides in **“Catch the Wave.”** Suitable chains occur around 1.7 seconds into EXTREME and 26.7 seconds into HARD. Ordinary short-slide taps do not verify this feedback path.
- Rumble is an approximate GameController/CoreHaptics translation, not bit-accurate Switch HD Rumble. Reconnection, left/right feedback and latency need more regression testing.
- The DS5 built-in speaker is unsupported on Mac/mobile; game audio plays through the device or headphones. See [Sony's controller support page](https://www.playstation.com/en-us/support/hardware/pair-dualsense-controller-bluetooth/).
- The virtual pad uses a Switch layout at a current default scale of 200%. It automatically hides when a physical controller connects and can also be toggled manually.
- Navigate original menus with direction/confirm buttons. Not every menu label is a direct touch target. Native Touch Play and virtual-button touch are separate test cases.
- **Builds 15/16:** on the launcher, open **Virtual controller layout** (renamed **Virtual controls: size & position** in the next candidate). Select any face button, D-pad direction, shoulder button, +/−, L3/R3 or stick. Resize with the slider or +/- steps; drag it, or select it and tap empty space to reposition. Save to apply; Cancel preserves saved settings. The 40–150% range is relative to the current default control size.
- For native Touch Play, disable the top **Virtual controller** toggle first. This clears virtual button state and lets native game regions receive touches. Host widgets, including the performance window, still own their actual UI regions.
- For M1 retesting, begin with native 60, 720p/standard quality. Record rapid taps, simultaneous two-finger input, hold/release and pause/resume separately. Retain `PJDV-runtime.log` from the app data directory. Development diagnostics with `PJDV_PERF_TRACE=1` additionally produce `PJDV-benchmark.jsonl`. Include the song, difficulty, shot and quality settings with feedback.

## Suggested test sequence

1. Cold launch, skip the introduction and open song selection. Check EXTREME/EX EXTREME and direct costume selection; verify that existing scores remain intact.
2. Use “Catch the Wave” for input and long-chain rumble. Test pause/resume, retry, return to selection, and controller disconnect/reconnect.
3. Use **“ゴーストルール” (Ghost Rule)** for sustained load. Compare ordinary scaling with MetalFX; record visual quality, stutters, frame times, synchronization and temperature.
4. Use **Exit game**, confirm saving, then relaunch and check for black screens, lingering audio, crashes and save integrity.

Earlier M4 iPad testing included three 1080p runs and multiple 1440p runs of Ghost Rule. Normal-play samples were around 60 FPS, with occasional longer intervals and loading stalls. This does not establish sustained real 60 FPS on every song/device. The FPS overlay alone cannot establish long-term frame pacing, thermals or audiovisual synchronization.

## Saves and logs

| Platform | Location |
| --- | --- |
| iPad | App `Documents/GuestSave` and `Documents/PJDV-runtime.log`, accessible through file sharing |
| Mac | `~/Library/Application Support/PJDVM39/GuestSave` and `PJDV-runtime.log` in the same parent directory |

The first pre-unlock save backup is `GuestSave.unlock-backup-v1/sys.dat`. Keeping a backup of the complete `GuestSave` directory is preferable. Do not replace `sys.dat` with a file from a different game/version. Early Mac test saves remain at their original Documents location; the local migration retained a copy. Other older installations can manually copy their saves to the new location while the app is closed.

## Validation and known issues

- The native XCI decryptor completed IVFC verification of all **41,943,373,493 bytes** of selected file data in the tested XCI. Every extracted file matched the earlier Python extraction's SHA-256. Directory fingerprints, file counts and byte totals agreed across 28 partitions.
- Missing-file repair, verification/reuse of existing resources, cancellation/resume, format boundaries and invalid-input rejection have been tested. The runtime remains the adapted program; it does not read and execute new program code from the imported XCI.
- Mac import through the system picker and restoration of folder access after relaunch passed. M4 iPad completed a full XCI import after a clean reinstall in build 14, as detailed below. The reported M1/iPadOS 18 device, additional external drives and other Files providers still need separate retesting.
- Default unlocking was checked with a fresh save and an existing M4 save, including device spot checks of EXTREME/EX EXTREME and costume equipping. Every individual song/difficulty/costume has not been played through.
- All-song image quality, reflection/lighting fidelity, Touch Play, more controllers, sustained real 60 FPS, heat and audio/judgment synchronization remain under validation.

See [BUILDING.md](BUILDING.md) for source preparation and engineering limitations. An English README does not add complete English in-game menu assets to the JP game package.

## References and credits

Main engineering references: [jhaizhou-ops/d2r-mobile](https://github.com/jhaizhou-ops/d2r-mobile) and [jiayx/d2r-mobile-build](https://github.com/jiayx/d2r-mobile-build). Shader translation draws on the Ryujinx translation chain. Data research references include [MikuMikuSwitchPlugin](https://github.com/lsmsmx/MikuMikuSwitchPlugin), [ReDIVA](https://github.com/korenkonder/ReDIVA) and [hactool](https://github.com/SciresM/hactool). Dependency licenses and attribution are retained in the packaged `ThirdPartyNotices.txt`.

This is unofficial compatibility research. The game, characters and original assets belong to their respective rights holders. Public test packages require the user's own game and keys.

## Historical 0.1.4 validation

These are historical 0.1.4 results, not qualification of the revised 0.1.5 submission path.

- Release builds passed for iOS hardware, Simulator and Mac Catalyst. Output caps, folding-layout bounds, stick parameters, language matching, physical controller order and shader dependencies passed checks.
- On M4 iPad, Japanese launcher/game menus, diagnostic Xbox YXAB previews, settings footers and button settings were checked. Diagnostic selection changes images only; it neither fakes a controller connection nor changes input mappings.
- An M4 3D character-scene HDR sample showed a raw floating-point peak of 3.625 and an output peak of 2.121, establishing that extended values reached output. This is not all-song HDR visual acceptance. Game HDR remains off by default.
- Localization keys and format placeholders were checked for consistency, with only the three complete menu languages selectable. Fixed keyboard mappings and physical controller positions remained intact.
- Rendering fixes target the original resources and behavior. Saturation or brightness adjustments are not used to stand in for material fixes.
- HDR, stage RT and folding-device adaptation were experimental. SDR was the default; frame generation was not yet attached to the game in 0.1.4.
- XYAB artwork baked into help images and controller illustrations can retain Switch labels. That does not mean actual input positions have been swapped.
- Back up saves before updating. Installing over the existing version can retain resources and progress. Public packages exclude personal saves, `prod.keys` and local development configuration.

## Build 9 research: real-game frame interpolation, October 22

This section describes local build 9 research. Build 10 includes the path, but it has not become an accepted quality preset and remains off by default.

- Final color frames from real NVN gameplay feed a 30→60 display path. Source game submissions are approximately 30 FPS; generated midpoints alternate with real frames at approximately 60 presentations/s. Both frame types produced actual presentation callbacks on Mac M3 Max.
- The candidate uses bidirectional image-block matching and motion compensation, **not MetalFX frame interpolation**. It lacks validated original motion vectors, matching depth and independent rhythm-note/UI inputs. MetalFX Spatial remains a separate upscaling function.
- The path handles source-texture snapshots, dependencies between Metal 4 and traditional queues, history resets on pause/background, scene-cut fallbacks and separate source/generated counters. The experiment is SDR-only. Build 16 adds source60/display120 research and Spatial output at supported resolutions. Selecting HDR returns to native60; the modes are mutually exclusive.
- Synthetic moving graphics produced lower midpoint error than repeated real frames; cuts use the current frame directly. Real-time 3D captures of **“愛言葉” (Ai Kotoba)** still showed hair, silhouette and background artifacts. **Real-game visual acceptance failed.**
- A stricter edge-threshold alternative degraded into repeating the current frame and was not retained as a “fix.” A 60 FPS counter does not prove acceptable images or 60 real game-state updates/s.
- Dropping source frames to 30 changes game frame-processing frequency and adds display latency. Song timing, judgment windows and controller/touch feedback need regression tests. Lower whole-device power, stable60 on all devices and reliable rhythm play are not established.
- Normal launch remains native60; a power-saving interpolation preset is not selectable. Explicit research environment `PJDV_GAME_FG=1` enables this candidate. It is not a recommended normal-play setting.

Raw frames, generated images, compile logs and experiment records remain on the external development volume under `Build/GameFG-20261021`. Next steps require reliable game motion/depth inputs and rhythm-note/UI handling, followed by visual, timing and energy comparisons.

## Build 10 content recognition and language detection

- Base packages may omit updates and DLC. Metadata selects the highest update version. DLC declarations include only content actually present and completely verified; leftover directories are not counted as installed DLC.
- If metadata is absent, content must be uniquely identifiable. Missing metadata components, conflicting same-version updates, the wrong Title ID and corrupt integrity blocks are rejected. Renamed NCAs are resolved through CNMT content SHA-256 values.
- Unlocking changes the native save's availability/ownership bits. It retains only song records registered by the original game and invents no charts, songs or scores. Costume/item visibility comes from the current resource database. One original-save backup is retained.
- Available languages require both text tables and menu image/animation resources. `str_array.bin` alone is insufficient. Host and game use the same language, with Japanese fallback. The three complete languages in the tested JP package work normally.
- Format references: [hactool NCA/PFS0 declarations](https://github.com/SciresM/hactool/blob/master/nca.h) and [Atmosphere CNMT declarations](https://github.com/Atmosphere-NX/Atmosphere/blob/master/libraries/libstratosphere/include/stratosphere/ncm/ncm_content_meta.hpp). This project independently implements the format reader; these references are not original game source code.
- `Tests/ImportVariants/build_fixtures.py` creates small synthetic XCIs. `ContentTests.swift` checks base-only imports, update priority, arbitrary DLC subsets, new indexes, complete languages, cancellation/resume, refusal to overwrite a different version and source preservation. Fixtures contain no commercial assets and do not establish complete compatibility with real resource versions.

## Build 10: Big Sur and GPU tiers, October 22

- Minimum hardware: M1/Apple GPU family 7. The Mac Catalyst target is 14.0, corresponding to macOS 11.0; the normal-exit helper also targets macOS 11.0. First-generation M1 Macs shipped with Big Sur; see [Apple's announcement](https://www.apple.com/newsroom/2020/11/macos-big-sur-is-here/). This remains a compatibility candidate, not Big Sur hardware qualification.
- Feature eligibility follows GPU family. Families 7/8 default to 720p and cap at 1080p, with HDR/RT/120 disabled. Family 9+ retains advanced options; build 16 iPhone is still capped at 1080p/60. Upgrading the OS does not upgrade the GPU tier.
- API availability is checked independently of hardware eligibility. Older systems use standard Metal encoders, MTLArgumentEncoder resource handles and classic drawable presentation. Missing GPU-address/display-link APIs are not invoked. MetalFX is weak-linked with ordinary scaling as fallback. GPU family alone cannot enable an API absent from the OS.
- Game RT no longer has an unnecessary OS-26 gate, but still requires family 9+, fragment ray-tracing capability and the actual acceleration-structure APIs. HDR tests no longer inherit an OS-26 requirement merely from MetalFX interpolation APIs in the same component. MetalFX interpolation itself still requires its corresponding OS APIs.
- Checks passed: Mac, iOS-17-target and Simulator Release builds; GPU-tier/output policies; MSL 2.3 compilation and argument-block layout checks for 808 regular game shaders. A separate M3 Max test save with forced family7/Big Sur API paths displayed the title, menus and Ai Kotoba 3D character/stage. Lower-tier menus disabled HDR/RT and hid outputs above 1080p.
- Forced paths do not emulate an M1 GPU, Big Sur drivers or their performance. Actual old-system startup, presentation timestamps, performance and advanced Mac HDR/RT remain unqualified. Xcode 27 recommends macOS 12+; deployment-range diagnostics remain warnings. The built Catalyst binary reports minimum14.0, Info.plist reports macOS11.0, and the helper reports11.0. The SDK was not modified and deployment versions were not merely rewritten after packaging.

## Resource-version testing

The same local combined XCI can provide real base v1.0.0 and update v1.0.9 resources for comparison without downloading another full package. Base v1.0.0 imports without DLC, Japanese/Simplified/Traditional Chinese detection, and initial difficulty/costume ownership unlocking passed. **101 selectable songs and 103 native registered records** are tracked separately; hidden/registered records are not represented as playable tracks.

Base v1.0.0 reaches gameplay/results, but Ai Kotoba's 3D PV remains black and some newer help images are absent. BNSH differences were identified: of 808 shader variants, 314 have matching control keys, 264 share code but have different control keys, and 230 have different code. Base-version translation experiments remain separate locally and have not been merged into the current renderer library. Image filters need further adaptation/validation. The running program remains adapted JP v1.0.9; arbitrary original versions/regions cannot be described as working.

## Build 14: completed import-memory validation

**October 24:** retains root auto import, folder fallback and phase/progress/I/O displays. Fixes accumulation of temporary objects during long imports and adds memory/local diagnostics. **After uninstall/reinstall on M4 iPad/iPadOS 27.2, the complete 42.72 GB XCI was reimported: 41,943,373,493 resource bytes, 27 DLC, about96 seconds, sampled import-process peak about125 MB, with no memory warning or process exit.** A complete host-side read-only resource walk and an 8 GiB streaming-memory regression also passed.

**The reported M1/8 GB/iPadOS18 device still needs direct retesting; this is not confirmation that its failure has been resolved.** See [BUILDING.md](BUILDING.md). Original program segments, generated rendering caches and game resources must be prepared locally and are excluded from published source.

## Build 16: ProMotion and clarity validation, October 24

- `PJDV_GAME_FG=1` selects source30/display60; `=2` selects source60/display120. Both require an explicit research launch and are not default performance presets. In build16, 120 additionally requires family9+, a non-iPhone device, a display maximum of at least120 Hz and Low Power Mode off. ProMotion adjusts dynamically; use actual presentation rates.
- Bidirectional block optical flow uses only final color images. It has no validated original motion/depth and does not separate notes/game UI. Generated frames do not add input processing or game-logic updates. Display latency increases; judgment timing is unqualified. Native60 is currently recommended.
- Initial 45-second M4 real-time 3D PV sampling in 39みゅーじっく！: median source59.998 and generated59.995 FPS, zero GPU errors, median interpolation-command GPU time4.62ms and sampled maximum7.06ms. Scene cuts retain real-frame fallback. These samples predate restored Spatial and are not 1440p/MetalFX/M1 or all-song performance results.
- Frame readback exposed localized stage-screen distortion. Pixel-match confidence was tightened; a120 counter was not treated as visual acceptance. On/off behavior and real/generated output after restoring Spatial were tested separately.
- Advanced resolutions follow device eligibility and no longer disappear under interpolation. Both real and generated frames can subsequently pass through Spatial. Ordinary scaling and MetalFX remain independently selectable. HDR still requires actual EDR display/API support and automatically disables game interpolation.
- Every virtual face button, D-pad direction, shoulder button, +/− and stick is adjustable. M4 checks covered A at85%, empty-space placement and Cancel retaining saved settings. Real finger dragging and actual M1 multi-touch judgment still need corresponding hardware tests.

**After Spatial was restored:** 45 one-second M4 samples of the 1080p 39music 3D PV had median sourceFPS59.998, generatedFPS59.509 and actual presentedFPS119.999. Spatial state was1 throughout; GPU errors were0. The minimum presentation sample was106.89 FPS. A separate30-second 1440p sample read back2560×1440 Spatial output, with median presentedFPS119.999, minimum96.807 and median interpolation-command GPU time7.67ms. Captures and scene cuts are included; these results do not establish an all-song120 lock. Native60/interpolation switching, pause/resume and1440p selection passed on M4. **The user confirmed restored clarity on the M4 device.**

## MOD research and future integration, October 24

The published build **does not yet import MOD packages or run MikuMikuSwitchPlugin**. Research uses upstream commit `b8025c7a540e60cd85659103983c92ba2795bc1f`:

- Its [ModLoader](https://github.com/lsmsmx/MikuMikuSwitchPlugin/blob/b8025c7a540e60cd85659103983c92ba2795bc1f/source/program/ModLoader.cpp) prepends configured-priority MOD paths to the game's search list, reads `enabled`/`include` from `config.toml`, and recognizes `rom`/`rom_steam` layouts. A corresponding host resource-overlay design could leave base `GameResources` and the source XCI unchanged.
- [DatabaseLoader](https://github.com/lsmsmx/MikuMikuSwitchPlugin/blob/b8025c7a540e60cd85659103983c92ba2795bc1f/source/program/DatabaseLoader.cpp) and [PvLoader](https://github.com/lsmsmx/MikuMikuSwitchPlugin/blob/b8025c7a540e60cd85659103983c92ba2795bc1f/source/program/PvLoader.cpp) show that adding songs also needs database prefixes, song IDs, loop boundaries and video handling. A staged approach would first validate replacements for existing costumes/textures, then evaluate new songs with isolated test saves.
- Switch `subsdk9` and PC DLL plugins cannot be loaded as drop-in iOS/Mac plugins. Their ABI, injection framework and program offsets differ. This project requires independently adapted, fingerprinted, offline-rewritten and signed code.
- The upstream [LICENSE](https://github.com/lsmsmx/MikuMikuSwitchPlugin/blob/b8025c7a540e60cd85659103983c92ba2795bc1f/LICENSE) contains GPLv2 text. Specific files/dependencies and redistribution requirements must be checked before implementation reuse. This round researched source; it did not merge upstream plugin code.

## build17: AutoPlay, diagnostics and hot switching, October 24

The following describes the build17 lightweight preview and its actual validation scope. Interpolated image quality, rhythm timing and lower-end performance remain unqualified.

- AutoPlay is enabled on the launcher only and defaults to off. A visible test/no-records indicator stays in game. Every session uses a fresh disposable save copy and never merges automatic scores into the normal profile. The optional hook requires the verified Japanese 1.0.9 executable fingerprint; offsets are not applied to arbitrary imported versions.
- Real-Mac tests completed Ai Kotoba EXTREME with402 COOL and Ghost Rule EXTREME with715 COOL, all other judgments0. Normal save SHA-256 hashes were unchanged after complete runs. AutoPlay verifies workload behavior; it does not qualify manual input, audio synchronization or judgment timing.
- The Ghost Rule windowed run produced394 half-second samples: median actual presentedFPS53.39; presentation-interval p50/p95/p9916.67/25.00/33.33ms; peak app footprint approximately2377MiB. Hardware was M3 Max,16CPU/40GPU/64GiB;1080p Spatial, native60 target,SDR. Concurrent device control and window switching were present. These measurements **do not demonstrate a stable60 lock or power savings**.
- The menu groups30/60/120, distinguishing native60 from30→60 and native120 from60→120. Native120 is restricted to the requested Mac allowlist (M3 Ultra/M5 Max/M5 Ultra) plus an actual120Hz display. The120-interpolation experiment allows family9+, actual120Hz and non-Low-Power operation. Eligibility is not a performance guarantee. Native30/120 change guest cadence and still need timing-specific validation.
- Game interpolation uses an image-flow research backend, **not the MetalFX frame-interpolation API**. It currently includes chart/UI in the full color image and adds display latency. MetalFX Spatial is a separate upscaling step. Game interpolation and HDR are mutually exclusive.
- The output menu independently hides upper-left diagnostics and the FPS/CPU/RAM window, retaining preferences across restarts; the AutoPlay test indicator remains visible. Hiding and persistence passed on Mac. Diagnostics read SoC, CPU cores and total physical RAM; Mac GPU cores use the device report. Where iPad has no public core-count interface, an exact known-model specification is labelled or the count is explicitly unknown. Observed values: M3 Max16/40/64.0GiB; M4 iPad10/10(spec)/15.1GiB. The latter is the OS-reported physical-memory value.
- All18 virtual controls remain individually resizable and movable before launching the game. Mac/M4 checks covered the launcher entry, A-button scaling and Cancel retaining settings. Real-finger multi-touch dragging still needs interaction regression.

**Hot-switch status:** In Ai Kotoba EXTREME on Mac,1080p Spatial→1440p Spatial→720p continued rendering and chart play. The earlier M4 candidate froze when enabling60→120. Diagnostics showed successful GPU command completion without actual presentation; disabling Spatial or switching to SDR first did not prevent it. The later candidate stops MTKView's placeholder draw loop once the guest owns CAMetalLayer and updates HUD through the session timer; input remains event-driven. The M4 retest did not reproduce that stall.

M4 scenes were the real-time3D **39music PV mode** and retry menu:1080p→1440p Spatial→60→120→720p→1080p Spatial→30→60→native60 continued displaying and replaying. Checkpoints reported actual presentation around120.00 FPS (real59.51+generated60.50),60.00 FPS (real29.51+generated29.51), and60.00 after returning to native; cumulative GPU errors0. Native30/60 also switched between actual30/60 in title/attract scenes. Checkpoints are not an all-song FPS guarantee. M4 high-difficulty rhythm play and manual judgment timing were not qualified this round. Mac windowed presentation remained below target, so resolving the stall is not a completed performance optimization. The current M3 Max is outside the native120 allowlist; native120 was not tested. Interpolation artifacts, added display latency, HDR exclusivity and cross-device regression remain experimental limitations.


## build18: MOD Manager, loading disabled, October 25

The launcher now offers MOD Manager (Experimental): manually select ZIP/ZIP64 or an extracted folder, inspect resource/plugin/code layouts and save the original source bookmark plus findings. Extract 7z/RAR first. Registrations can be reinspected or removed without deleting sources. Nothing is copied, extracted or loaded, and XCI/assets/saves are unchanged. ZIP directory inspection does not validate payload CRC, TOML semantics or game compatibility.

Research targets MikuMikuSwitchPlugin `13bc9fa`; the reserved read-only capability/ABI still refuses activation. See the [entry/test guide](Reports/MOD-ENTRY-build18.md), [Switch installation research](Reports/SWITCH-MOD-IMPORT-20261025.md) and [interface report](Reports/MOD-INTERFACE-build18.md). build18 provides lightweight IPA/DMG installers and matching source. Actual Mac ZIP/folder registration, saved-bookmark reinspection, cancellation and registration removal passed. iOS, Simulator and Mac builds passed; the iPad device entry remains untested. No real MOD in-game compatibility is claimed.


## Build 19: MOD downloads/imports and FPS hot switching, October 29

Launcher → MOD Manager (Experimental) → Browse/download MODs opens GameBanana's Mega Mix+ catalog. Downloaded ZIPs are extracted on disk and CRC-validated, with retry, current file, progress and speed. Extract 7z/RAR externally before importing the folder. A single utility worker uses 64 KiB chunks, cancellation and free-space checks; download/expanded limits are 16/32 GiB.

**Imports remain inactive. This release does not automatically convert or enable PC MODs.** Only selected model/song samples were converted offline and tested in isolated simulator sessions. See the [MOD report](Reports/MOD-DOWNLOAD-CONVERSION-20261029.md) for Umiyuri covers/Chinese lyrics and Electric Angel's full completion. Some Calc shots remain inverted; X Charts still needs New Classics mechanics. Private test overlays are not included in installers.

The Mac CAMetalDisplayLink supported path no longer falls through to a legacy presentation reset. Earlier M3 Max main-menu/Ghost Rule PV regression covered native30/60,30→60,60→120 round trips with continuing animation/input and zero GPU errors. These functional checks do not qualify full-song performance or rhythm timing. No new iPad device acceptance was performed.

Unsigned IPA: re-sign with your own valid identity. The arm64 Mac DMG is ad-hoc signed and not notarized. No XCI, GameResources, production keys, personal saves or local signing profiles are included. Successful download/extraction is not runtime compatibility.

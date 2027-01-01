# Compatibility status

MacShack is built for **macOS games**. This page is what has been tried on the test devices (iPhone 17 Pro Max with
iOS 27 and A19 Pro; iPad Pro M5), as of **2026-12-11**. "Native" = an arm64 macOS build, prepared and signed on the
device. "Intel" = an x86_64 build, translated by AArchX. How to bring up a game: [compat-playbook.md](compat-playbook.md).
The lists below come from the test devices' recently played games on 12-11; the tables further down are older, per-game
notes.

## Fork test on iPad

On 2026-12-27, **shapez 2** launched from Steam Big Picture and loaded an existing save with the native arm64
Steam build, an RPPairing file and WireGuard Loopback. MacShack JIT supplied the loopback endpoint during startup.

On 2026-12-27, **Slay the Spire 2** gameplay was confirmed on iPad with MacShack build 3 and Play build 7
through Steam Big Picture. The public beta (v0.115.0) supported save format 27. The public release tested
that day (v0.111.1) expected format 24 and attempted recovery on a newer save.

Godot 4.5.1 loads CoreCLR from a separate arm64 runtime directory. Play build 6 began detecting that
directory and requesting a 1 GB JIT pool even for previously prepared games. Play build 7 fixed a .NET
crash when releasing temporary keychain items and added fallbacks for denied page size and swap queries.

### I Have No Mouth, and I Must Scream (Steam)

**Working on iPad as of 2027-01-01** with MacShack 3 and Play 35. The Intel build uses
Unity 2022.3.54f1 and IL2CPP and needs the [Intel runtime](steam-arm64.md#enable-intel-mac-games-in-play).

Play 33 aborted during startup on iPad.
`GameAssembly.dylib` allocated a string buffer through Unity's exported `operator new`, then
guest libc++ released it through the system allocator while growing the string.

Play 34 resolved these imported operators through guest libc++abi. The game reached the
logo and loading screen, then exited with code 72 at `CVMetalTextureCacheCreate` as Unity
started playing video. Play 35 added the missing [CoreVideo Metal calls](../prep/aarchx/README.md#corevideo-and-metal).
The existing Intel runtime works without a new download.

### Stories Untold (Steam)

**Launch, audio and menu interaction confirmed on iPad on 2026-12-30** with MacShack 3
and Play 30. Use `-force-glcore` in Steam launch options. The Intel x86_64 build (Unity
5.6.3p2) ships only OpenGL Core shaders and needs the [Intel runtime](steam-arm64.md#enable-intel-mac-games-in-play).

The game exited with code 1 under Play 26's default Metal setting. With OpenGL Core,
Unity created the framebuffer and then exited with code 72. Unity's `Player.log`
identified the missing `FSCreateFileUnicode` call.

Play 27 implements file creation without optional catalog attributes in the Carbon shim.
An Intel test program verified that the same reference can identify the parent on input and
the file on output, and that a second create leaves existing data intact.

Play 27 passed that call on iPad and reached Unity's `GetDeviceName`, which stopped on
`CSCopyMachineName` with exit 72. Play 28 provides the stable guest name `MacShack`.
An Intel test program read, converted and released it in both JIT and interpreter modes.

On 2026-12-30 Play 28 showed the intro. Unity began loading episode selection and FMOD
started audio. The guest stopped with exit 134 (stack guard) just after looking up the
Oculus spatializer plug-in. Its executable path was 301 bytes. Play 29 uses a shorter path
for translated Unity games with FMOD and long plug-in paths. Play verifies that the link
in its temporary directory resolves to the original app and checks each plug-in target.
On iPad the spatializer loaded from a 196-byte path, audio played and the menu appeared.

The menu continued rendering at 59–60 fps but neither touch nor trackpad highlighted an
item. Unity 5 polls `CGEventCreate` and `CGEventGetLocation` for the pointer. Play 29
returned the origin for every event. Play 30 captures the AppKit pointer in top-left
display coordinates at event creation. This restored menu interaction.

### Brotato (Steam)

**A full run was completed on iPad on 2026-12-29** through Steam with MacShack build 3
and Play build 26. Steam build 27597900 uses Godot 3.7 with Mono linked into the arm64 executable.

Play 25 started OpenGL and audio, then stopped during Mono initialization because the launcher
missed the embedded runtime and skipped JIT setup. Play 26 recognizes the prepared GodotSharp
helpers, requests the 128 MB JIT pool and identifies Mono in the game executable. This also
works with cached installs.

### The Signal State

**Gameplay confirmed on iPad on 2026-12-29** through Steam with MacShack build 3 and Play build 25.
The Intel build uses Unity 2019.3.12f1 and needs the [Intel runtime](steam-arm64.md#enable-intel-mac-games-in-play).

Play 23 exited with code 72 after the splash screen when Mono's thread pool called `cabs`.
The downloaded libSystem table marked that function as unsupported. Play 24 handled `cabs`
individually. Play 25 includes [general complex math support](../prep/aarchx/README.md#complex-math-on-x86_64)
for both existing downloads and newly generated tables. The [guest test](../prep/aarchx/check_cabs.c)
reproduced the original exit and passed with the fix in JIT and interpreter modes.

### Cube Escape Collection

**Gameplay and sound confirmed on iPad on 2026-12-28** through Steam with MacShack build 3
and Play build 18. Sound played at launch, stopped when switched off in the game and
resumed when switched back on.
The game and its bundled Adobe AIR framework are both x86_64.
Build Play with the [Intel option](steam-arm64.md#enable-intel-mac-games-in-play).
The first Intel launch needs an Internet connection to download the support files.

Play 17 ran smoothly but stayed silent. In a translated Mac run, AIR returned nonzero
stereo samples with the audio unit's
`kAudioUnitRenderAction_OutputIsSilence` flag set. Play 18 clears that flag for
successful AIR renders containing nonzero samples in packed signed 16-bit stereo.
In the Mac test, 2,852 buffers with sound passed through and 408 silent buffers
kept the flag.

<details>
<summary>How the fork brought up Adobe AIR on iPad</summary>

The Steam Mac version first ran under AArchX in the Mac VM. Play 7 omitted the translator
and exited 126. On iPad, Play 8 with the Intel option
verified the runtime and started JIT. The game exited 4 when the loader rejected the bundled
Adobe AIR framework's unused dependency on AGL, a legacy macOS graphics framework.

Play 9 checked for AGL imports and loaded the game's AIR framework on iPad. The game then
exited 4 at `-[NSNib initWithNibData:bundle:]`. AIR loads its app controller and menu from a
localized keyed archive before entering the event loop.

Play 10 loaded all four menus and the app controller on iPad. The game entered its event
loop, then received SIGSYS on `shmget`. Play 11 implements System V shared memory within
the translated game's process. A Mac test using the game's own AIR runtime created, attached,
detached and removed its 64,528-byte segment and reached the Steamworks extension.

On 2026-12-28 Play 11 created the segment on iPad and received Steam's reply. AIR then
read the frame of its released `AIR_PlayerContentWindow` and the Objective-C bridge trapped.
The panel initializer had rejected all panels to keep floating overlays off the screen.
Play 12 allows panel subclasses that override both main and key window eligibility. It also
supplies a Core Graphics port during software drawing. In the Mac VM, a probe using the
game's translated view and the new graphics port produced changing 1600 × 960 frames.

Play 12 created the AIR panel on iPad, then failed in `addObject:` while assembling the
six legacy drag types. The invalid object address `0xc3c031` matches the bytes of the
translator's fallback for missing functions. Four of the pasteboard strings were missing
from AppKit. Play 13 exports those strings and AIR's other missing AppKit data imports.
A Mac run with the shim values registered all six types and reached software rendering.

On iPad, Play 13 loaded Steamworks, started audio and presented the window. AIR then
queried `+[NSWindow windowNumbersWithOptions:]` with the integer flag `0x10` (all spaces).
The fallback signature described the argument as an object and the translator tried to
read a block header at address `0x10`. Play 14 implements the typed query with the existing
front-to-back list of MacShack windows. The translated Mac test passed both queries and
reached software rendering.

Play 14 stayed at the Play loading screen on the iPad until the owner closed it after
about four minutes. The window was attached, but there was no software frame, game splash
or audible sound. The guest loop went idle. The logs did not capture the exact wait.
AIR checks the main thread and uses synchronous main-thread callbacks. Play 15 defaults
its application to the UIKit main loop, requests a redraw when the panel comes forward
and signals the loading overlay on the first visible bitmap. An explicit
`SHACK_APP_THREAD` setting still takes precedence.

Play 15 published a 1373 × 954 software frame on the iPad. It exited 139 before the
overlay faded. A translated Mac trace showed AIR requesting the macOS Dock while adjusting
the menu bar. The missing NSWorkspace method left the bridge treating the default launch
option `0x10000` as an object. Play 16 reports the external launch as unavailable and
uses word-sized integers for ignored arguments in the AppKit fallback. The translated Mac
test continued rendering after the request.

Play 16 published the first frame and then hit a bus error in `___bzero` while AIR
cleared memory. The loading screen stayed up after game audio stopped. A Mac test
with `OCERZ_NO_MMAP_HINT=1` put AIR's allocations in the guest arena and reproduced
repeated failures to reserve freed heap pages, followed by a different memory fault.
Play 17 lets fixed Mach allocations claim those pages without asking for extra space
after them. The [regression test](../prep/aarchx/check_vm_refill.c) verifies that
existing data and guards stay protected. The translated Mac test ran for 100 seconds
without a mapping failure. The iPad retest reached the game successfully.

</details>

## Games that play

**Apple silicon (native)**

Brotato · Coromon · Crimson Desert · Cyberpunk 2077 · Dave the Diver · Factorio · Hades II · Lies of P · Mina the Hollower ·
Nine Sols · Skate Story · Stray · TetherGeist

Crimson Desert and Stray are not yet retested from Big Picture (Valve's Steam).

**Apple silicon, needs JIT**

Big Hops Together · Cast n Chill · Cosmic Call · Cult of the Lamb · Death Must Die · DREDGE · Dungeon Munchies 2 ·
Feed the Deep · Fountains · Haste · Hollow Knight · Hollow Knight: Silksong · Last Moon · OKKO The Exiled ·
Parking Garage Rally Circuit · Rubinite · Slots & Daggers · SNO · Soulstone Survivors · Super Money Ring (demo) ·
Terraria · Truckful · TUNIC · Valheim · Vampire Crawlers · Voxatron

**Intel (AArchX, needs JIT)**

Akane · BioShock Remastered · Blasphemous · BotVice · Celeste · Cuphead · Cyber Shadow · Gravity Circuit · Hades ·
Pepper Grinder · Shovel Knight · Titan Souls

**Windows (MacShack Play)**

Advent NEON · Alex Kidd in Miracle World DX · ANIMAL WELL · Busy 4D · Cavern of Dreams · Corn Kids 64 · Death's Door · Decline's Drops · Furi ·
Go Mecha Ball · Goobies 2 · HoloCure · Kami Quest · Lunistice · Marvel Cosmic Invasion · Megabonk · Midnight Fight Express · Nano Apostle ·
Neon White · Ninja Gaiden: Ragebound · Penny's Big Breakaway · Pizzapocalypse 2 · Queen's Domain · Ravenswatch ·
Remnant: From the Ashes · SHINOBI: Art of Vengeance · Spark 2 · Thymesia · Toree 3D · Victory Heat Rally ·
Volvy's Adventure Reslimed · Waltz and Jam (demo) · Yellow Taxi Goes Vroom

## Games that need help

They start but are not right yet; the notes further down say what was seen.

- Intel (AArchX): Aragami · CrossCode · Muck · Subnautica
- Windows: Faeland · FUMES · Hi-Fi Rush · Outer Wilds · Voidigo

**Apps**

Steam: Valve's macOS client (Apple silicon, Chromium/CEF), in Big Picture

## Windows games (MacShack Play)

**Order of the Sinking Star** (Steam, 2026-12-28). On iPad with Play 19 and D3DMetal,
the Windows process reached Direct3D 12 calls and asset loading. Play disappeared
56 ms after the last engine sample recorded 8,155 MiB against an 8,192 MiB limit.
Memory pressure is the leading explanation. No matching crash or Jetsam report was
available. Play 20 recovered the engine log. With Play 21 and `MACSHACK_SWAP_MB=4096`,
Play stayed alive until closed manually after about three minutes in Wine, with
a black screen and no audible game sound. The last status sample showed a 3,698 MiB
footprint and 3,200 MiB on disk. Steam initialized, Wwise loaded its banks and the
game finished a batch of 51 shader pipelines during overworld loading. Both runs
reported AMD Compatibility Mode. The earlier run logged tower data after the same
texture fallback warning.

**Play 22 reached the menu, ran smoothly and exited normally** with D3DMetal and
`MACSHACK_SWAP_MB=4096 MACSHACK_D3DM_INTEL=1` in Steam's launch options. The game
selected Intel and disabled shader loop scalarization. Allow time for the initial
black screen. Play started Windows in 15.4 seconds and the game reported another
204.75 seconds of startup. The earlier run ended manually after 179 seconds in Wine,
so that run alone could not establish whether the vendor override was necessary.

Further tests on Play 22 confirmed gameplay with the default AMD setting. With D3DMetal
and only `MACSHACK_SWAP_MB=2048`, the game averaged 59.4 FPS over a minute, reported
a peak footprint of 6,611 MiB and exited cleanly. Startup took 63–83 seconds across
two launches. The 1,024 MiB setting started faster but reached 7,197 MiB on a different
level. The Intel override and heat filter are optional for this game.

Windows games run on [Madeira](https://github.com/willfaust/Madeira) by Will Faust, inside MacShack Play. How well a
Windows game runs mostly depends on Madeira itself. MacShack's Windows support is experimental: a game can run worse
here than in Madeira's own app.

On Madeira 0.2.0 (11-06): Victory Heat Rally plays through Steam (NotProton's steam.exe and lsteamclient), about 51 fps.
Of the games brought up on 0.1.3, Advent NEON, Pizzapocalypse 2 and Remnant: From the Ashes play again (12-11); Team
Dehdehbon needs retesting.

On the D3DMetal engine ("MacShack Play (D3DMetal)" in the game's Compatibility, Apple's Game Porting Toolkit 4.0
beta 4; 12-11, iPad Pro M5): Penny's Big Breakaway plays; ANIMAL WELL plays (it imports `xpsprint.dll`, which
Madeira 0.2.0 leaves out: the D3DMetal engine carries Wine's). A Direct3D 12 clear-and-present test holds 60 fps.
Midnight Fight Express (GOG, from Heroic; 12-13) plays on D3DMetal and freezes on the default DXMT engine.

From Heroic (12-13, iPad Pro M5): Alex Kidd in Miracle World DX (Epic, Windows) reaches its main menu, started with
Epic's sign-in code as the Epic launcher gives it; Brotato (Epic, Mac) plays (below). Snakebird Complete (Epic, Mac,
Unity) asks once for Epic's permission page: Epic's own library opens it in Safari, the game keeps running behind it, and
after Allow it carries on, so a game's web page needs no browser inside MacShack. Teenage Mutant Ninja Turtles:
Shredder's Revenge (Epic, Windows) quits after about 16 s with no frame; Heroic's known fixes say it needs winetricks
packages (d3dcompiler_47, vcrun2017, dotnet46), which MacShack has no way to install yet. KILL KNIGHT (Epic, Windows) downloads
(its download needs more memory than most: MacShack allows up to 1 GiB on Heroic's retry) and boots to its splash
screen, then shows only flat colour on both engines.

Amazon, from Heroic (12-13, iPad Pro M5): sign-in works and the library shows; installs show Heroic's
progress. Afterimage (Amazon, Windows 64-bit) installs and plays. Twinkle Star Sprites (Amazon, Windows 32-bit) installs,
then MacShack Play stops about 16 s in: its engine cannot set up 32-bit Windows yet (table below).
Amazon's variables (12-13): the ones nile sets (FUEL_DIR, AMAZON_GAMES_SDK_PATH, the three AMAZON_GAMES_FUEL_*) are set in the game prefix's registry (not yet tried on a device or with a game that uses Amazon's game SDK): MacShack Play writes them to HKCU\Environment, the two folders as Windows paths under `C:\macshack\amazon`; they are removed when the game ends or is stopped, and after a killed run usually stay until that game's next start. Afterimage does not use the SDK.

Megabonk (11-29, iPad Pro M5): plays with a controller, the on-screen one, or a hardware keyboard and mouse; mouse look
needs the iPad on Full Screen Apps.

The menus of IL2CPP Unity games (Megabonk, Go Mecha Ball, SHINOBI) ran down on their own after a key press until 11-29.
Native code the game's threads call into (Wine's unix side, Metal, Steam) can leave the CPU flushing denormals to zero,
and FEX never cleared it: the game's MXCSR read 0x1f80 (no flushing) while `Mathf.Epsilon * 8` came out 0, so Unity's
`Mathf.Approximately(0, 0)` was false and the menu read "no input" as Down. Play now patches FEX's `xtajit64.dll` to clear
the flush whenever native code returns to x86 code (`patchDenormalFlush`, `MadeiraEngine.m`; test program
`prep/probes/fzprobe.c`). Go Mecha Ball's menus take W and S but not the arrow keys, which reach every Windows input
path as they do on a PC: likely the game's own key map.

SHINOBI: Art of Vengeance (11-28, iPad Pro M5, Unity 2021.3 IL2CPP): plays with launch options
`FEX_TSOENABLED=0 FEX_MULTIBLOCK=1 -force-gfx-direct`. Loading is slow: about 3 minutes to the audio engine and more to
the main menu, nearly all of it first-time translation of the game's code (the engine keeps no translations between
runs). With FEX's strict ordering on (the default) it only crawled; with it off and Unity's render thread on, the render
thread read the main thread's command queue half-written ("Gfx command not handled", then an access violation in
UnityPlayer.dll); `-force-gfx-direct` renders on the main thread instead. Its keyboard menu drift should be fixed by the
denormal patch above (not retested).

Waltz and Jam demo (12-04, iPad Pro M5, Unity 6000.0 IL2CPP): plays with a 3-byte patch to its `GameAssembly.dll`
(`MMDebug.get_DebugLogsEnabled` returns false: `xor eax,eax; ret` at RVA 0x26a1380, put in through Play's
`Documents/copy-in`; the original is kept as `GameAssembly.dll.orig`, and a Steam verify or update undoes it). Without
it gameplay is black with audio and no pause menu: `GameManager.CoStartGame` → `CheckPoint.Respawn` → Feel's
`MMDebug.DebugLogTime` does `new StackTrace().GetFrame(1)...` and throws, which ends the start-of-game coroutine
(found with `WINEDEBUG=+seh,+unwind`, which Play now keeps over the engine's own, and Il2CppDumper). The cause is in the
engine, shelved: `RtlCaptureStackBackTrace` from x64 code never reaches x64 frames. It unwinds into FEX's generated code
in Madeira's iOS JIT pool with ARM64 rules (the pool likely counts as ARM64EC code as a whole) and repeats one frame
128 times. Any game that reads its own stack is affected (Unity's log stack traces are missing too). Fixing it means
the engine's EC-code check or its stack walk: a patch like `patchDenormalFlush`, a rebuilt piece, or a report upstream.

Not running on the iPad Pro M5 (Madeira 0.2.0), from the engine's log of each run:

| Game | Build | Seen | Lead |
|---|---|---|---|
| Voidigo | 32-bit | Black, never draws (11-14) | Its process ends while starting. Windows setup leaves out Madeira's 32-bit set (`i386-windows`, 173 MB: `host/WindowsKit.swift`), an older lead; Twinkle Star Sprites (next row) shows the current device evidence for 32-bit games |
| Twinkle Star Sprites (Amazon, from Heroic) | 32-bit Windows | Stops about 16 s in (12-13) | Installs, then Play's engine cannot set up 32-bit Windows (WoW64) on iOS. Madeira's log (12-13): `[va-scan] FAILED window=0x10000..0x80000000 … errno=12`, `[alloc-fail] … STAGE=fixed-map at 0x10000`, then `Assertion failed: (!status), function build_wow64_parameters, file env_ios.c, line 1976`: memory below 2 GB can't be mapped. Likely true of any 32-bit Windows game; Voidigo (above) may be the same, or the missing 32-bit set |
| Outer Wilds | Unity 2019.4 Mono, 64-bit | Main menu at 60 fps, three starts in a row (11-14); its 3D backdrop is black; not played further | Two fixes in Play (`MadeiraEngine.m`). The crash 42 s in: Unity matches the window's monitor against DXGI's outputs to list resolutions, DXMT's default is a private monitor handle, so the game got no modes, took 0 x 0 as its default resolution, applied it, and its bloom asked for a 0 x 0 render texture; Play now turns on `DXMT_WSI_MONITOR_IDENTITY` and `DXMT_WSI_MODE_TABLE` for every game (Megabonk's "?" resolution list is likely the same). The black starts: `steam_api64.dll` links at 0x180000000 and the engine puts it just below, where DXMT's Metal buffers had filled the space by then (`[va-scan] FAILED`, STATUS_NO_MEMORY, `[holes<64G] free=1 MB`); Play now holds 128 MB there from launch and gives pieces to the engine as it maps them. Open: everything but the UI draws black (the logos, the menu's backdrop), with no error from Unity or DXMT and 31 render passes a frame. Not it: compute shaders (`-force-feature-level-10-1`), GPU skinning, `DXMT_CLEAR_DISCARD_STORE`, `DXMT_QUERY_SETTLE_EMPTY`; min/max are already NaN-safe in 0.2.0. Next: a frame capture (`MTL_CAPTURE_ENABLED=1 DXMT_CAPTURE_EXECUTABLE=OuterWilds.exe DXMT_CAPTURE_FRAME=<n>`) read in Xcode |
| Faeland | Unity Mono, 64-bit | 172 frames (the logo), then ends with an access violation (11-14) | A thread in UnityPlayer.dll reads an unmapped address with a 1920-wide buffer in its registers, right after the logo: looks like the intro video. Not confirmed |

## Details

Dates are when a state was last observed; a later commit may have changed it, so retest before trusting a row. Rows
dated before 2026-10-07 were tested with a Steam stand-in MacShack no longer has: results that depend on Steam may
differ now, so retest those from Big Picture.

### Native arm64

| Game | Engine | State | Notes |
|---|---|---|---|
| Big Hops Together | Unity 6, Mono | Playable (9-26), 60 fps cap, touch, audio | Black boot until the phone is rotated |
| Lies of P | Unreal 4.27 | Playable with gamepad and sound (9-25) | Throttles thermally after about 5 min; texture pool is 70% of reported VRAM |
| Hollow Knight: Silksong | Unity, Mono | Plays (10-08); touch, audio, gamepad | |
| Slots & Daggers | Unity, stock Mono | Playable (9-27), about 42 fps | On the game's own Mono via ShackTrapJIT |
| Okko The Exiled | Unity 6000.0, stock Mono, FMOD Studio | Plays with audio and controller (10-02) | FMOD with 2 x 256 DSP buffers was silent until HAL units got the Mac's 512-frame IO buffer and the session rate as `nsrt`. Quitting faults after the game ends (IOKit shim notification into UnityPlayer) |
| Death Must Die | Unity 2021.3, stock Mono | Playable (9-27), about 55 fps | Needed a `Gestalt` (Carbon) shim |
| Rubinite | Unity | Works (9-27) | |
| Valheim | Unity, Mono | Plays (10-08) | PlayFab rejected the old stand-in's tickets; from Big Picture it has Valve's Steam |
| Dave the Diver | Unity 6, IL2CPP | Plays (10-08) | |
| Stray | Unreal 4.27 | Plays (10-08), about 60 fps with audio | Needs project-folder detection and case-insensitive dlopen |
| Mina the Hollower | SDL2 | Played (9-26) | Falls back to local saves without Steam |
| Factorio 2.0 | SDL2, Metal | Plays (10-08), 60 fps with audio | |
| Cosmic Call | Godot 3.5, GLES3 via `ShackGL`, GodotSteam | Playable (9-26) | Needs two data files: an `override.cfg` beside the executable with `[rendering]` `quality/reflections/high_quality_ggx=false`, `texture_array_reflections=false`, `irradiance_max_size=64` (the desktop radiance filter locked up the GPU), and the game's own `savefile.ini` and `config.ini` (from `Contents/Resources/UI/main/`) copied into its Godot user-data folder |
| Brotato (Epic, from Heroic) | Godot 3.7, GLES via `ShackGL` | Plays (12-13) | Godot 3 draws only with OpenGL: MacShack turns it on for a game whose `.pck` says Godot 3 (`ShackDrawsWithOpenGL`); before that it quit at once with `pixelFormat == nullptr` |
| Parking Garage Rally Circuit | Godot 4.5, Metal | Playable at 60 fps after a first-run shader compile (9-26) | Needs `--rendering-method` `forward_plus` in `.args` (upstream godot#123060) |
| Coromon | Solar2D / CoronaCards, native GL | Plays (10-08) | Touch input is rough |
| Crimson Desert | Pearl Abyss BlackSpace, Metal 4, Swift/AppKit | Plays its own save at 960x540 with MetalFX (9-30) | AutoConfig supplies its arguments (`SHACK_MAC_CODESIGN`, a virtual display). Applying settings can hit a GPU InvalidInput error. The touch controller is not seen by it: use a Bluetooth controller |
| Cyberpunk 2077 (Epic Mac build 2.3.1) | REDengine 4, Metal, MetalFX | Plays its built-in benchmark with an Xbox pad (10-07), ~30 fps GPU-bound, ~5 GB free | Copy the game's whole Mac folder into Staging (the 10 non-English voice packs can stay behind) and Prepare. Prepare quarters its ~139 GB of pool reservations (the phone has ~55 GB of address space); libcurl is stubbed (offline: news, rewards); Epic sign-in fails and the game carries on. Steam/GOG builds untested |
| Hades II | The Forge, SDL2 | Plays (10-08) | An earlier build was stopped for memory after about 20 s (BC7 textures, heaps) |
| Skate Story | Unity 6000.0, Metal | Plays from Big Picture on the iPhone 17 Pro Max (12-08), just under 60 fps at its lowest settings, GPU-bound (15-17 ms a frame at 956x440) | Unity's `Shader Hidden/fGPUDecalWriteShader ... not supported on this GPU` is the game's own: Decalery's GPU decal shader needs geometry shaders, which Metal has on no device (the same on a Mac). The main menu's black flicker (12-08 frame capture, replayed on the iPad): the scene has the red sphere and the logo, then Unity's post-processing `Hidden/PostProcessing/ScreenSpaceReflections` pass 4 (its composite, a full-screen draw in `CommandBuffer.BeforeImageEffectsOpaque`) writes the sphere's inside black. Fix: turn off Screenspace Reflections in the game's graphics settings (or `"screenspaceReflections":0` in its `SkateStoryMachineSettings.json`, put in through Play's `Documents/copy-in-home`, 12-08). Why SSR goes black on this GPU is not known. Controller (12-09): buttons and the stick stuck held with the virtual HID pad and Rewired's GameController plugin both reading the pad, although every release reached Rewired; MacShack now turns the virtual pad off for a game whose Rewired_MacOS plugin uses GameController. Holds 40 fps on the iPhone with the lowest texture filtering and texture resolution; higher filtering put gameplay at 23-30 ms of GPU a frame (30 fps), and the game sometimes went back to those settings on its own (12-09) |
| Sly Cooper (Mac port) | raylib / GLFW | Dropped | Needs a JIT its own libs use; 37 ticks/s without it |

### Intel x86_64 (AArchX)

| Game | Engine | State | Notes |
|---|---|---|---|
| Cyber Shadow | Chowdren, OpenGL | Title screen at 60 fps | First game up on the phone |
| Hades | The Forge, Metal | Locked 60 fps (9-27) | Needed inlined SSE integer ops; judders under "thermal serious" |
| Celeste | MonoKickstart, FNA3D GL | Plays from Big Picture on Valve's Steam API (10-07), ~56 fps; audio fixed (9-27) | A 256 MB pool filled in minutes; MonoKickstart games now get 1 GB. Real fix (shared block prologues or a pool flush) not done |
| Akane | Unity 2018.2, Mono | Plays (10-08), 60 fps | `-force-metal`. Its intro quit was Valve's `RestartAppIfNecessary`, fixed by writing `steam_appid.txt` |
| Subnautica | Unity 2019.4, GL only | Plays (9-28) | BC/DXT re-encoded to ASTC; underwater is black (suspect non-sRGB drawable or RGBA32F targets); needs a GPU trace |
| Aragami | Unity 2017.2, GL only | Plays (10-08) | CGL layer, GLSL 410 to ES |
| Cuphead | Unity 2017.4 | Plays with a controller (9-28) | Rewired needs the 2016 Xbox identity. Open: inputs sometimes stick until re-pressed (queue overflow suspected). No DLC |
| Blasphemous | Unity 2017.4, non-PIE | Plays (10-08), 60 fps | A black screen after the title was seen without a Steam API |
| BioShock Remastered (Feral) | Feral engine, Metal, Intel/AArchX | Plays with a controller (10-08); menu video is slow | Earlier runs used a Steam stub no longer in MacShack. Registry (`Preferences Data`): `UseMetal=1`, `MetalUseGLToSwap=0` under IndirectX's Direct3D Config (the default Metal-to-GL swap was black), `FullScreen=0` under the game's Setup. Fixes: HFS paths, options window, JIT fusion, ImageIO, FMOD CD probe, subviews, OpenAL thunks, posted events, window geometry. Launcher notes: [compat-playbook.md](compat-playbook.md), Feral section |
| Shovel Knight | custom engine, GL | Plays (10-08) | An earlier build hit a malloc heap-corruption trap |
| Gravity Circuit | LÖVE / LuaJIT | Alignment fault (SIGBUS) after 15 log lines on the Mac (9-27) | Not tried on the phone |
| Enter the Gungeon | Unity, GNU libstdc++ | Not run since the libstdc++ guest existed | |
| Titan Souls (GOG) | custom engine, SDL 2.0.3, OpenGL (ShackGL) | Plays with a controller at 2868×1320 (11-06) | Stage the GOG folder as it is (the game is inside the GOG launcher's wrapper). Its first start saves the screen it sees (956×440, pixel scale 1: tiny text) in `data/config.txt`; in Options, set RESOLUTION to another size and apply it (A), then to the top one: the menu counts its first entry as applied while the saved size is not in its list. MacShack's Resolution at Full Retina makes the top size 2868×1320 |

### i386 (32-bit): experimental

AArchX's m32 runs i386-only Mac games ([prep/aarchx/README.md](../prep/aarchx/README.md)). Batman: Arkham Asylum
(Feral) plays on an iPhone 17 Pro Max in MacShack Play (10-15): menu, cutscenes and gameplay with a pad, about 45 fps,
falling to the high 30s as the phone heats up; the render thread's CPU is the limit. Its GL runs on
[metalgldrv](https://github.com/bomberfish/metalgldrv) (`vendor/metalgldrv` with MacShack's patch, built into both apps:
[prep/metalgldrv/README.md](../prep/metalgldrv/README.md)), and `host/AutoConfig.swift` gives the game the settings it
needs. Without the driver the game runs on ShackGL's ES layer, which reaches the menu.

## Mac games tried from Big Picture on the iPad Pro M5

From each game's log, 2026-11-10 to 11-14: what was seen, what was fixed, and for the ones still not running, where to
start.

| Game | Build | Seen | Lead |
|---|---|---|---|
| Dungeon Munchies 2 | native, .NET 10 single-file (CoreCLR in the executable), MonoGame on SDL2 and OpenGL | Plays (11-14): title at about 50 fps, a game starts. Not played far | The first .NET game: CoreCLR runs on the JIT pool (`ShackTrapJIT.c`, notes in `prep/unity-mono/trapjit/README.md`), prepared as a JIT game with a 1 GB pool. Also needed: `open$NOCANCEL` (.NET's file open) in the case fallback (`Skybox.png` for `skybox.png`), macOS-only Security calls and `__clear_cache`, a game's `dlsym` of `dlopen` answered with MacShack's, duplicate `LC_RPATH`s dropped in prep (its libSDL2), `SHACK_OPENGL=1` (`AutoConfig.known`) |
| Parking Garage Rally Circuit | native, Godot 4.5 | Plays from Big Picture (11-14) | Steam's launch entry passes `--rendering-driver opengl3`; a Steam launch now gets the known fix (`AutoConfig.known`) over Steam's arguments |
| Moonstone Island | native, NW.js 0.86 (Chromium 123) | Not prepared: "macOS-only framework has no shim mapping: SecurityInterface" (11-14) | An NW.js game: no NW.js game runs yet (CrossCode below). SecurityInterface is only the first thing missing |
| Muck | Intel, Unity 2019.4.19 | Shelved (11-14). Started on Metal and drew with wrong graphics, the same on the Mac under AArchX, and ended after 25 s on `cabs`; after the `cabs` fix it did not open on the iPad (not looked at) | Two AArchX fixes: `dlsym(RTLD_DEFAULT)` found only the first name asked of a framework loaded on demand (Unity got NULL for `MTLCreateSystemDefaultDevice`: `check_dlsym_ondemand.c`), and `cabs` was an unbridged stub (`check_cabs.c`). Open: the graphics. The log fills with Unity's "Drawing with MeshTopology.Points ... does not have PSIZE output"; `-force-glcore` in Steam's launch options is the cheap thing to compare |
| Gravity Circuit | Intel, LÖVE | Works (11-14), on metalgldrv. Before: on ShackGL's ES 3 its shaders did not compile; on metalgldrv it crashed calling a NULL `glDebugMessageCallback` | Runs on metalgldrv by default (`AutoConfig.known`). Two fixes: SDL's own NSOpenGLContext subclass is backed by a driver context (`ShackGLDrv.m`), and an Intel game on the driver is shown OpenGL 4.1 without newer extensions, all AArchX can call (`ShackTranslatedArgs`). |
| CrossCode | Intel, NW.js | One thread at 96%, no frame (11-10) | Same state as other NW.js games: see `nwjs.log` |

## Open across games

Unity black boot until rotation; Steam Input outside the Steam client; audio interruption restart after a call or
Siri; native-resolution selection needs the game's own menu; touch mapping for mouse-first games; sticky inputs in
Rewired games (Cuphead).

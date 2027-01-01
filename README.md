# Hayborn

Hayborn is an iOS launcher for Minecraft: Java Edition. It runs the real Java game on iPhone and iPad. Hayborn is a fork of [AngelAuraMC/Amethyst-iOS](https://github.com/AngelAuraMC/Amethyst-iOS).

## What Hayborn can do

- Run most Minecraft: Java Edition versions, from the first beta to the newest snapshots.
- Install Forge, Fabric, OptiFine and Quilt, and use their mods.
- Show on-screen touch controls that you can change. Keyboard, mouse and game controllers also work.
- Use Microsoft accounts and demo mode to log in.
- Work best on jailbroken and TrollStore devices, where it can use more memory and enable JIT.

Hayborn supports iOS and iPadOS only. It does not run on Android, tvOS, visionOS or Mac.

## Device support

You need iOS 14.0 or newer. These devices can run Hayborn:

- iPhone 6s and later
- iPad (5th generation) and later
- iPad Air (2nd generation) and later
- iPad mini (4th generation) and later
- iPad Pro (all models)
- iPod touch (7th generation)

For a smoother game, use one of these devices with iOS 14.0 or newer:

- iPhone XS and later (not iPhone XR or iPhone SE 2nd generation)
- iPad (10th generation) and later
- iPad Air (4th generation) and later
- iPad mini (6th generation) and later
- iPad Pro (all models except the 9.7-inch model)

## Install

The easiest way is [TrollStore](https://github.com/opa334/TrollStore). With TrollStore, the app stays signed for good, JIT turns on by itself, and the memory limit is higher.

If your iOS version does not support TrollStore, use [AltStore](https://altstore.io) or [SideStore](https://sidestore.io). Hayborn needs a development certificate or a jailbreak. It does not work with signing services that use distribution certificates, because Hayborn needs entitlements those services do not give.

Only download Hayborn from the [Releases](https://github.com/getSono/Hayborn/releases) page of this repository. Builds from other places may harm your device. Hayborn is not responsible for that.

### Release build

1. Download the latest `.ipa` file from [Releases](https://github.com/getSono/Hayborn/releases).
2. Share the file to TrollStore, AltStore or SideStore and install it.
3. On TrollStore, you can also open the `.tipa` file.

### Development build

Development builds can have serious bugs. Use them only for testing.

1. Open the [Actions](https://github.com/getSono/Hayborn/actions) tab.
2. Download the newest successful build.
3. Install the `.ipa` file with your sideloading app.

## JIT

Minecraft runs on Java. Java needs just-in-time compilation (JIT) to run at a usable speed. iOS does not allow JIT in a normal app, so one of these tools must enable it for Hayborn:

| App | AltStore | SideStore | StikDebug | TrollStore | Jitterbug | Jailbroken |
|---|---|---|---|---|---|---|
| Needs an extra device | Yes | Yes (first time only) | Yes (first time only) | No | Only if VPN fails | No |
| Needs Wi-Fi | Yes | Yes (first time only) | Yes (first time only) | No | Yes | No |
| Turns JIT on by itself | Yes, with AltServer on the local network | No | Yes | Yes | No | Yes |

For more help, see the [upstream Amethyst wiki](https://wiki.angelauramc.dev/wiki/faq/ios/JIT.html#what-are-the-methods-to-enable-jit).

## Build from source

Hayborn builds on macOS, or on Linux with the needed tools. Run `make` to build the app, then `make package` to make the `.ipa`.

| Command | What it does |
|---|---|
| `make` | Build the whole app |
| `make native` | Build the native iOS part |
| `make java` | Build the Java part |
| `make jre` | Download the Java runtimes for iOS |
| `make assets` | Compile the icon and asset catalog |
| `make payload` | Build `Payload/Hayborn.app` |
| `make package` | Make the `.ipa` files |
| `make dsym` | Make debug symbols |
| `make deploy` | Copy the app to a jailbroken device |
| `make clean` | Remove all build output |

The GitHub workflows build Hayborn for iOS only.

## Where Hayborn comes from

Hayborn is a fork of [AngelAuraMC/Amethyst-iOS](https://github.com/AngelAuraMC/Amethyst-iOS), which is based on zhuowei's [Boardwalk](https://github.com/zhuowei/Boardwalk). This repository does not list the people behind those projects. Please see their repositories for that.

Some parts still use files from the upstream Amethyst project: the Java runtime downloads, the wiki pages and the changelog feed. Hayborn will use its own files when they exist.

## Licenses

Hayborn is released under the GNU GPLv3. See [LICENSE](LICENSE). It uses these third-party components:

- [Caciocavallo](https://github.com/PojavLauncherTeam/caciocavallo): GNU GPLv2
- [Boardwalk](https://github.com/zhuowei/Boardwalk): Apache 2.0
- [jsr305](https://code.google.com/p/jsr-305): 3-Clause BSD
- [GL4ES](https://github.com/ptitSeb/gl4es): MIT
- [Mesa 3D](https://gitlab.freedesktop.org/mesa/mesa): MIT
- [MetalANGLE](https://github.com/khanhduytran0/metalangle): BSD 2.0
- [MoltenVK](https://github.com/KhronosGroup/MoltenVK): Apache 2.0
- [openal-soft](https://github.com/kcat/openal-soft): LGPLv2
- [Azul Zulu JDK](https://www.azul.com/downloads/?package=jdk): GNU GPLv2
- [LWJGL3](https://github.com/PojavLauncherTeam/lwjgl3): BSD-3
- [LWJGLX](https://github.com/PojavLauncherTeam/lwjglx): unknown license
- [DBNumberedSlider](https://github.com/khanhduytran0/DBNumberedSlider): Apache 2.0
- [fishhook](https://github.com/khanhduytran0/fishhook): BSD-3
- [shaderc](https://github.com/khanhduytran0/shaderc): Apache 2.0
- [NRFileManager](https://github.com/mozilla-mobile/firefox-ios/tree/b2f89ac40835c5988a1a3eb642982544e00f0f90/ThirdParty/NRFileManager): MPL-2.0
- [AltKit](https://github.com/rileytestut/AltKit)
- [UnzipKit](https://github.com/abbeycode/UnzipKit): BSD-2
- [DyldDeNeuralyzer](https://github.com/xpn/DyldDeNeuralyzer)
- Minecraft avatars from [MCHeads](https://mc-heads.net)

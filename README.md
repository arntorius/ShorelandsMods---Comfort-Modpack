# Shorelands QoL Modpack

A collection of independent Lua mods for Shorelands Playtest, maintained by Arntorius. This repository is a source collection, not a fork or a replacement for the mod loader.

## Requirements

* Shorelands Playtest (Steam)
* [ShorelandsMods by zerfl](https://github.com/zerfl/ShorelandsMods), host version 0.5.0 or later (the collection was developed against 0.5.0; newer versions are not automatically verified). Install the host separately using its [releases](https://github.com/zerfl/ShorelandsMods/releases) and instructions. Note, you do not need the example mods.

## Mods

|Mod|Version|Description|
|-|-|-|
|Sky Orb|1.9.5|Rotating sun and moon, weather, optional clock and event HUD.|
|Garden Stats Alltime|1.0.1|Live readings on your island; estimated garden readiness elsewhere after visiting your island.|
|Aura Checker|1.0.2|Live aura strength, owned CosmiKoi, catalogue search and saved build snapshots.|
|Fishing Diary|1.0.4|Persistent catches, outcomes and history with day groups.|
|Offering Journal|1.0.2|Persistent sacrifice and reward history with day groups.|
|Stardew Shorelands|1.1.9|Stardew-inspired soundpack with seasonal ambience, footsteps, fishing, farming, item pickups and UI sounds. Includes per-sound volume controls.|

## Installation

1. Install ShorelandsMods separately and close the game.
2. From this repository's [Releases](../../releases), download the **Shorelands QoL Modpack ZIP**. Do not download the automatically generated source archive for installation.
3. Extract the mod folders from the downloaded ZIPs into `Steam/steamapps/common/Shorelands Playtest/mods/`. The folder `mods/sky\_orb` should contain `init.lua`, `mod.xml`, `settings.lua` and `files/`.
4. Launch the game and enable the desired mods under Options > Mods. You do not need to enable all mods.

For manual source installation, copy the desired individual folders under `mods/` to the game's `mods/` directory. Do not copy the repository root or `optional/` directory into the game. Do not rename mod folders: IDs are used for saved settings and history. Back up the existing folders and `mods\_data/` first. Do not delete saved data or BepInEx configuration. Avoid running two versions of the same mod or duplicate chat helper mods.

## Stardew Shorelands Soundpack

The soundpack is available as a separate optional release download for players who want to customize Shorelands' audio. It can be installed alongside the QoL mods or used on its own with ShorelandsMods.

* Seasonal day and night ambience, rain and snowfall.
* Surface-specific footsteps with multiple variations.
* Fishing, planting, harvesting, item pickups, offerings and UI sound effects.
* Individual sound toggles, volume controls and sound previews in Options > Mods.

Extract the `stardew\_shorelands\_soundpack` folder into the game's `mods/` directory. When updating from an older soundpack, back up and replace that mod folder to remove obsolete assets. Keep the folder name and saved settings unchanged. Disable other soundpacks if they cause duplicate sounds.

For developers, the optional source folder is under `optional/`. The source-only version requires the corresponding authorized audio and cue files (see `ASSETS\_REQUIRED.txt`); use the packaged soundpack release for normal installation.

## Development and release packaging

These are interpreted Lua mods. No compiler, mod loader source or DLL is needed here. Edit `init.lua`, `settings.lua`, `mod.xml` or the mod's own assets. Test against the installed host.

Run `python tools/build\_release.py` to generate `dist/Shorelands-QoL-v0.1.0.zip`. This ZIP contains the six QoL mod folders directly, without personal data or the host. Package the complete `stardew\_shorelands\_soundpack` folder separately as its own release ZIP, including the authorized audio and cue assets. Individual mods retain their own versions.

## Credits and dependency

* [zerfl / ShorelandsMods](https://github.com/zerfl/ShorelandsMods): required host and original Garden / Chat Helper examples. Preserve upstream attribution and comply with the upstream license before sharing modified examples.
* [Arntorius / CosmiKoi Catalogue](https://github.com/arntorius/Shorelands-Cosmetic-Catalogue) ([website](https://cosmikoi-catalogue.netlify.app/)): bundled offline aura data.
* Stardew Valley and its associated assets belong to their respective rights holders. This project is not affiliated with Stardew Valley or Shorelands. No Shorelands game binaries are included.

**Licensing:** Source code and third-party audio or artwork may be subject to different licenses. Credits do not constitute permission to redistribute assets; include only files authorized for redistribution in public releases.


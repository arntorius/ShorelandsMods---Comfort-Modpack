# Publication checklist

- Suggested repository: `arntorius/Shorelands-QoL-Modpack` (create it yourself; no repository has been created).
- Review the upstream license at https://github.com/zerfl/ShorelandsMods/blob/main/LICENSE. Chat Helper and Garden derive from examples; retain required notices and license text. If permissions are unclear, obtain clarification from zerfl before public distribution.
- Choose an appropriate license for your own code and assets after checking compatibility with the example code. A repo-wide license has intentionally not been added without the maintainer's choice. Do not apply a code license to assets you do not own.
- Review the included Sky Orb artwork and catalogue snapshot provenance. The custom sun/moon and user-drawn weather artwork should be distributed only if authorized.
- Do not upload the optional soundpack's original game sounds or cue artwork unless you have permission to redistribute each file. The source is included separately, with an asset path manifest. Do not add a downloader for unlicensed third-party files.
- Test all six mods in the current game and host; garden predictions are estimates, and the latest optimization tests used mocked Lua APIs. The release candidate has not been tested end-to-end in-game.
- Verify no `mods_data`, logs, local `.cfg` settings, game files, or authentication tokens are tracked.
- Create a public GitHub repository only after approval of these points. Upload the extracted repository contents (including `.gitignore`), not this preparation ZIP itself.
- Create a release tag, e.g. `v0.1.0`, then attach the installable ZIP built by `python tools/build_release.py`. GitHub automatically supplies its separate repository source ZIP and tarball.
- In release notes, list the supported host version, changes and known limitations. Users should install the host separately.

# Aura Checker 1.0.2

Requires ShorelandsMods 0.5.0 (Shorelands Playtest 0.71b).

Install the aura_checker folder in the game's mods directory.
Press U (configurable in mod settings) or type /auracheck to open or close.

- Aura: all 20 live effects, their actual strengths (0–255), and matching carried/stored Koi counts.
- Owned: search your own carried Koi and statue, including unconfirmed effects.
- All Koi: search the game catalogue by name, effect, fish colour or aura hex colour.
- Target: choose an effect with Prev / Next; matching owned Koi are listed. Alternatively type /auratarget Heat Haze (or another effect name).
- Builds: select one of three slots with Prev / Next, then Save current. Compares current aura strengths and carried Koi against the recorded build. Saving replaces the selected slot. These are local snapshots, not automatic equipment presets.
- Settings: keybind, optional live HUD, HUD position, tooltip details.

Effect and colour associations come from Arntorius's CosmiKoi Catalogue:
https://cosmikoi-catalogue.netlify.app/
https://github.com/arntorius/Shorelands-Cosmetic-Catalogue
Snapshot version 387, 2026-12-27. 1,418 of 1,816 nonzero game IDs have a confirmed aura mapping.
The bundled catalogue is offline: it does not fetch new data while playing. Unknown means unconfirmed, not no aura. The mod checks both the game ID and name before applying a catalogue mapping.
Aura strength is read directly from the game, not predicted from individual fish.

Version 1.0.1: lists load in batches of 48 Koi, with at most 32 visible rows per page. Owned and All Koi use Prev/Next for pages. Target uses Prev/Next for effects and Page > for pages. Search covers all matching entries, not just the current page. Build comparison can be narrowed via search. Allow a short loading period.

Version 1.0.2: cached catalogue and state reads; no background inventory refresh while both HUD and window are hidden.

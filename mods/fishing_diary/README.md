# Fishing Diary 1.0.4

Requires ShorelandsMods 0.5.0 (Shorelands Playtest 0.71b). Install the fishing_diary folder under mods. Press H (configurable) or type /fishingdiary. The mod uses its own folder and command, so the existing example fishing_journal does not need to be removed.

- All: most recent fishing entries, including time, item or outcome, zone, day/night and weather (conditions captured when the cast began).
- Catches: Koi, Seaweed and catches dropped due to a full inventory.
- Misses & Drops: spooked fish, fish that escaped and dropped catches.
- Stats: quantities of individual Koi and Seaweed caught, based on the retained history.
- Zones: recorded outcomes by zone, based on the retained history.
- All, Catches and Misses & Drops show today's details by default. Previous calendar days are collapsed into one summary per date.
- Select Days, use Newer/Older to select a date, then Open day to browse its details. Prev/Next pages through 32 entries at a time. Local midnight automatically opens the new date if you were viewing today.
- Searching in the history tabs searches all retained dates, independent of the selected date. Stats/Zones continue to summarize the full retained history.
- If an existing installation retains F8 in the saved settings, change the key to H in Modsettings. The host does not allow mods to change saved keybinds. Existing diary data remains compatible.
- Optional HUD displays all-time totals while fishing (off by default).

The journal retains the most recent 745–768 entries in rolling storage. All-time overall totals (landed, Koi quantity, Seaweed quantity, dropped, spooked and escaped) are saved together with each new entry and survive history rotation, game restart and mod updates. Each player sees their own records. The detailed per-Koi and zone statistics are based on retained entries, not all-time data.

Catch attribution follows the available post-fishing signals documented in Zerfl's fishing journal example: https://github.com/zerfl/ShorelandsMods/tree/main/examples/fishing_journal . The host does not expose a catch-specific item event. The diary correlates Koi (item 9999) and Seaweed (item 10) gains with an active/recent cast (6-second grace), excluding known reward, trade and purchase messages. Unrelated or unusually delayed gains can still be attributed incorrectly; a dropped-catch message does not identify the item. Golden Seaweed is not counted as a fishing catch. Catch rate is landed / (landed + spooked + escaped), not a rate per cast; empty reels and invalid casts are not counted. No bite or nibble detection is attempted.

No history from before installation, while offline, or while disabled is recovered. If replacing the example mod, its old totals are not imported.

Version 1.0.3: both OnItemGained and ITEM_ACQUIRED chat messages feed the same quantity-matching queue, which pairs duplicate evidence for up to five seconds. The diary no longer rejects item gains solely because an outcome already marked a cast as resolved. Known non-fishing gains are still excluded where identifiable. The optional Fishing event diagnostics setting logs detection and ignore reasons to chat; it is off by default. Existing diary data is unchanged.

Performance update: less frequent background polling; saved data format unchanged.

# Offering Journal 1.0.2

Requires ShorelandsMods 0.5.0, game 0.71b. Install the offering_journal folder in mods. Press J (configurable) or type /offeringjournal.

- All: chronological log, newest first, with item / Koi icons.
- Offered: each successful sacrifice, with item, quantity and time.
- Rewards: delivered items and Sweat, separately from sacrifices.
- Delivery: completed personal offering rounds and held/partial/delayed delivery notices.
- Stats: quantities offered and received by item, plus Sweat, based on the retained history.
- Search: filter all retained entries in the selected tab. Prev/Next: browse 32 rows per page.
- Live round countdown and own-offering status; optional HUD (off by default).

The journal records only confirmed offering-specific server messages and personal round completion. It does not interpret ordinary inventory gains as rewards. Delayed deliveries are logged when reported; they are not assigned to a specific earlier sacrifice or round, and held notices are not added to delivered totals. No probability or profit calculation is inferred.

The mod saves entries in local mod data as they occur, across restarts. The latest 457–480 events are retained (20 rolling blocks of 24); earlier events are removed blockwise. Each character sees their own records. Totals describe retained records only. Nothing before installation, during logout, or while the mod is disabled is recovered. If the game reports only a general delayed-delivery message, no item or amount is invented.

Version 1.0.1: All, Offered, Rewards and Delivery open today's entries by default. Previous calendar days are collapsed into one summary row per date with total offered, items received and Sweat. Use Days, Newer/Older and Open day to select an earlier date. Prev/Next then browse its details. Search still covers all retained dates in the active tab; Stats still covers the full retained history. At local midnight the new day automatically opens if you were viewing today. Existing history and settings are compatible.

Performance update: less frequent background polling; saved data format unchanged.

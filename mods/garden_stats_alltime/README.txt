Garden Stats Alltime - requires ShorelandsMods 0.5.0

Replace the existing files in mods/garden_stats_alltime. Keep the folder
name unchanged to retain settings and learned crop times.

On your island the HUD uses actual crop data. Elsewhere it estimates
readiness and watering needs from the last observed crop state.
Visit your island once after login or a reload.

Rain model: an observed rain start may wet a dry crop once. A wet crop
can advance one stage and then dries, even during ongoing rain.
The initial wetting fraction is 13/28 from two observation logs.
Actual on-island changes at rain starts refine the fraction and are saved.
Away predictions are rounded statistical estimates, not live server data.

Commands:
 /garden       Garden totals
 /gardencheck  Latest return comparison (first and 15-second snapshots)
 /gardenlearn  Learned growth times and rain pulse fraction
 /gardenobserve Start/stop a detailed log
 /gardenlog    Export observation log to mods_data/garden_stats_alltime/export

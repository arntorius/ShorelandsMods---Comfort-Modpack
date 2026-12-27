Stardew Shorelands 1.1.9
Requires ShorelandsMods 0.4.0 or later.

Settings:
Sound effects / Master volume: Lua-controlled sounds.
Footsteps: enable all nine ground types.
Sound: select an individual sound or footstep group, preview with Play,
toggle Selected sound and adjust Volume (%).
Season: selects day/night ambience and winter precipitation.
Day and night ambience: enables ambience independently of precipitation.

Footsteps play on actual steps, with three variants per ground and no
immediate repetition within one ground type. Volcanic rock uses stone.
Backpack, shared statue/profile/offering sounds, offering reward and generic menu
sounds follow the game's actual windows. The native UI sounds remain unchanged.
Item and harvest pickup sounds keep delays of 500 and 750 ms, using a shared timer queue.
Visitor arrival plays the supplied ping. Falling through melting ice reuses
the water splash, with its own sound setting.
Offering sacrifice plays a chime for each confirmed offering, matching the
English server message "You offered ... to the gods".
Snowfall is used for actual snow, and for precipitation in the selected
winter soundscape. Rain is used for other rain.
Native UI sounds and fishing cues retain their XML volume settings.
Four test fishing cues add original water sounds for nibble, tug, spook and leave.
They play with the game’s visual cues and preserve the original pictures.
Their individual volumes are in cues/cues.xml.

Keep the existing mod folder name to keep saved settings. When replacing an
older release, back up its folder outside mods and replace the old folder
rather than merging, to remove obsolete Pet statue and old native chat/wallet files.
Disable the example cozy_sounds and sound_pack mods if they play duplicates.

Size optimization: the five long WAV ambience tracks use Ogg Vorbis (quality 6).
All shorter sounds and existing Ogg tracks are unchanged. Replace the old mod
folder rather than merging, since the obsolete WAV loops must be removed.

SOURCE-ONLY EDITION: audio and cue artwork are intentionally excluded. See ASSETS_REQUIRED.txt. Do not install this folder without the required files and permission to use them.

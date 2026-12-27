Sky Orb 1.9.5 - for ShorelandsMods 0.5.0

Replace the existing sky_orb folder with this one. No additional plugin.
Small 24px, Medium 32px, Large 44px (default). Default position: Top left.
New rain and snow overlays use custom pixel art; the orb is always transparent
with no background plate. Mouse dragging is disabled. Choose the anchor in settings.

Fixed cycle: 720 seconds day, 180 seconds night (15 minutes total).
The orb rotates throughout the day and night, and resynchronizes at each
observed transition. At login, it follows actual light until the next transition,
because the game does not expose the time of day as a clock.
Learning and preview commands have been removed.

Optional HUD information (each enabled by default and independently toggleable):
- Show time: choose Countdown, 24-hour (Europe) or 12-hour (US).
  Simulated time maps day to 06:00-18:00 (720 real seconds), and night
  to 18:00-06:00 (180 real seconds). It is not a real server clock.
  Shows --:-- until the first observed light transition.
- Weather condition: Clear, Rain or Snow, independent of the cloud overlay.
- Events: Fireflies when the live server flag is active, otherwise None.
To move the entire information block, enable Position info (show drag plate),
drag the visible plate, and disable the setting again to restore transparency.
Right-click while the plate is visible to restore the default position.
The host saves dragged HUD text positions. The orb itself stays fixed.

Default top-left layout places the information block to the right of the orb.
Top-left X/Y offsets move the default layout; other anchors use the host's
automatic stacking. Reset manually moved information with right-click in
positioning mode to restore the default alignment.

Smooth animation: refresh 10 times per second as in version 1.9; every
changed sprite is explicitly shown in the same callback. Unchanged sprites
are not redrawn. Settings remain cached. Weather and
fireflies poll once per second, with event-driven refresh, while clock text
updates at most once per second normally. Image changes and text changes
run in separate timer calls. The rotating image can be disabled independently
from the information text using Show rotating orb.

Legacy sprite rendering: every sprite change supplies the complete HUD
options, as in Sky Orb 1.3, rather than only when its position changes.
Weather changes refresh immediately, and light events refresh at phase
boundaries or during initial synchronization (limited to 10 Hz otherwise).
All graphics and UI information from 1.9.2 are retained.

Anti-flicker: one visible orb, one permanently hidden PNG preloader.
A changed image is requested by the hidden widget first, giving the host
200 ms to load it into the asynchronous icon cache. The displayed icon
is not changed until that wait has passed. No second visible orb, no
layout stacking. The host does not expose a cache-ready event to Lua.

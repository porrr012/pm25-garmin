# PM2.5 glance for Garmin

A Connect IQ widget with a glance that shows live PM2.5 air quality from GISTDA
(https://pm25.gistda.or.th). Written in Monkey C.

This file is in the repository, which may become public. Keep it free of personal
details (home area, emails, device serials). Personal notes go in `CLAUDE.local.md`,
which git ignores.

## Rules that must hold
- It must work on both watches: Forerunner 170 Music (`fr170m`, API 6.0) and
  vivoactive 5 (`vivoactive5`, API 5.2). Test both in the simulator after every change.
- GISTDA is the only data source. Do not add a backup source.
- If a fetch fails, keep the previous reading. Do not show an offline or old status:
  the glance shows "PM2.5 HH:MM" and the pages "Last updated HH:MM", where
  HH:MM is the time of the last successful reading.
  A failed fetch must never overwrite the cached reading.
- Glance only. No alerts or notifications.
- The band colour follows the live hourly reading, not the 24 h average.
- Bands (Thai 2023, ug/m3, cut-offs use <=): 15 Very good, 25 Good, 37.5 Moderate,
  75 Caution, above that Unhealthy. Colours (EPA-based) are in `source/Bands.mc`.
- Data comes from GISTDA's official API (Check Phoon; base address in `source/Api.mc`, which git ignores: copy
  `tools/Api.mc.example` and fill it in to build),
  used with GISTDA's permission. Its timestamps are Thai local time with "+07:00".
- Glance memory limit is about 64 KB, and so is the background limit on the
  Forerunner 170. Keep the glance and background code small. The glance loads
  only the "reading" storage key.
- Only the physical START button refreshes (`onKeyPressed` KEY_ENTER). A screen tap
  must not refresh.
- Glance text: white title and band word; only the number is in band colour.
  Glance layout: "PM2.5" left and the time right; a thin gauge bar
  (`source/Gauge.mc`: five equal bands, 4 px gaps, white tick at the reading);
  the band word left and the number right. The time and number line up with the
  end of the bar, which runs to the glance area's right edge less 12 px. It is
  designed for the middle row of the glance list; in the top row the round
  screen cuts off the right end, time included.

## How the app works
- Pages, in order: Main location, Favourites (only if any are chosen), Ranking.
  DOWN / swipe up goes to the next page and wraps round. Dots on the right show the pages.
- Main page: place, number, band, unit, 24 h average, band-coloured 24 h chart.
  - Arc gauge along the top rim (140 to 40 degrees): the outer two bands are
    trimmed to three quarters of the middle ones, since such low and high readings
    are rare. The reading's band is bright and thicker, the rest dim; a white dot
    sits proportionally within the band, held at the ends (0 and 150).
  - Place name inside the arc: centred if it fits between the arc's inner edges,
    otherwise it scrolls in that space (ScrollView). Placed so the gaps to the
    arc and to the band word are about equal.
  - Number in the band colour, band word in white. Number size never changes
    between bands: numberMedium for 1-2 digits, numberMild (and a smaller word)
    for 3 digits. `source/Digits.mc` gives "1" a narrower slot so spacing is even.
  - Number fonts are Roboto on both watches: the Forerunner's own, and bundled
    digits on the vivoactive (`source/NumFonts.mc`, `resources-vivoactive5/fonts`,
    made by `tools/make_number_fonts.py`; monkey.jungle picks one per watch).
  - Bottom line: "Hold UP: Settings" (Forerunner) or "Hold BACK: Settings"
    (vivoactive, whose lower button Garmin calls BACK) until settings are first
    opened ("seenSettings" in storage), then "Last updated HH:MM".
  - Chart: faint grey lines every 3 hours and the time every 6 hours (Thai
    clock hours); a time label that the round edge would cut off is left out.
- Favourites: up to 5 districts. 1 favourite gets the full layout (number in the
  main page's medium number font for every reading, as it has its row to itself); 2 to 5 are rows of
  name and number. Long names scroll. Favourites can be in any province and
  stay the same wherever the main location is (another province, or abroad).
- Ranking: titled with the province name; the 2 highest and 2 lowest districts,
  highest first, with a grey line between the pairs.
- Settings: hold UP (Forerunner) or hold the bottom button (vivoactive).
  - Main location: "Current location" (the watch's last GPS fix, read when the app
    opens and when START is pressed, plus one fresh fix when it is chosen; the
    background cannot read GPS), or "Choose manually": the province list (titled
    "Province") with the main location's province on top ("Current", or "You
    are here" in Current location mode), the rest by name (Bangkok is not
    pinned), then that province's districts (titled with its name) by name,
    opening on the current one ("Current"). Picking a district goes straight
    back to Settings. The row in use, and Settings' "Main location" row, show
    the district in use; in Current location mode the district GISTDA placed
    the reading in, "..." while the fix or reading is coming, "Unavailable" if
    neither came (`MainLocation.label`).
  - Settings lists are the watch's own Menu2, not custom-drawn: custom rows
    lagged when swiped fast on the Forerunner 170, and Menu2 has no separator
    line. Tick lists are Menu2 rows with a drawn tick box (`TickIcon`), not
    CheckboxMenu, which adds a "Done" row on the vivoactive; BACK saves.
  - "Current location" also follows the phone's weather location
    (`Fetcher.requestCoords`), which the background can read: used when it is
    newer than the saved place, under 6 hours old and over about 11 km away (a
    new city; it is only city-accurate, so a precise fix nearby is kept). The
    reply carries it ("atw") and `Reading.apply` saves it as the main location.
    A weather or GPS location outside Thailand (`Where.inThailand`, a rough box)
    is never taken, so abroad the app keeps the last place in Thailand.
    A district is fetched by its GISTDA id (`/admin?id=`), so it needs no
    coordinates and can be picked offline. GISTDA ids arrive as text and are kept
    as numbers (`Fetcher.toId`), as the saved favourites are.
  - Favourites: two steps. First the provinces (from `/admin/provinces?country_code=THA`,
    fetched once, saved as "pvs"), the main location's province on top with
    "You are here", each with "N chosen"; then a tick list of that province's
    districts (fetched when opened, unless it is the main province or one of the
    6 provinces opened most recently, whose names are saved as "dn" + id,
    oldest dropped first; favourites span at most 5 provinces, plus one to look
    at another; shared with "Choose manually"), by name. Five in all; a 6th is refused with "Max 5 reached".
    Above the provinces, "Chosen" (N of 5) lists every favourite with its
    province under the name (main province first, then by province name) to
    untick in one place; saved on BACK. Favourites' names are saved with them ("fn"). A list that must be
    fetched shows a full-screen "Loading..." that the list replaces (a toast
    would stay over the list). Phone settings are not used yet.
- Changing the main location fetches at once. Each reading keeps the district id or the
  lat and lng it was fetched for ("at"), and the saved reading is marked "moved" when the
  main location changes. The old place's numbers are never shown for the new
  place: the main page shows the new name and "Loading...", then "No data yet /
  Press START to try again" if that fetch fails; the glance shows "No data" and
  "--" with an empty gauge. The old reading stays in storage, untouched.
- Fetch timing (`source/Schedule.mc`): the background fetches once an hour at 15
  past; if that fails or GISTDA has not published the new hour, once more at 45
  past. Each run books the next as a single clock-time event; starting the app or
  glance rebooks if nothing valid is booked. Opening a page fetches only if the
  reading is older than the hour GISTDA should have by now (5 min pause after a
  failure). START always fetches.
- Two requests (`source/Fetcher.mc`, `source/Districts.mc`):
  - The main reading (`/admin?lat=&lon=` or `/admin?id=`): the background's only
    request, about 1-2 an hour, and the main page's.
  - The province's district list (`/admin/current/amphoes?pv_idn=`, saved as "dv"),
    which feeds Favourites, Ranking and the district pickers. Only the pages fetch
    it, never the background: when Favourites or Ranking opens (either can follow
    the main page, so both call `Districts.ifNeeded`), if the saved list is older
    than the hour GISTDA should have or is for another province (5 min pause after
    a failure, and never while a request is running). START fetches the main
    reading, then the list. Ranking never shows a list for another province: it
    says "Loading..." until the new one comes.
  - Favourites in other provinces: after the main province's list, while the
    Favourites page is open or after START, each other province with a
    favourite whose saved row is older than the hour GISTDA should have is
    fetched once, one at a time, and only the favourites' rows are kept ("fo").
    The page shows each favourite from the newer of "fo" and "dv"; the footer
    time and dimming follow the oldest row.

## Layout
- `source/PM25App.mc`: app class, background delegate
- `source/Schedule.mc`: when to fetch: hourly at :15, retry at :45 only if needed;
  each background run books the next one
- `source/Fetcher.mc`: the main reading's request and parsing, shared by background
  and pages; `Where`: the main location (district id or lat and lng)
- `source/Districts.mc`: district lists (pages only): the main province's,
  favourites in any province, the province names, ranking, picker lists; removes
  storage keys from before the official API
- `source/Reading.mc`: cached reading (storage keys reading, dv, fo, pvs, dn + id, dnl, favs, fn, main), place
  name, freshness text
- `source/PM25GlanceView.mc`: the glance
- `source/Pages.mc`: Refresh, page order and dots, PageDelegate, ScrollView base
- `source/DetailView.mc`, `source/Favourites.mc`, `source/Ranking.mc`: the three pages
- `source/Settings.mc`: settings menu, pickers, MainLocation (GPS and district centre)
- `source/Gauge.mc`: the glance's band bar; `source/Digits.mc`: number drawing with
  even spacing; `source/NumFonts.mc`: number fonts per watch
- `tools/sim/`: simulator build, run and screenshot scripts (see Simulator testing)
- `resources-vivoactive5/fonts`: bundled Roboto digits (Apache 2.0, see NOTICE);
  regenerate with `tools/make_number_fonts.py`
- `resources/settings/properties.xml`: default lat, lng, place (Pathum Wan, central
  Bangkok), used until a main location is chosen on the watch

## Simulator testing
Scripts in `tools/sim/` (macOS; output in `bin/sim/`, which git ignores):
- `build.sh DEVICE [DIR] [NAME]`: debug build of the project, or of a test copy.
- `run.sh DEVICE [PRG] [SECONDS]`: runs it (starts the simulator if needed),
  waits, prints its `println` output.
- `shot.sh OUT.png`: captures the simulator window (screen must be unlocked).
- `mode.sh normal|glance`: open the pages or the glance.
- `copy.sh`: a throwaway copy of the project for test-only edits (forced
  readings, logging, opening on another page); never edit the real source to test.
Key presses and taps cannot be sent to the simulator; test such paths by
forcing state in a test copy. The simulator shares app storage between the
two watches, so reset any state a test depends on.

## Checks
1. Done: `graphHistory24hrs` is oldest first, timestamps look like
   `2026-12-30T00:00:00.000+07:00`, and `value` is a plain number. `Fetcher.parseThai`
   reads them.
2. Done: background memory on the Forerunner 170 with the official API's main reading:
   about 16.7 KB used of 61.2 KB at its peak (27%). The district list (Bangkok, 50
   districts) is the bigger reply, so the background never fetches it. No relay needed.
3. Open: glance in the middle row of the glance list on a real watch (the top row may
   clip on round screens, which is acceptable).
4. Open: on a real watch in "Current location" mode, the weather location moves
   the main location to a new city within about an hour of arriving.

## Style
UK English. Avoid em-dashes in text and comments. In Monkey C, compare strings with
`.equals()`, not `==`.

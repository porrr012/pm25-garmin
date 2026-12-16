# PM2.5 glance for Garmin

A Connect IQ widget with a glance that shows live PM2.5 air quality from GISTDA
(https://pm25.gistda.or.th). Written in Monkey C.

## Rules that must hold
- It must work on both watches: Forerunner 170 Music (`fr170m`, API 6.0) and
  vivoactive 5 (`vivoactive5`, API 5.2). Test both in the simulator after every change.
- GISTDA is the only data source. Do not add a backup source.
- If a fetch fails, keep the previous reading. Do not show an offline or old status:
  the glance shows "PM2.5 HH:MM" and the detail screen "Last updated HH:MM", where
  HH:MM is the time of the last successful reading.
  A failed fetch must never overwrite the cached reading.
- Glance only. No alerts or notifications.
- The band colour follows the live hourly reading, not the 24 h average.
- Bands (Thai 2023, ug/m3, cut-offs use <=): 15 Very good, 25 Good, 37.5 Moderate,
  75 Caution, above that Unhealthy. Colours are in `source/Bands.mc`.
- GISTDA timestamps end in "Z" but are Thai local time (UTC+7). Ignore the Z.
- Glance memory limit is about 64 KB, and so is the background limit on the
  Forerunner 170. Keep the glance and background code small.

## Layout
- `source/PM25App.mc`: app class, background delegate, refresh every 30 minutes
- `source/Fetcher.mc`: the request and parsing, shared by background and detail screen
- `source/Reading.mc`: cached reading, freshness text
- `source/PM25GlanceView.mc`, `source/DetailView.mc`: the two screens
- `resources/settings/properties.xml`: lat, lng, place (default Pathum Wan)

## Checks
1. Done (16 Dec 2026): `graphHistory24hrs` is oldest first, timestamps look like
   `2026-12-16T12:00:00.000Z`, and `pm25` is a plain number. `Fetcher.parseThai` reads them.
2. Done (16 Dec 2026): GISTDA's full reply fits in background memory on the Forerunner 170
   (about 32 KB of 61 KB still free after parsing). No relay needed.
3. Open: glance in the middle row of the glance list on both watches (only the top
   position has been seen; the top row may clip on round screens, which is acceptable).
   Detail layout checked on both watches, including a 3-digit "Unhealthy" reading.

## Style
UK English. Avoid em-dashes in text and comments.

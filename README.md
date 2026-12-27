# PM2.5 glance for Garmin (Forerunner 170 Music, vivoactive 5)

A Connect IQ widget that shows live PM2.5 air quality in Thailand from
[GISTDA](https://pm25.gistda.or.th), the only data source.

- **Glance:** "PM2.5 HH:MM", then the reading and its band.
- **Pages:** the main location with a 24 h chart, up to 5 favourite districts, and the
  province's 2 highest and 2 lowest districts.
- **Settings** (hold UP, or the bottom button on the vivoactive): main location
  (current location or a district) and favourites.
- If a fetch fails, the watch keeps the previous reading and its time.
- Press START to refresh. The background fetches once an hour, at 15 minutes past
  (GISTDA publishes a few minutes after the hour), and again at 45 past only if
  that fetch failed or the new reading was not out yet.

## Build
1. Install the Connect IQ SDK and the Monkey C extension for VS Code.
2. Download the devices fr170m and vivoactive5 in the SDK Manager.
3. Open this folder. Run "Monkey C: Build for Device" once per watch, signed with
   your own developer key (never commit the key).
4. Copy each .prg to the watch: GARMIN/Apps (USB).

## Default place
Until a main location is chosen on the watch, the app uses Pathum Wan, central
Bangkok (13.74, 100.53), set in `resources/settings/properties.xml`.

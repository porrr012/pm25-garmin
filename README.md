# PM2.5 Thailand

A Connect IQ widget and glance for Garmin watches that shows the latest PM2.5
air quality in Thailand. Data comes from [GISTDA](https://pm25.gistda.or.th),
used with permission. This is not an official GISTDA app.

Works on the Forerunner 170 Music and the vivoactive 5.

| Main page | Favourites | Glance |
|---|---|---|
| ![Main page](store/screenshots/1_main_vivoactive5.png) | ![Favourites](store/screenshots/2_fav_fr170m.png) | ![Glance](store/screenshots/5_glance_vivoactive5.png) |

## What it shows

- **Glance:** "PM2.5" and the time of the reading, a colour bar with a marker,
  the level and the number.
- **Main page:** your place, the number, the level, the 24-hour average and a
  24-hour chart.
- **Favourites:** up to 5 districts anywhere in Thailand.
- **Ranking:** the 2 highest and 2 lowest districts in your province.

The colour follows the latest hourly reading, using Thailand's 2023 PM2.5
levels (µg/m³):

| Level | PM2.5 |
|---|---|
| Very good | up to 15 |
| Good | up to 25 |
| Moderate | up to 37.5 |
| Caution | up to 75 |
| Unhealthy | more than 75 |

## How to use

- **Settings:** hold UP (Forerunner) or hold the lower button (vivoactive).
  - **Main location:** "Current location", or "Choose manually" (a province,
    then a district).
  - **Favourites:** pick a province, then tick districts. "Chosen" lists all
    favourites in one place.
- **Next page:** press DOWN or swipe up.
- **Update now:** press START.

The app updates once an hour in the background, at 15 minutes past (GISTDA
publishes a few minutes after the hour), and again at 45 past if needed. If an
update fails, the watch keeps the last reading and shows its time.

## Location and privacy

"Current location" uses the watch's last GPS position and the city of the
phone's weather location. The app sends a location only to GISTDA, to get the
PM2.5 number for that area. The developer receives no data. See
[PRIVACY.md](PRIVACY.md).

## Good to know

- For Thailand only.
- The phone must be connected, with internet.
- For information only. It is not medical advice.

## Build

1. Install the Connect IQ SDK and the Monkey C extension for VS Code, and
   download the devices `fr170m` and `vivoactive5` in the SDK Manager.
2. Copy `tools/Api.mc.example` to `source/Api.mc` and set the GISTDA API base
   address (from GISTDA's API manual). `source/Api.mc` is ignored by git.
3. Build for each watch, signed with your own developer key (never commit it):
   `monkeyc -f monkey.jungle -d fr170m -y developer_key.der -r -o PM25-fr170m.prg`
4. Copy the `.prg` to the watch's `GARMIN/Apps` folder over USB.

`tools/sim/` has scripts to build, run and screenshot the app in the simulator
(macOS).

Until a main location is chosen on the watch, the app uses Pathum Wan, central
Bangkok, set in `resources/settings/properties.xml`.

## Credits

- PM2.5 data: GISTDA (Geo-Informatics and Space Technology Development Agency),
  used with permission.
- Number font on the vivoactive 5: Roboto, Apache License 2.0. See
  [NOTICE](NOTICE).

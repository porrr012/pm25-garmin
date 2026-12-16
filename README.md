# PM2.5 glance for Garmin (Forerunner 170 Music, vivoactive 5)

GISTDA is the only source. If a fetch fails the watch keeps the previous reading
and says "Offline, showing HH:MM".

## Build
1. Install the Connect IQ SDK and the Monkey C extension for VS Code.
2. Download the devices fr170m and vivoactive5 in the SDK Manager.
3. Open this folder. Run "Monkey C: Build for Device" once per watch.
4. Copy each .prg to the watch: GARMIN/Apps (USB).

## Place
Defaults to Pathum Wan (13.74, 100.53). Change lat, lng and place
in resources/settings/properties.xml, or per person with a settings (.set) file.

## To check in the simulator
- The timestamp format of graphHistory24hrs (parseThai expects YYYY-MM-DDTHH:MM).
- That the reply fits in the 64 KB background memory limit.
- Glance and detail on both fr170m and vivoactive5.

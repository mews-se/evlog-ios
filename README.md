# <img src="assets/icon-180.png" alt="" width="40"> EVLog

![iOS 18+](https://img.shields.io/badge/iOS-18%2B-000000?logo=apple&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-F05138?logo=swift&logoColor=white)
[![license](https://img.shields.io/badge/license-MIT-green)](LICENSE)

A native iPhone client for your own [TeslaMate](https://github.com/teslamate-org/teslamate) server:
drives, charges, statistics and battery health, in an interface built for the phone rather than a
dashboard squeezed onto a small screen.

EVLog reads your data from servers you run yourself. Apart from those it fetches the public
Supercharger list from supercharge.info for the range map, and talks to Tessie only if you add a
key. It never connects to Tesla, and there is no account to create.

EVLog has a sibling, [WallConnectorLog](https://github.com/mews-se/wallconnectorlog-ios), the same
developer's companion to the Tesla Wall Connector. One app for the car, one for the charger, built
the same way: your own server, no accounts, no cloud.

For a bigger screen there is [EVLog for the web](https://github.com/mews-se/evlog-web), a page you
run on your own server that shows the same TeslaMate data with the look of the app.

[Download it on the App Store](https://apps.apple.com/app/evlog/id6802532911): free, iOS 18 or
later. Every version that reaches the App Store gets a
[tag and a release](https://github.com/mews-se/evlog-ios/releases) here. `main` holds the build
most recently sent to Apple, normally the one in the store, marked by the latest tag, while new
work gathers on `dev`. To build what is in the store, start from the latest tag; for how, see
[Building](#building).

[Privacy policy](https://evlog.martinstockzell.se/privacy/) ·
[Support](https://evlog.martinstockzell.se/support/)

## What it does

**Overview**: battery ring with range, what the cable is doing right now, TeslaMate's own status
glyphs for Sentry, preconditioning, the battery heater, open doors and windows and more, lock state,
location, temperatures, tyre pressure (opening a page with each tyre's pressure over the months and
a note when one of them has fallen behind the other three), degradation (opening a battery page with
capacity plotted against mileage and how long the pack has sat at each charge level), countries
visited (each opening into the drives and charges there), software version (opening every version
installed so far, the median time between updates and each version's release notes on
notateslaapp.com) and time since last contact. The car's name opens a spec sheet: model, VIN,
efficiency, and with a Tessie key the car's own configuration. The same key puts the battery's
temperature on the battery card. From here you reach a map of every
place the car has been over any period you choose, on a plain map or satellite imagery, and a range
map showing how far the current charge takes you and which Superchargers lie within reach, using a
detour factor derived from your own trips rather than a guess.

**Timeline**: drives, charges and the parking in between, as one flow per day, going back as far as
you choose: the last week, the last month, this year or everything. Each day's heading says how far
the car went and how much it charged. A parked row says how long the car stood and what it cost the
battery, and a short stop gets one too if it cost anything. When the odometer shows the car moved
while nothing was logged, the row says so instead of pretending the car stood still. Software
updates get a row of their own. Swipe left and right inside a drive or a charge to step through the
day without going back to the list.

**Drives**: a route map, a speed graph you can drag along to follow the car, the elevation profile
beneath it, energy and regen, consumption, and efficiency as a percentage of rated consumption.
Drives where the battery heater ran are marked, since that is often what explains a cold day's
consumption.

**Charges**: AC and DC told apart, the charging curve with a readout under your finger, added and
used energy, average and peak power, cost, and how long the battery heater and cabin climate ran
while the car charged. A card names what set the pace of the charge: the current the charger offered
against what the car drew, a cold battery, the heater, or on DC a start above half full and the
stops along the way. A car left plugged in across several charging processes is shown as one charge,
also when it tops up a few times along the way; with Grafana reachable the app goes by the car's own
energy counter to tell. Costs TeslaMate does not have can be filled in from Tessie if you use it,
and so can the battery's temperature, drawn under the charging curve and read with the same finger.

**Statistics**: week, month, year or any span of days you pick, each period with its distance, the
energy the drives used, efficiency and what was charged, drilling down from period to day to
individual drives. A period's own view holds its distance and energy against the period before and
the same one a year earlier. Charging statistics with what charging costs in all, per kWh and per
100 km or 100 mi, top locations that open into the charges behind them, AC/DC split and a
weekday-by-hour heat map. Destinations: where the car goes most often and where it covers the most
distance, each opening into the drives behind it, weekdays against weekends, and a heat map of when
you drive. Temperature and consumption: consumption grouped by outside temperature, with the coldest
fifth of the driving set against the warmest. Speed and consumption: the same grouped by the average
speed of each drive, in bands of 10 km/h or mph. Personal records: fifteen records across driving
and charging, from the longest drive and the fastest charge to the coldest and the hottest drive,
with the most efficient drive kept apart for drives of 10 to 50 km and of 50 km or more, for all
time or any one year, each opening the drive, charge or day behind it. The speed bands and
the records list follow two panels in [jheredianet's
dashboards](https://github.com/jheredianet/Teslamate-CustomGrafanaDashboards) for TeslaMate.

Costs are shown in the region's currency, or one you pick in Settings. Units work the same way,
with distance and temperature chosen apart, so miles can go with °C. With more than one car in
TeslaMate a picker there chooses which one the app shows.

**Demo mode**: with no server configured the app starts in three weeks of built-in example data,
so every screen above can be tried before anything is set up. A switch in Settings takes you back
there any time, and the title says DEMO MODE whenever the data is canned.

## What's next

A [milestone](https://github.com/mews-se/evlog-ios/milestones), when one is open, lists what the
next release is meant to carry, and the
[planned](https://github.com/mews-se/evlog-ios/labels/planned) label marks the ideas that are
agreed rather than merely filed. Releases gather a body of work instead of trickling out one change
at a time, so most of what is happening is in the branches rather than in the release list.

## What you need

- A running TeslaMate instance
- [teslamateapi](https://github.com/tobiasehlert/teslamateapi) reachable from your phone; this is
  the app's main data source
- Optionally Grafana, used for the visited-places map, battery health, the tyre pressure page and
  a few queries the API does not expose
- Optionally TeslaMate's own web address, so a charge's cost links to the page in TeslaMate where
  you edit it
- Optionally a [Tessie](https://tessie.com) API key, to fill in charging costs that TeslaMate never
  records, the car's own configuration on the spec sheet and the battery's temperature

All addresses are configured under Settings in the app. Until a server address is in place the app
runs in demo mode, so there is something to look at before there is anything to connect to.

The app allows plain HTTP to your own network: private addresses such as 192.168.x.x and 10.x.x.x,
`.local` names, and hostnames without a dot. That covers a LAN and a VPN alike. Any other name with
a dot in it, a private one such as `teslamate.lan` or a public domain, needs HTTPS, which needs no
other change in the app.

## Adding teslamateapi

TeslaMate has no HTTP API of its own, so EVLog reads through
[teslamateapi](https://github.com/tobiasehlert/teslamateapi). If you are not running it yet, put a
`docker-compose.override.yml` next to your existing TeslaMate compose file and leave the original
untouched:

```yaml
services:
  teslamateapi:
    image: tobiasehlert/teslamateapi:latest
    restart: always
    depends_on:
      - database
      - mosquitto
    environment:
      - DATABASE_USER=teslamate
      - DATABASE_PASS=the same password as your database service
      - DATABASE_NAME=teslamate
      - DATABASE_HOST=database
      - MQTT_HOST=mosquitto
      - TZ=Europe/Stockholm
      - ENABLE_COMMANDS=false
    ports:
      - 8080:8080
```

Then `docker compose up -d`, and point the app at `http://your-server:8080`. `ENABLE_COMMANDS=false`
keeps the API read-only, which is all EVLog needs: it never writes to your instance.

## Opening Grafana to the app

EVLog reads Grafana as an anonymous viewer, and TeslaMate ships its Grafana with anonymous access
turned off. Until it is on, battery health and countries stay greyed out, and the visited-places
map and the tyre pressure page say that Grafana refused access. Test connection under Grafana in
Settings tells you whether it lets the app in.
Add a `grafana` entry under the same `services:` key in the override file:

```yaml
  grafana:
    environment:
      - GF_AUTH_ANONYMOUS_ENABLED=true
```

Compose adds the variable to the ones in your original file, so nothing else there changes. Run
`docker compose up -d` again. Anyone who can reach Grafana's port can then open the dashboards
without logging in, so keep it on your LAN or VPN.

## Building

The Xcode project is generated rather than committed, so a fresh clone has no `.xcodeproj` until
you run:

```
brew install xcodegen
xcodegen generate
open EVLog.xcodeproj
```

It builds with Xcode 27.3 and runs on iOS 18 or later, iPhone only.

That is enough to build and run it in the simulator. To put it on your own iPhone, change
`DEVELOPMENT_TEAM` in `project.yml` first. The identifier in the file is mine, and Xcode will not
sign for a team you are not a member of. The bundle identifier `se.mews.EVLog` belongs to the App
Store app, so change `bundleIdPrefix` there as well. A free Apple ID works: pick Personal Team when
Xcode asks. Apps signed that way stop launching after seven days and have to be run from Xcode
again to renew.

## Licence

MIT, see [LICENSE](LICENSE).

## Disclaimer

This project is an unofficial community tool and is not affiliated with, endorsed by, or supported
by the official TeslaMate project.

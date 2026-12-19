#!/bin/bash
# Rich forecast JSON for the QuickShell weather pill:
#   { cur:{cond,temp}, hours:[{time,cond,temp}x2], days:[{date,cond,hi,lo}x5],
#     sun:{sunrise,sunset} }
# Condition text -> glyph mapping is done in QML.
#
# Source: Open-Meteo (free, no key, up to 16 days — wttr.in caps at 3, not
# enough for the 5-day forecast) + ip-api.com for geolocation (Open-Meteo
# needs lat/lon, doesn't auto-detect from the request like wttr.in did).
# Still follows wherever the machine actually is, just via an extra lookup.
LOC=$(curl -s --max-time 8 "http://ip-api.com/json/?fields=lat,lon" 2>/dev/null)
LAT=$(echo "$LOC" | jq -r '.lat // empty' 2>/dev/null)
LON=$(echo "$LOC" | jq -r '.lon // empty' 2>/dev/null)
# ip-api.com's free tier is cleartext HTTP only (SSL is a paid-plan
# feature) — LAT/LON below get interpolated into a double-quoted URL
# string, where $(...) and backticks still expand, so a spoofed response
# over that unencrypted connection could otherwise inject commands into
# the follow-up curl call. Strict numeric validation closes that off
# regardless of transport.
NUM_RE='^-?[0-9]+(\.[0-9]+)?$'
if [ -z "$LAT" ] || [ -z "$LON" ] || ! [[ "$LAT" =~ $NUM_RE ]] || ! [[ "$LON" =~ $NUM_RE ]]; then
  echo '{"cur":null}'
  exit
fi

J=$(curl -s --max-time 8 "https://api.open-meteo.com/v1/forecast?latitude=${LAT}&longitude=${LON}&current=temperature_2m,weather_code&hourly=temperature_2m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset&temperature_unit=fahrenheit&forecast_days=5&timezone=auto" 2>/dev/null)
if [ -z "$J" ] || ! echo "$J" | jq -e . >/dev/null 2>&1; then
  echo '{"cur":null}'
  exit
fi

# Local time, not UTC — Open-Meteo's timezone=auto returns local-time
# timestamps for the queried coordinates, so this must match.
NOW=$(date +%Y-%m-%dT%H:%M)
echo "$J" | jq -c --arg now "$NOW" '
def wmoCond:
  if . == 0 then "Clear"
  elif . <= 2 then "Partly cloudy"
  elif . == 3 then "Overcast"
  elif . == 45 or . == 48 then "Fog"
  elif . >= 51 and . <= 57 then "Drizzle"
  elif . >= 61 and . <= 67 then "Rain"
  elif . >= 71 and . <= 77 then "Snow"
  elif . >= 80 and . <= 82 then "Rain showers"
  elif . == 85 or . == 86 then "Snow showers"
  elif . >= 95 then "Thunderstorm"
  else "Overcast"
  end;
{
  cur: { cond: (.current.weather_code | wmoCond), temp: (.current.temperature_2m | round) },
  hours: ( [.hourly.time, .hourly.temperature_2m, .hourly.weather_code] | transpose
           | map({ time: .[0], temp: (.[1]|round), cond: (.[2]|wmoCond) })
           | map(select(.time >= $now)) | .[0:2] ),
  days:  ( [.daily.time, .daily.weather_code, .daily.temperature_2m_max, .daily.temperature_2m_min] | transpose
           | map({ date: .[0], cond: (.[1]|wmoCond), hi: (.[2]|round), lo: (.[3]|round) }) ),
  sun:   { sunrise: (.daily.sunrise[0] | split("T")[1]),
           sunset:  (.daily.sunset[0] | split("T")[1]) }
}'

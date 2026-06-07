#!/usr/bin/env python3
import json
import urllib.request
import urllib.parse
import sys

CITY = "Guimarães" # Set your city here, e.g., "London" or "New York". Leave empty for auto-detection.

def main():
    try:
        # Fetch weather data from wttr.in in JSON format
        url = "https://wttr.in/{}?format=j1".format(urllib.parse.quote(CITY))
        with urllib.request.urlopen(url) as response:
            data = json.loads(response.read().decode())
    except Exception:
        # Fallback if request fails
        print(json.dumps({"text": "", "tooltip": "Weather unavailable"}))
        return

    # Parse current condition
    current = data['current_condition'][0]
    weather_code = current['weatherCode']
    temp = current['temp_C']
    desc = current['weatherDesc'][0]['value']
    location = data['nearest_area'][0]['areaName'][0]['value']

    # Map WWO weather codes to icons
    icons = {
        "113": "☀️", "116": "⛅️", "119": "☁️", "122": "☁️", "143": "🌫",
        "176": "🌦", "179": "🌧", "182": "🌧", "185": "🌧", "200": "⛈",
        "227": "🌨", "230": "❄️", "248": "🌫", "260": "🌫", "263": "🌦",
        "266": "🌦", "281": "🌧", "284": "🌧", "293": "🌦", "296": "🌦",
        "299": "🌧", "302": "🌧", "305": "🌧", "308": "🌧", "311": "🌧",
        "314": "🌧", "317": "🌧", "320": "🌨", "323": "🌨", "326": "🌨",
        "329": "❄️", "332": "❄️", "335": "❄️", "338": "❄️", "350": "🌧",
        "353": "🌦", "356": "🌧", "359": "🌧", "362": "🌧", "365": "🌧",
        "368": "🌨", "371": "❄️", "374": "🌧", "377": "🌧", "386": "⛈",
        "389": "🌩", "392": "⛈", "395": "❄️"
    }
    
    icon = icons.get(weather_code, "")
    
    # Format for the bar
    text = f"{icon} {temp}°C"
    
    # Format for the tooltip
    tooltip = f"<b>{location}</b>\n"
    tooltip += f"<b>{desc} {temp}°C</b>\n"
    tooltip += f"Feels like: {current['FeelsLikeC']}°C\n"
    tooltip += f"Wind: {current['windspeedKmph']}Km/h\n"
    tooltip += f"Humidity: {current['humidity']}%\n"
    
    # Add 3-day forecast
    for day in data['weather']:
        date = day['date']
        maxtemp = day['maxtempC']
        mintemp = day['mintempC']
        tooltip += f"\n<b>{date}</b>\n"
        tooltip += f"⬆️ {maxtemp}°C ⬇️ {mintemp}°C\n"
        tooltip += f"🌅 {day['astronomy'][0]['sunrise']} 🌇 {day['astronomy'][0]['sunset']}\n"

    print(json.dumps({"text": text, "tooltip": tooltip.strip()}))

if __name__ == "__main__":
    main()
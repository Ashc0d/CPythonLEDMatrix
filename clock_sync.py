import gc
import os
import time

import wifi
import ssl
import socketpool
import adafruit_requests
import rtc

TIMEZONE = "Asia%2FKolkata"
RETRIES = 3
RETRY_DELAY = 5


def _parse_time_fields(data):
    if "hour" in data and "minute" in data:
        hour = int(data["hour"])
        minute = int(data["minute"])
        second = int(data.get("seconds", data.get("second", 0)))
        return hour, minute, second

    time_value = data["time"].split(".")[0]
    parts = time_value.split(":")
    hour = int(parts[0])
    minute = int(parts[1])
    second = int(parts[2]) if len(parts) > 2 else 0
    return hour, minute, second


def _connect_wifi():
    wifi.radio.connect(
        os.getenv("CIRCUITPY_WIFI_SSID"),
        os.getenv("CIRCUITPY_WIFI_PASSWORD")
    )
    pool = socketpool.SocketPool(wifi.radio)
    ssl_context = ssl.create_default_context()
    return adafruit_requests.Session(pool, ssl_context)


def _fetch_and_set_rtc(session, timezone):
    url = f"https://timeapi.io/api/v1/time/current/zone?timezone={timezone}"
    headers = {"User-Agent": "CircuitPython Pico W"}
    response = session.get(url, headers=headers)
    data = response.json()
    year = data["year"]
    month = data["month"]
    day = data["day"]
    hour, minute, second = _parse_time_fields(data)
    time_to_sync = time.struct_time((year, month, day, hour, minute, second, 0, -1, -1))
    rtc.RTC().datetime = time_to_sync


def sync_rtc_or_skip(timezone=TIMEZONE, retries=RETRIES, retry_delay=RETRY_DELAY):
    for attempt in range(1, retries + 1):
        try:
            print(f"Time sync attempt {attempt}/{retries}...")
            session = _connect_wifi()
            _fetch_and_set_rtc(session, timezone)
            print("RTC sync successful!")
            gc.collect()
            return True
        except Exception as e:
            print(f"Attempt {attempt} failed: {e}")
            if attempt < retries:
                time.sleep(retry_delay)
    print(f"RTC sync failed after {retries} attempts. Continuing without network time.")
    gc.collect()
    return False

import os

import httpx
from fastapi import FastAPI

app = FastAPI()

OPEN_METEO_URL = "https://api.open-meteo.com/v1/forecast"


@app.get("/")
def read_root():
    return {"hello": "world"}


@app.post("/items/")
def create_item(item: dict):
    return item


@app.get("/weather")
def weather(latitude: float = -6.2, longitude: float = 106.8):
    """Fetch current weather from Open-Meteo. Routed via the sidecar's
    forward proxy (see HTTPS_PROXY env var). TLS verification is disabled
    so mitmproxy can decrypt the stream without distributing its CA cert.
    """
    params = {
        "latitude": latitude,
        "longitude": longitude,
        "current": "temperature_2m,wind_speed_10m",
    }
    # trust_env=True picks up HTTP_PROXY / HTTPS_PROXY from the environment.
    # verify=False is a POC shortcut so mitmproxy can MITM without its CA
    # cert being installed in the app's trust store.
    with httpx.Client(trust_env=True, verify=False, timeout=10.0) as client:
        r = client.get(OPEN_METEO_URL, params=params)
    return {"upstream_status": r.status_code, "upstream_body": r.json()}

"""Read Intune managed devices from Microsoft Graph (or sample data in mock mode)."""
import json
import os
from pathlib import Path

import requests

GRAPH_URL = (
    "https://graph.microsoft.com/v1.0/deviceManagement/managedDevices"
    "?$select=deviceName,complianceState,lastSyncDateTime,osVersion,isEncrypted"
)


def get_devices():
    if os.getenv("USE_MOCK_DATA", "true").lower() == "true":
        sample = Path(__file__).resolve().parents[3] / "sample_data" / "devices.json"
        if not sample.exists():  # when deployed, sample data sits next to the app
            sample = Path(__file__).resolve().parents[1] / "sample_data" / "devices.json"
        return json.loads(sample.read_text())

    from azure.identity import DefaultAzureCredential  # managed identity in Azure

    token = DefaultAzureCredential().get_token("https://graph.microsoft.com/.default").token
    headers = {"Authorization": f"Bearer {token}"}
    devices, url = [], GRAPH_URL
    while url:
        resp = requests.get(url, headers=headers, timeout=30)
        resp.raise_for_status()
        body = resp.json()
        devices.extend(body.get("value", []))
        url = body.get("@odata.nextLink")
    return devices

"""Ticket stores used when ServiceNow is not available: local JSON file or Azure Blob."""
import json
import os
from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4


def new_incident(payload):
    stamp = datetime.now(UTC)
    number = f"INC-{stamp:%Y%m%d}-{uuid4().hex[:6].upper()}"
    return {"number": number, "created": stamp.isoformat(), **payload}


def save_file(payload, folder=None):
    incident = new_incident(payload)
    target = Path(folder or os.getenv("INCIDENT_DIR", "incidents"))
    target.mkdir(parents=True, exist_ok=True)
    path = target / f"{incident['number']}.json"
    path.write_text(json.dumps(incident, indent=2), encoding="utf-8")
    return incident["number"], str(path)


def save_blob(payload):
    from azure.storage.blob import BlobServiceClient

    incident = new_incident(payload)
    if os.environ.get("AzureWebJobsStorage__accountName"):
        from azure.identity import DefaultAzureCredential

        account = os.environ["AzureWebJobsStorage__accountName"]
        url = f"https://{account}.blob.core.windows.net"
        service = BlobServiceClient(url, credential=DefaultAzureCredential())
    else:
        service = BlobServiceClient.from_connection_string(os.environ["AzureWebJobsStorage"])
    container = service.get_container_client("incidents")
    if not container.exists():
        container.create_container()
    name = f"{incident['number']}.json"
    container.upload_blob(name, json.dumps(incident, indent=2), overwrite=True)
    return incident["number"], f"incidents/{name}"

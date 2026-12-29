"""Create a ServiceNow change request for a deployment. Dry-run if credentials are absent."""
import os
import sys

import requests


def build_payload(version):
    return {
        "short_description": f"Deploy EUC automation {version}",
        "description": "Automated change raised by the CI/CD pipeline.",
        "type": "standard",
    }


def main():
    version = sys.argv[1] if len(sys.argv) > 1 else "unknown"
    payload = build_payload(version)
    instance, user, pwd = (os.getenv(k) for k in ("SN_INSTANCE", "SN_USER", "SN_PASSWORD"))
    if not all((instance, user, pwd)):
        print(f"[dry-run] would create change: {payload}")
        return
    resp = requests.post(
        f"https://{instance}.service-now.com/api/now/table/change_request",
        auth=(user, pwd),
        json=payload,
        timeout=30,
    )
    resp.raise_for_status()
    print("Created change", resp.json()["result"]["number"])


if __name__ == "__main__":
    main()

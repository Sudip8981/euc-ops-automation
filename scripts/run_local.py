"""Run the drift report on your laptop with mock data and save the incident to ./incidents."""
import os
import sys
from pathlib import Path

os.environ.setdefault("USE_MOCK_DATA", "true")
os.environ["TICKET_MODE"] = "file"
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src" / "function_app"))

import json  # noqa: E402

import function_app  # noqa: E402

print(json.dumps(function_app.run_report(), indent=2))

# Runbook: stale_sync (device has not checked in)
1. Confirm the device is powered on and online.
2. In Intune, select the device and run **Sync**.
3. If it still fails, check the MDM enrollment scheduled tasks and the DeviceManagement-Enterprise-Diagnostics-Provider event log.
4. If the sync fails with HTTP 429, wait and retry; escalate to Microsoft if persistent.

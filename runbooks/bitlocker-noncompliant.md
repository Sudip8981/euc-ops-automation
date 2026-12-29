# Runbook: bitlocker_off and noncompliant
1. Check the Intune compliance policy that failed (Devices > Compliance > Per-setting status).
2. For bitlocker_off: confirm the Intune BitLocker policy is assigned and the TPM is ready.
3. If encryption used the wrong cipher, decrypt and re-encrypt after the correct policy applies.
4. Re-evaluate compliance after remediation and close the ticket.

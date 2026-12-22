# 3 – MFA & Conditional Access

## Authentication methods policy
Entra › *Protection › Authentication methods › Policies*
| Method | Setting |
|---|---|
| Microsoft Authenticator | Enabled for all, **number matching** + app name and location shown |
| FIDO2 security keys / passkeys | Enabled for admins (phishing-resistant) |
| SMS / voice call | Disabled (weak against SIM swapping), or only as a temporary fallback |
| Temporary Access Pass | Enabled for the help desk to onboard users or replace lost phones |

## Named location
*Conditional Access › Named locations*: `EU`: countries = EU member states (+ countries where staff travel). Used by CA004.

## Policies
For each: *Users* → Include all users, **Exclude** `bg-admin1` and `bg-admin2`.

### CA001-AllUsers-RequireMFA
- Target resources: All cloud apps
- Grant: Require multifactor authentication
- Session: none
- State: Report-only for 2–3 days → check sign-in logs → **On**

### CA002-AllUsers-BlockLegacyAuth
- Conditions › Client apps: *Exchange ActiveSync clients*, *Other clients*
- Grant: **Block access**
- Why: legacy protocols (POP, IMAP, SMTP AUTH, old Office) can't do MFA, so attackers use them for password spraying

### CA003-Admins-RequirePhishResistantMFA
- Users: Directory roles (Global Administrator, Exchange Administrator, User Administrator, Intune Administrator, Helpdesk Administrator)
- Grant: Require **authentication strength** → *Phishing-resistant MFA*
- Report-only until admins have a FIDO2 key or passkey registered

### CA004-AllUsers-BlockOutsideEU
- Users: the department groups `GG_Management`, `GG_Sales`, `GG_Accounting`, `GG_Warehouse`, `GG_IT` (exclude break-glass)
- Conditions › Locations: Include *Any location*, Exclude *EU*
- Grant: Block
- **Why groups, not "All users"?** Entra refuses to save a block policy that covers all users including the admin creating it (*"Die konfigurierte Richtlinie blockiert alle Benutzer … Schließen Sie den aktuellen Benutzer aus"*). Targeting the staff groups keeps the admin account in scope of CA001/CA003 instead of excluding it from everything. (Found in the lab, 2026-12-21.)

### CA005-AllUsers-RequireCompliantDevice
- Target: Office 365
- Grant: Require device to be marked as compliant (Intune compliance from project 05)
- Report-only until all laptops are enrolled

## Go-live (2026-12-21)
1. Security defaults → **Disabled** (*Meine Organisation verwendet bedingten Zugriff*)
2. CA001 and CA002 → **On**; CA003 stays report-only (no admin has a passkey/FIDO2 key yet: On would lock out `adm-cedric`), CA004 stays report-only to collect data first
3. Test: Anna signs in → must approve in the Authenticator with number matching
4. **Surprise:** disabling security defaults created four **Microsoft-managed policies** (*Block legacy authentication*, *MFA for all users*, *MFA for admins*, *MFA for Azure Management*), already **On**. They overlap with CA001–CA003, but **did not exclude the break-glass accounts**. Exclusions added, What If for `bg-admin1` re-run → [policy list](../screenshots/ca-policies-on.png)

**Break-glass and mandatory MFA:** since 2024/25 Microsoft enforces MFA for its admin portals (Azure, Entra, Microsoft 365 admin center) **regardless of Conditional Access**. Excluding the break-glass accounts from CA is still right, but they need an MFA method that works in an emergency: current best practice is a **FIDO2 security key or passkey** per account, kept in a safe. Not done in the lab (no hardware keys); documented as the production step.

## Testing
**Lab finding (2026-12-21):** the What If test for `bg-admin1` showed **CA001 and CA003 applying** to the break-glass account: the exclusion had been missed in those two policies. CA003 targets the *Global Administrator* role, which the break-glass accounts hold, so once switched on it would have demanded phishing-resistant MFA from the emergency accounts and made them useless in a lockout. Fixed by adding the exclusion; re-test: 0 policies apply to `bg-admin1`. Lesson: run What If for the break-glass accounts **before** any policy goes from report-only to On.

1. **What If** tool (*Conditional Access › Policies › What If*): choose a user, app and location → shows which policies apply
2. Sign in as a test user in a private browser window
3. *Sign-in logs* › open the entry › *Conditional Access* and *Report-only* tabs

## Help desk: lost phone
1. Verify identity (callback on the number in the HR system, or the manager confirms)
2. Entra › Users › *Authentication methods* → delete the old Authenticator, *Revoke multifactor authentication sessions*
3. Issue a **Temporary Access Pass** (valid 1 hour, one use)
4. User signs in with the TAP and registers the new phone
5. Document in the ticket (don't write the TAP itself in the ticket)

📸 `screenshots/auth-methods.png`, `screenshots/ca-policies.png`, `screenshots/ca-whatif.png`

## MFA registration report (2026-12-22)
`scripts/Get-M365MfaReport.ps1` → **2 of 13 users OK (15%)** → [screenshot](../screenshots/mfa-report.png)

| Risk | Users | Assessment / action |
|---|---|---|
| CRITICAL (2) | `bg-admin1`, `bg-admin2` | Intentional: excluded from CA so they work in an emergency. Production action: one FIDO2 key per account, stored in a safe (Microsoft's mandatory admin-portal MFA applies anyway) |
| HIGH (9) | staff not registered yet | Not exposed: CA001 is **On**, so each user must register at the next sign-in. Help desk announces it beforehand (mail to *Alle Mitarbeitenden* + KB article) to avoid surprise calls |
| OK (2) | `adm-cedric`, Anna | Authenticator registered |

**Lab note:** in Windows PowerShell 5.1, `Connect-MgGraph` (Graph 2.42) failed with *"Die Methode RefreshCacheAsync … hat keine Implementierung"* (TypeLoadException), first after the Exchange Online module was loaded in the same window (both bundle the same sign-in library in different versions), then also in a fresh window. Fix: **PowerShell 7** (`winget install Microsoft.PowerShell`), install the Graph modules there, run the script. Rule of thumb: Exchange Online and Graph in separate windows, Graph scripts in PowerShell 7.

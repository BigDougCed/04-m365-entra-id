<p align="center"><img src="assets/banner.svg" alt="Microsoft 365 &amp; Entra ID" width="100%"></p>

<p align="center"><a href="https://github.com/BigDougCed/04-m365-entra-id/actions/workflows/ci.yml"><img src="https://github.com/BigDougCed/04-m365-entra-id/actions/workflows/ci.yml/badge.svg" alt="CI"></a> <img src="https://img.shields.io/badge/Microsoft_365-D83B01?style=flat-square&logo=microsoft&logoColor=white" alt="Microsoft 365"> <img src="https://img.shields.io/badge/Entra_ID-0078D4?style=flat-square&logo=microsoftazure&logoColor=white" alt="Entra ID"> <img src="https://img.shields.io/badge/Exchange_Online-0078D4?style=flat-square&logo=microsoftoutlook&logoColor=white" alt="Exchange Online"> <img src="https://img.shields.io/badge/Microsoft_Graph-5E5E5E?style=flat-square&logo=microsoft&logoColor=white" alt="Microsoft Graph"> <img src="https://img.shields.io/badge/PowerShell-5391FE?style=flat-square&logo=powershell&logoColor=white" alt="PowerShell"></p>

> [!NOTE]
> **Status: built and tested in my lab (December 2026).** Real tenant (Business Premium EEA trial), all results below with screenshots. The EEA plan has **no Teams**, so Teams-specific tickets are documented but not reproduced. CA003/CA004 stay report-only by design; CA005 follows in [project 05](https://github.com/BigDougCed/05-intune-endpoint-management).
> *DE: Im Lab aufgebaut und getestet – alle Ergebnisse mit Screenshots.*

> [!NOTE]
> **Kurzfassung (DE):** Administration eines Microsoft-365-Tenants für die fiktive *Northwind Handel GmbH*: Benutzer- und Lizenzverwaltung (gruppenbasiert), **MFA und Conditional Access** (inkl. Notfallkonten und Report-only-Test), Exchange Online (freigegebene Postfächer, Verteiler, Berechtigungen) sowie Onboarding/Offboarding per **Microsoft Graph PowerShell**. Dazu ein MFA-Registrierungsbericht für den Service Desk.

## Scenario
Northwind moves e-mail and files to Microsoft 365. IT has to:
1. Create users and assign licences automatically (no manual licence clicking)
2. Enforce MFA for everyone and block old, insecure sign-in protocols
3. Set up shared mailboxes for `info@` and `buchhaltung@`
4. Offboard leavers safely: block sign-in, revoke sessions, keep the mailbox for the team

## Tenant design
| Item | Value |
|---|---|
| Tenant | Microsoft 365 Business Premium trial (25 licences, includes Entra ID P1 + Intune) |
| Domain | `northwindlabcka.onmicrosoft.com` (created 2026-12-20; a custom domain is optional for the lab) |
| Licensing | **Group-based:** member of `LIC_M365_BusinessPremium` → licence assigned automatically |
| Admin model | Daily work with a normal account; admin roles only on separate `adm-` accounts; 2 break-glass accounts excluded from CA |
| Usage location | `DE` (required before a licence can be assigned) |

## Guides
| # | Topic | Guide |
|---|---|---|
| 1 | Tenant setup, admin accounts, break-glass | [docs/01-tenant-setup.md](docs/01-tenant-setup.md) |
| 2 | User lifecycle and group-based licensing | [docs/02-user-lifecycle.md](docs/02-user-lifecycle.md) |
| 3 | MFA and Conditional Access baseline | [docs/03-mfa-conditional-access.md](docs/03-mfa-conditional-access.md) |
| 4 | Exchange Online: shared mailboxes, groups, permissions | [docs/04-exchange-online.md](docs/04-exchange-online.md) |

## Scripts (Microsoft Graph PowerShell SDK)
| Script | What it does |
|---|---|
| [`New-M365User.ps1`](scripts/New-M365User.ps1) | Creates cloud users from CSV, sets usage location, adds them to the licence group and department group, temporary password |
| [`Invoke-M365Offboarding.ps1`](scripts/Invoke-M365Offboarding.ps1) | Blocks sign-in, revokes sessions, removes groups/licences, converts the mailbox to shared and grants the manager access, sets an auto-reply |
| [`Get-M365MfaReport.ps1`](scripts/Get-M365MfaReport.ps1) | Lists who has / hasn't registered MFA, admins without MFA first, exports CSV |

```powershell
Install-Module Microsoft.Graph -Scope CurrentUser
Install-Module ExchangeOnlineManagement -Scope CurrentUser

.\scripts\New-M365User.ps1 -CsvPath .\data\m365-users.csv -WhatIf
.\scripts\Get-M365MfaReport.ps1   # run in PowerShell 7
```

## Conditional Access baseline
| Policy | Users | Condition | Control | Start in |
|---|---|---|---|---|
| `CA001-AllUsers-RequireMFA` | All (excl. break-glass) | All cloud apps | Require MFA | Report-only → On |
| `CA002-AllUsers-BlockLegacyAuth` | All (excl. break-glass) | Client apps: Exchange ActiveSync, other clients | Block | On |
| `CA003-Admins-RequirePhishResistantMFA` | Directory roles (Global Admin, User Admin, …) | All cloud apps | Authentication strength: phishing-resistant | Report-only |
| `CA004-AllUsers-BlockOutsideEU` | Department groups `GG_*` (staff; excl. break-glass) | Locations: all except named location "EU" (27 EU countries) | Block | Report-only |
| `CA005-AllUsers-RequireCompliantDevice` | All (excl. break-glass) | Office 365 | Require compliant device (Intune, [project 05](https://github.com/BigDougCed/05-intune-endpoint-management)) | Report-only |

## Lab evidence
- [x] Trial with recurring billing switched off: Business Premium **EEA (no Teams)** ends on 19 Jan 2027 instead of converting to paid → [screenshot](screenshots/trial-cancellation-scheduled.png)
- [x] Admin model: daily work separated from `adm-cedric` (Global Administrator), two unlicensed break-glass accounts `bg-admin1/2` → [users](screenshots/admin-accounts.png) · [Global Administrator members](screenshots/admin-roles.png)
- [x] Groups `LIC_M365_BusinessPremium` and `GG_Management/Sales/Accounting/Warehouse/IT` created with Graph PowerShell; Business Premium attached to the licence group in the M365 admin center (Entra no longer allows it) → [screenshot](screenshots/licence-group.png)
- [x] 10 Northwind users created with `New-M365User.ps1` (Graph): usage location DE, department, title, manager, licence group + department group. All 10 got Business Premium **through the group**, no licence clicked by hand; break-glass accounts stay unlicensed → [screenshot](screenshots/users-licences.png)
- [x] Authentication methods: Authenticator, passkeys/FIDO2 and Temporary Access Pass on, SMS and voice off → [screenshot](screenshots/auth-methods.png)
- [x] Conditional Access CA001–CA004 created in **report-only**, break-glass accounts excluded everywhere → [screenshot](screenshots/ca-policies.png)
- [x] What If: Anna Schmidt · Office 365 Exchange Online · Windows · modern authentication clients · USA (8.8.8.8) → CA001 (MFA) and CA004 (block) apply → [screenshot](screenshots/ca-whatif-usa.png). The same test for `bg-admin1` first showed CA001 and CA003 applying: the break-glass exclusion was missing. Fixed, now all 4 policies list *Benutzer und Gruppen* as the reason they don't apply → [screenshot](screenshots/ca-whatif-breakglass.png) ([details](docs/03-mfa-conditional-access.md#testing))
- [x] Real sign-in as Anna: sign-in log › Report-only shows **CA001 – Nur Bericht: Erfolgreich** (MFA satisfied) → [screenshot](screenshots/ca-report-only.png) (location and IP removed)
- [x] Anna registered the Microsoft Authenticator herself at aka.ms/mysecurityinfo → [screenshot](screenshots/mfa-registration.png). With security defaults, new users may skip registration for 14 days, so the help desk walks them through it on day one
- [x] Go-live: security defaults off, **CA001 and CA002 On** (Anna now must approve in the Authenticator), CA003/CA004 still report-only. Disabling security defaults added 4 Microsoft-managed policies that did not exclude break-glass: exclusions added → [screenshot](screenshots/ca-policies-on.png) · [details](docs/03-mfa-conditional-access.md#go-live-2026-12-21)
- [x] Shared mailboxes `info@` (Management, Sales) and `buchhaltung@` (Accounting), FullAccess + SendAs granted by department → [screenshot](screenshots/shared-mailbox.png) · [details](docs/04-exchange-online.md#shared-mailboxes)
- [x] `Get-M365MfaReport.ps1`: 2 of 13 OK, 2 CRITICAL (break-glass, by design: FIDO2 key needed in production), 9 HIGH (forced to register by CA001 at next sign-in) → [screenshot](screenshots/mfa-report.png) · [assessment](docs/03-mfa-conditional-access.md#mfa-registration-report-2026-12-22)
- [x] Offboarding REQ-1077 (Jürgen Müller) with `Invoke-M365Offboarding.ps1`: sign-in blocked, mailbox → shared for the manager, auto-reply, licence freed, groups, distribution list and `info@` rights removed. The test found a bug (false log line for the distribution list), fixed → [screenshot](screenshots/m365-offboarding.png) · [details](docs/02-user-lifecycle.md#lab-test-leaver-req-1077-2026-12-22)

## Help desk scenarios practised
| Ticket | Resolution |
|---|---|
| "I got a new phone, the Authenticator doesn't work anymore" | Verify identity → Entra › User › Authentication methods → *Require re-register MFA* / delete old method → user re-registers at aka.ms/mysecurityinfo |
| "Outlook keeps asking for my password" | Check sign-in logs for the failure reason (CA block? legacy client?), clear credentials in Credential Manager, new Outlook profile |
| "I sent from info@, but it's not in its Sent Items" | `Set-Mailbox info -MessageCopyForSentAsEnabled $true` (done for both shared mailboxes) |
| "I can't see the shared mailbox" | FullAccess permission + AutoMapping; replication delay up to 60 min; restart Outlook |
| "Sign-in blocked" | Sign-in logs → *Conditional Access* tab shows which policy blocked and why |

## Skills shown
Microsoft 365 admin center · Entra ID (users, groups, roles, sign-in logs) · group-based licensing · MFA & Conditional Access · Exchange Online · Microsoft Graph PowerShell · ExchangeOnlineManagement module

---

<p align="center"><sub><a href="https://github.com/BigDougCed/03-powershell-ad-automation">03 PowerShell automation</a> &nbsp;·&nbsp; <a href="https://github.com/BigDougCed">Portfolio</a> &nbsp;·&nbsp; <a href="https://github.com/BigDougCed/05-intune-endpoint-management">05 Intune</a></sub></p>

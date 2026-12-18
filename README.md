<p align="center"><img src="assets/banner.svg" alt="Active Directory &amp; Group Policy" width="100%"></p>

<p align="center"><a href="https://github.com/BigDougCed/02-active-directory-gpo/actions/workflows/ci.yml"><img src="https://github.com/BigDougCed/02-active-directory-gpo/actions/workflows/ci.yml/badge.svg" alt="CI"></a> <img src="https://img.shields.io/badge/Active_Directory-0A4D8C?style=flat-square&logo=microsoft&logoColor=white" alt="Active Directory"> <img src="https://img.shields.io/badge/Group_Policy-0A4D8C?style=flat-square" alt="Group Policy"> <img src="https://img.shields.io/badge/Windows_Server_2022-0078D4?style=flat-square&logo=windows&logoColor=white" alt="Windows Server 2022"> <img src="https://img.shields.io/badge/PowerShell-5391FE?style=flat-square&logo=powershell&logoColor=white" alt="PowerShell"></p>

> [!IMPORTANT]
> **Status: built and tested in my lab (15–16 Dec 2026).** OUs, users, AGDLP groups, shares, delegation and the password policy are live and tested. All 8 GPOs exist and are linked; all four drive mappings (GPO 4), the Control Panel block (GPO 6) and the logon banner (GPO 1) are tested on a client. Three runbooks are tested against real faults. Local admins (GPO 7), wallpaper (GPO 5) and firewall (GPO 1) tested 18 Dec. Not built: the IT exemption for GPO 3, which needs a separate IT workstation OU or computer group (design note in the GPO catalogue).
> *DE: Im Lab aufgebaut und getestet; einzelne GPO-Einstellungen folgen.*

> [!NOTE]
> **Kurzfassung (DE):** Aufbau einer sauberen AD-Struktur für die fiktive *Northwind Handel GmbH*: OU-Design nach Standort/Abteilung, Berechtigungen nach dem **AGDLP-Prinzip**, Dateifreigaben mit NTFS-Rechten und 8 dokumentierte Gruppenrichtlinien (Kennwortrichtlinie, Laufwerkszuordnung, Bildschirmsperre, USB-Sperre u. a.). Alles per PowerShell reproduzierbar.

Builds on [01 – Homelab Build](https://github.com/BigDougCed/01-homelab-build) (domain `corp.northwind.internal`).

## Goals
- An OU structure that makes delegation and Group Policy easy
- Access to file shares managed **only through groups** (AGDLP), never by assigning rights to individual users
- Security and usability settings rolled out centrally with GPOs
- Everything scripted and documented, so it can be rebuilt or audited

## OU design
```
corp.northwind.internal
└── Northwind
    ├── Users
    │   ├── Management
    │   ├── Sales
    │   ├── Accounting
    │   ├── Warehouse
    │   └── IT
    ├── Computers
    │   ├── Workstations
    │   └── Laptops
    ├── Servers
    ├── Groups
    │   ├── Global          (GG_ = role / department groups)
    │   └── DomainLocal     (DL_ = permission groups)
    ├── ServiceAccounts
    └── Disabled            (leavers, see project 03)
```
Why: GPOs are linked to OUs, so **users and computers are separated** (user settings vs. computer settings), and *Disabled* keeps leaver accounts out of all policies. Details: [docs/ou-design.md](docs/ou-design.md)

## Permissions with AGDLP
**A**ccounts → **G**lobal groups → **D**omain **L**ocal groups → **P**ermissions

| Share | DL group (Read) | DL group (Modify) | Members (global groups) |
|---|---|---|---|
| `\\NW-DC01\Sales` | `DL_FS_Sales_R` | `DL_FS_Sales_M` | M: `GG_Sales` · R: `GG_Management` |
| `\\NW-DC01\Accounting` | `DL_FS_Accounting_R` | `DL_FS_Accounting_M` | M: `GG_Accounting` · R: `GG_Management` |
| `\\NW-DC01\Warehouse` | `DL_FS_Warehouse_R` | `DL_FS_Warehouse_M` | M: `GG_Warehouse` · R: `GG_Sales` |
| `\\NW-DC01\Public` | – | `DL_FS_Public_M` | M: `GG_AllStaff` |

A new sales employee only needs to be added to `GG_Sales`, and all their access follows automatically. Details: [docs/permissions-agdlp.md](docs/permissions-agdlp.md)

## Group Policy catalogue
| # | GPO | Linked to | What it does |
|---|---|---|---|
| 1 | `C_Security_Baseline` | Computers | Firewall on, SMBv1 off, LLMNR off, show logon banner |
| 2 | `C_Screen_Lock` | Computers | Lock screen after 10 min inactivity |
| 3 | `C_USB_Storage_Block` | Computers/Workstations | Block removable storage (IT PCs exempt via a separate OU or computer group) |
| 4 | `U_Drive_Mappings` | Users | S: Sales, A: Accounting, W: Warehouse, P: Public, via item-level targeting on group |
| 5 | `U_Desktop_Wallpaper` | Users | Company wallpaper + intranet homepage in Edge |
| 6 | `U_Control_Panel_Restrict` | Users (not IT) | Block Control Panel and PC settings for standard users (IT exempt) |
| 7 | `C_Local_Admins` | Computers | Group Policy Preference (*Update*): adds `GG_IT_Admins` to the local Administrators group, keeps existing members |
| 8 | Default Domain Policy | Domain | Password: 12+ chars, complexity, lockout after 5 tries for 15 min |

Prefix `C_` = computer settings only, `U_` = user settings only (the unused half is disabled for faster processing). Settings and screenshots: [docs/gpo-catalog.md](docs/gpo-catalog.md)

## Build it
```powershell
# On NW-DC01 as Domain Admin. Preview first, then run for real
.\scripts\Build-ADStructure.ps1 -WhatIf
.\scripts\Build-ADStructure.ps1
.\scripts\New-LabGPOs.ps1
```
Users are created in [project 03](https://github.com/BigDougCed/03-powershell-ad-automation).

## Lab evidence
- [x] ADUC: OU tree with the Sales OU (Anna Schmidt, Jürgen Müller) → [screenshot](screenshots/ou-tree.png)
- [x] 9 users from the ticket project, each in their department OU with title → [screenshot](screenshots/ad-users.png)
- [x] AGDLP chain: anna.schmidt → `GG_Sales` → `DL_FS_Sales_M` → [screenshot](screenshots/agdlp-membership.png)
- [x] NTFS on `C:\Shares\Sales`: inheritance off, only SYSTEM, Administrators, `DL_FS_Sales_M` (Modify), `DL_FS_Sales_R` (Read & execute) → [screenshot](screenshots/ntfs-sales.png)
- [x] GPMC: computer GPOs linked to `Computers`, user GPOs linked to `Users` (`C_USB_Storage_Block` sits on `Workstations`) → [screenshot](screenshots/gpmc.png)
- [x] `gpresult /r /scope:user` on NW-WS-001 as anna.schmidt: U_Drive_Mappings, U_Desktop_Wallpaper, U_Control_Panel_Restrict applied from NW-DC01 → [screenshot](screenshots/gpresult.png); her token contains `GG_Sales` **and** the DL groups `DL_FS_Sales_M`, `DL_FS_Warehouse_R`, `DL_FS_Public_M` → [screenshot](screenshots/gpresult-groups.png)
- [x] Drive mappings (Group Policy Preferences, S: with item-level targeting on `GG_Sales` or `GG_Management`, P: for everyone) → [GPP editor](screenshots/drive-maps.png) · [Anna sees S: and P:](screenshots/drive-mapping-anna.png)
- [x] Control Panel blocked for Anna by `U_Control_Panel_Restrict` → [screenshot](screenshots/control-panel-blocked.png)
- [x] Access test on NW-WS-001: anna.schmidt is **denied** on `\\NW-DC01\Accounting` → [screenshot](screenshots/access-denied.png)
- [x] Delegation: `GG_Sales_Leads` may reset passwords in the Sales OU only. Tested with Anna's credentials: reset of juergen.mueller (Sales) works, sabine.weiss (Accounting) → **Access is denied** → [screenshot](screenshots/delegation-test.png)
- [x] Security filtering: `GG_IT_Admins` → **Deny** "Apply group policy" on the user policy `U_Control_Panel_Restrict`, so IT keeps the Control Panel → [screenshot](screenshots/gpo-deny-it.png)
- [x] Logon banner from `C_Security_Baseline` (*Interactive logon: Message title/text*) shown on NW-WS-001 before sign-in → [screenshot](screenshots/logon-banner.png)
- [x] All four drive mappings in `U_Drive_Mappings`: S: Sales, P: Public, A: Accounting (`GG_Accounting` OR `GG_Management`), W: Warehouse (`GG_Warehouse` OR `GG_Sales`) → [GPP editor](screenshots/drive-maps-all.png). Anna (Sales) gets S:, P: and W: (read), but no A: → [screenshot](screenshots/drive-mapping-sales.png). First attempt: W: missing because the targeting was wrong; fixed in the *Targeting* editor
- [x] Local admins via `C_Local_Admins`: Group Policy Preference *Local Group*, action **Update**, adds `GG_IT_Admins` without deleting members → [GPP](screenshots/local-admins-gpp.png). On NW-WS-001 the Administrators group now holds `NORTHWIND\GG_IT_Admins` next to Domain Admins, the built-in Administrator and the break-glass account `labadmin` → [screenshot](screenshots/local-admins-result.png). Tom Becker (IT) gets `BUILTIN\Administrators` in his token, marked *Group used for deny only* in a normal window: UAC keeps admin rights filtered until he chooses *Run as administrator* → [screenshot](screenshots/local-admins-tom.png)
- [x] Company wallpaper with the service desk number via `U_Desktop_Wallpaper`, image generated with [New-NorthwindWallpaper.ps1](scripts/New-NorthwindWallpaper.ps1) into NETLOGON → [Anna's desktop](screenshots/wallpaper.png). First version was cut off: *Fill* crops the sides of a 16:9 image on a 4:3 screen, so the text now sits in a safe zone
- [x] Firewall via `C_Security_Baseline`: all three profiles on (inbound block, outbound allow), plus one inbound rule *NW - ICMP Echo from LAN (Service Desk)* for 10.10.10.0/24, Domain profile only. Ping from NW-DC01 to NW-WS-001: timed out before, replies after `gpupdate` → [ping](screenshots/firewall-ping.png); rule shown in the RSOP policy store, i.e. it comes from Group Policy → [client](screenshots/firewall-gpo.png)

## Runbooks
Step-by-step guides for the service desk, written from the lab tests:
- [RB-AD-01: Account keeps getting locked out](docs/runbooks/RB-AD-01-account-lockout.md): verify, unlock, find the source with event 4740, remove the stale password (tested with [INC-1001](https://github.com/BigDougCed/06-helpdesk-ticketing-zammad/blob/main/tickets/INC-1001-account-locked.md))
- [RB-AD-02: A Group Policy doesn't apply](docs/runbooks/RB-AD-02-gpo-not-applying.md): OU, groups, `whoami /groups`, `gpresult`, sign-out vs. `gpupdate` (tested with [INC-1005](https://github.com/BigDougCed/06-helpdesk-ticketing-zammad/blob/main/tickets/INC-1005-drive-mapping.md))
- [RB-AD-03: Trust relationship failed](docs/runbooks/RB-AD-03-trust-relationship.md): local sign-in, `Test-ComputerSecureChannel -Repair`, rejoin only as a last resort (tested in the lab: [error](screenshots/trust-error.png), [repair](screenshots/trust-repair.png))

## Troubleshooting notes
| Symptom | Check |
|---|---|
| GPO not applied | `gpupdate /force`, `gpresult /h report.html`; is the object in the linked OU? Security filtering? |
| Drive mapping missing | User in the right `GG_` group? Logged off/on after the change (group tokens are only refreshed at logon) |
| Standard user can't log in to a Hyper-V VM: *"you need the right to sign in through Remote Desktop Services"* ([screenshot](screenshots/login-error-anna.png)) | Hyper-V **Enhanced Session** logs in over RDP, and only admins / *Remote Desktop Users* may do that. Switch the VM window to the basic console (*View → Enhanced Session* off). Correct security behaviour, not an AD problem |
| "Access denied" on share | Effective Access tab in NTFS; share permission vs. NTFS permission (the most restrictive one wins) |

## Skills shown
Active Directory · OU design · AGDLP · NTFS & share permissions · Group Policy (GPMC, GPP, item-level targeting) · PowerShell (ActiveDirectory, GroupPolicy, SmbShare modules)

---

<p align="center"><sub><a href="https://github.com/BigDougCed/01-homelab-build">01 Homelab</a> &nbsp;·&nbsp; <a href="https://github.com/BigDougCed">Portfolio</a> &nbsp;·&nbsp; <a href="https://github.com/BigDougCed/03-powershell-ad-automation">03 PowerShell automation</a></sub></p>

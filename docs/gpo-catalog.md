# GPO catalogue: settings in detail

The empty GPOs are created and linked by [`New-LabGPOs.ps1`](../scripts/New-LabGPOs.ps1). The registry-based settings marked ⚙️ are also set by the script; the others are configured in the Group Policy Management Editor (paths below).

## 1. `C_Security_Baseline` → `OU=Computers`
| Setting | Path | Value |
|---|---|---|
| Windows Defender Firewall: all profiles on | Computer › Policies › Windows Settings › Security Settings › Windows Defender Firewall with Advanced Security › *Properties* (Domain, Private, Public) | On; inbound Block, outbound Allow |
| Inbound rule *NW - ICMP Echo from LAN (Service Desk)* | same › Inbound Rules › Custom | ICMPv4 Echo Request, remote 10.10.10.0/24, Domain profile, Allow |
| ⚙️ Turn off multicast name resolution (LLMNR) | Computer › Admin Templates › Network › DNS Client | Enabled |
| Logon banner title/text | Computer › Policies › Windows Settings › Security Settings › Local Policies › Security Options › *Interactive logon: Message title/text* | "Northwind Handel GmbH - IT systems" / "Authorised use only. Access is logged. …" |
| SMBv1 | Removed via `Disable-WindowsOptionalFeature SMB1Protocol` (off by default on Win11) | Off |

## 2. `C_Screen_Lock` → `OU=Computers`
| Setting | Path | Value |
|---|---|---|
| ⚙️ Interactive logon: Machine inactivity limit | Security Options | 600 seconds |

## 3. `C_USB_Storage_Block` → `OU=Workstations`
| Setting | Path | Value |
|---|---|---|
| ⚙️ All Removable Storage classes: Deny all access | Computer › Admin Templates › System › Removable Storage Access | Enabled |
| Exemption for IT | Move IT's own PCs to a separate OU (e.g. `Computers\IT`) that this GPO is not linked to, or Deny "Apply group policy" for a **computer** group (e.g. `GG_IT_Workstations`) | IT PCs may use USB sticks |

> **Design note (found while building the lab):** this is a *computer* policy, so security filtering is checked against the **computer account**, not the logged-on user. A Deny for the user group `GG_IT_Admins` would have no effect here. User groups only work for filtering *user* policies such as `U_Control_Panel_Restrict`.

## 4. `U_Drive_Mappings` → `OU=Users`
User › Preferences › Windows Settings › Drive Maps

| Drive | Path | Item-level targeting |
|---|---|---|
| S: | `\\NW-DC01\Sales` | Security group `GG_Sales` **or** `GG_Management` |
| A: | `\\NW-DC01\Accounting` | `GG_Accounting` or `GG_Management` |
| W: | `\\NW-DC01\Warehouse` | `GG_Warehouse` or `GG_Sales` |
| P: | `\\NW-DC01\Public` | none (everyone) |

Action: **Replace**, *Reconnect* on, label = share name.

## 5. `U_Desktop_Wallpaper` → `OU=Users`
| Setting | Path | Value |
|---|---|---|
| Desktop Wallpaper | User › Admin Templates › Desktop › Desktop | `\\corp.northwind.internal\NETLOGON\northwind-wallpaper.jpg`, Fill (image from `scripts/New-NorthwindWallpaper.ps1`) |
| ⚙️ Edge homepage + Home button | User › Admin Templates › Microsoft Edge › Startup, home page and new tab page (needs Edge ADMX) | `https://intranet.northwind.internal` |

## 6. `U_Control_Panel_Restrict` → `OU=Users` (Deny for `GG_IT_Admins`)
| Setting | Path | Value |
|---|---|---|
| ⚙️ Prohibit access to Control Panel and PC settings | User › Admin Templates › Control Panel | Enabled |

## 7. `C_Local_Admins` → `OU=Computers`
Computer › Preferences › Control Panel Settings › **Local Users and Groups** → New › Local Group:

| Field | Value |
|---|---|
| Action | **Update** |
| Group name | Administrators (built-in) |
| Delete all member users / groups | **unticked** |
| Members | Add `NORTHWIND\GG_IT_Admins` (pick it with the … button so the SID is stored) |

**Why not Restricted Groups?** *Restricted Groups* replaces the whole membership: every account not listed is removed, including a local break-glass admin such as `labadmin`. The preference with *Update* only adds. Use Restricted Groups only when you deliberately want to enforce an exact list.

**Tested 2026-12-18:** `Get-LocalGroupMember Administrators` on NW-WS-001 shows `NORTHWIND\GG_IT_Admins` plus the existing members; Tom Becker's token contains `BUILTIN\Administrators` (filtered by UAC until he elevates).
(Modern alternative: Intune *Account protection* policy or Windows LAPS, see project 05.)

## 8. Default Domain Policy → domain root
Computer › Policies › Windows Settings › Security Settings › Account Policies

| Setting | Value |
|---|---|
| Minimum password length | 12 |
| Password must meet complexity requirements | Enabled |
| Maximum password age | 365 days (current NIST/BSI guidance: change on suspicion, not too often) |
| Account lockout threshold | 5 invalid attempts |
| Lockout duration / reset counter | 15 minutes |

## Testing a GPO
```cmd
gpupdate /force
gpresult /r /scope:user
gpresult /h C:\Temp\gpo.html
```
GPMC → *Group Policy Results* wizard shows which GPO won when settings conflict.

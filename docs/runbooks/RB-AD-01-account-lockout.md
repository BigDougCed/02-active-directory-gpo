# RB-AD-01: User account keeps getting locked out

**Audience:** 1st/2nd-level service desk · **Tested in the lab:** 2026-12-16 ([INC-1001](https://github.com/BigDougCed/06-helpdesk-ticketing-zammad/blob/main/tickets/INC-1001-account-locked.md)) · **Time:** 10–30 min

## When to use
- "I'm locked out again", especially **after a password change**
- The lockout comes back after you unlock the account

Policy in this domain: **5 wrong passwords within 15 minutes → locked for 15 minutes** (Default Domain Policy, [project 02](../../README.md)).

## 1. Verify the caller
Call back on the number in the directory, or check two facts only the user knows. **Never** unlock or reset for an unverified caller.

## 2. Confirm the lockout (NW-DC01 or any PC with RSAT)
```powershell
Get-ADUser <sam> -Properties LockedOut, BadLogonCount, LastBadPasswordAttempt, PasswordLastSet |
  Select-Object Name, LockedOut, BadLogonCount, LastBadPasswordAttempt, PasswordLastSet
```
| Result | Meaning |
|---|---|
| `LockedOut: True` | Locked: continue |
| `LockedOut: False`, user still can't log in | Not a lockout: wrong password, expired password or a disabled account (`Enabled`) |
| `PasswordLastSet` recent | Strong hint: an **old password is saved somewhere** |

## 3. Unlock first (the user can work again)
```powershell
Unlock-ADAccount <sam>
```
Tell the user it may lock again until the cause is found.

## 4. Find the lockout source: event 4740
Search the **PDC emulator** (`(Get-ADDomain).PDCEmulator`; in this lab NW-DC01):
```powershell
Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4740} -MaxEvents 20 |
  Where-Object { $_.Properties[0].Value -eq '<sam>' } |
  Select-Object TimeCreated, @{n='User';e={$_.Properties[0].Value}}, @{n='Source';e={$_.Properties[1].Value}}
```
The **Source** (*Caller Computer Name*) is the PC or server that sent the wrong password.

No 4740 events at all? Check that auditing is on: `auditpol /get /subcategory:"User Account Management"` must show *Success*.

## 5. Find the old password on the source computer
Check in this order:

| Where | How |
|---|---|
| Credential Manager | `cmdkey /list`, remove with `cmdkey /delete:<target>` |
| Mapped drives with saved credentials | `net use`, reconnect without them |
| Phone / tablet with company mail | Update the password in the mail app (shows as the Exchange/ActiveSync server) |
| Scheduled tasks / services running as the user | `Get-ScheduledTask`, `Get-CimInstance Win32_Service` and check *RunAs* / *StartName* |
| Old RDP sessions | `quser /server:<name>`, log the session off |

## 6. Verify
Next day (or after 30 min): no new 4740 events for the user, `BadLogonCount` stays at 0.

## Document in the ticket
Lockout source, what was stored there, what was removed. Close only after the check in step 6.

## Prevention
- Shared PCs: GPO *Network access: Do not allow storage of passwords and credentials for network authentication*
- KB for users: "After changing your password, update it on your phone too"

## Lab notes
- `net use` with the same wrong password only reached the DC 3 times out of 6: the client stops resending identical failed credentials.
- The DC still had the US time zone of the evaluation image. Event times looked 9 hours off until `Set-TimeZone -Id "W. Europe Standard Time"`.

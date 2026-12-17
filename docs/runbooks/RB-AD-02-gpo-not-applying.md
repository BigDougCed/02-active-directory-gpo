# RB-AD-02: A Group Policy doesn't apply (drive missing, setting not there)

**Audience:** 1st/2nd-level service desk · **Tested in the lab:** 2026-12-15/16 ([INC-1005](https://github.com/BigDougCed/06-helpdesk-ticketing-zammad/blob/main/tickets/INC-1005-drive-mapping.md)) · **Time:** 10–30 min

## When to use
- A network drive is missing for one user, but colleagues have it
- A setting (screen lock, USB block, Control Panel block) works on one PC but not on another

## 1. Is the user or PC in the right place?
On the DC:
```powershell
Get-ADUser <sam> | Select-Object DistinguishedName          # in the right department OU?
Get-ADComputer <pc> | Select-Object DistinguishedName       # in OU=Workstations, not CN=Computers?
Get-ADPrincipalGroupMembership <sam> | Select-Object Name    # in the right GG_ group?
```
Objects in the default `CN=Users` / `CN=Computers` containers get **no** Northwind GPOs: those are containers, not OUs.

## 2. What does the client see? (in the **user's own** session)
```
whoami /groups | findstr GG_
gpresult /r /scope:user
```
| Result | Meaning → fix |
|---|---|
| Group missing in `whoami /groups`, but present in AD | Group added **after** sign-in → **sign out and in** (`gpupdate` is not enough) |
| GPO under *filtered out* → *Denied (Security)* | Security filtering, e.g. the Deny for `GG_IT_Admins` |
| GPO not listed at all | Not linked to the user's/PC's OU, or the GPO half is disabled |
| GPO applied, drive still missing | Item-level targeting doesn't match (check the group in the Drive Map's *Targeting*) |

Run `whoami` in the user's session, not in an admin window: it shows the groups of whoever runs that window.

Computer policies: `gpresult /r /scope:computer` in an **admin** window.

## 3. Refresh and test
```
gpupdate /force
```
Then sign out and in. Windows 11 often signs in before all policies are processed (fast logon), so some settings only appear at the **second** sign-in.

## 4. Still not working?
- `gpresult /h C:\Temp\gp.html`: full report with errors per extension
- Event Viewer → *Applications and Services Logs → Microsoft → Windows → GroupPolicy → Operational*
- Is the DC reachable and is DNS right? `nltest /dsgetdc:corp.northwind.internal`, `ipconfig /all` (DNS must be 10.10.10.10)

## Common design trap
Computer policies (e.g. `C_USB_Storage_Block`) are filtered by the **computer account**. A Deny for a *user* group has no effect there. Exempt IT PCs with a separate OU or a computer group instead.

## Lab notes
- A new drive mapping (W:) didn't appear for a Sales user: the item-level targeting was wrong. Check *Common → Targeting* first: several groups must be joined with **OR**; with AND the user must be in all of them.
- Standard users couldn't sign in to the Hyper-V VM in *Enhanced Session* (that uses RDP). Switch to the basic console: not a GPO problem.
- If the DC is off, clients time out on every DNS lookup. Start the DC first.

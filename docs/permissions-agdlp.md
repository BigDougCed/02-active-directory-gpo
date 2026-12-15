# File share permissions (AGDLP)

## The principle
```
anna.schmidt ──► GG_Sales ──► DL_FS_Sales_M ──► NTFS "Modify" on D:\Shares\Sales
(Account)       (Global)      (Domain Local)     (Permission)
```
- **Global groups** describe *who* someone is (department, role)
- **Domain local groups** describe *what* access exists on a resource
- Permissions are only ever given to DL groups

Benefits: a new hire needs one group membership; an audit ("who can open Accounting?") means checking one DL group; renaming departments doesn't touch NTFS.

## Share vs. NTFS permissions
| Layer | Setting | Why |
|---|---|---|
| Share permission | `Authenticated Users`: **Change**; `Administrators`: Full | Keep the share layer simple |
| NTFS permission | DL groups as listed below | The fine-grained control happens here |

The **most restrictive** of the two applies over the network.

## NTFS layout (`D:\Shares`, or `C:\Shares` if NW-DC01 has only one disk)
| Folder | Inheritance | ACL |
|---|---|---|
| `Sales` | Disabled, explicit ACL | SYSTEM: Full · Administrators: Full · `DL_FS_Sales_M`: Modify · `DL_FS_Sales_R`: Read & Execute |
| `Accounting` | Disabled | SYSTEM: Full · Administrators: Full · `DL_FS_Accounting_M`: Modify · `DL_FS_Accounting_R`: Read & Execute |
| `Warehouse` | Disabled | SYSTEM · Administrators · `DL_FS_Warehouse_M`: Modify · `DL_FS_Warehouse_R`: Read & Execute |
| `Public` | Disabled | SYSTEM · Administrators · `DL_FS_Public_M`: Modify |

**Access-based enumeration (ABE)** is enabled on every share. ABE hides the files and folders *inside* a share that a user can't open. It does **not** hide the share names in the `\\NW-DC01` list: in the lab test, Anna saw all four shares (plus the DC's own SYSVOL and NETLOGON), and opening `Accounting` gave *Access denied*. That is the security boundary that matters.

To also hide departments from each other in Explorer, use one share (e.g. `\\NW-DC01\Data`) with ABE and the department folders as subfolders, or hide shares with a `$` at the end of the name.

## Verify
```powershell
Get-ADGroupMember DL_FS_Sales_M
Get-ADPrincipalGroupMembership anna.schmidt | Select-Object Name
(Get-Acl D:\Shares\Sales).Access | Format-Table IdentityReference, FileSystemRights, IsInherited
```
Or GUI: folder → *Properties → Security → Advanced → Effective Access* → choose a user.

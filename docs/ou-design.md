# OU design decisions

| Decision | Reason |
|---|---|
| One top-level OU `Northwind` instead of using the default `Users`/`Computers` containers | Default containers are not OUs, so GPOs can't be linked to them. A single root OU also makes delegation easy |
| Users and computers in separate OUs | User GPOs and computer GPOs can be linked independently; avoids loopback processing |
| Department OUs under `Users` | Department-specific GPOs (e.g. Sales drive mapping) and delegation (a team lead resets passwords for their department) |
| `Workstations` vs `Laptops` | Laptops get different settings (BitLocker, VPN, power plans) |
| `Groups\Global` and `Groups\DomainLocal` | Keeps AGDLP visible; role groups and permission groups are never mixed |
| `ServiceAccounts` | Excluded from password-expiry GPO tests, protected from accidental deletion, easy to audit |
| `Disabled` | Leaver accounts stay for 30 days (mailbox/data hand-over) without receiving any policies |

## Redirect default containers
New computers that are joined without an OU path land in `CN=Computers`. Redirect them so they get policies immediately:

```powershell
redircmp "OU=Workstations,OU=Computers,OU=Northwind,DC=corp,DC=northwind,DC=internal"
redirusr "OU=Users,OU=Northwind,DC=corp,DC=northwind,DC=internal"
```

## Delegation example
Allow the Sales team lead to reset passwords only in the Sales OU:
ADUC → right-click `Sales` → *Delegate Control* → `GG_Sales_Leads` → *Reset user passwords and force password change at next logon*.

## Naming conventions
| Object | Pattern | Example |
|---|---|---|
| User logon name | `firstname.lastname` | `anna.schmidt` |
| Global group | `GG_<Department/Role>` | `GG_Sales` |
| Domain local group | `DL_<Resource>_<Object>_<R/M/F>` | `DL_FS_Sales_M` |
| GPO | `C_` / `U_` + purpose | `C_Screen_Lock` |
| Workstation | `NW-WS-` + 3-digit number | `NW-WS-001` |
| Laptop | `NW-NB-` + 3-digit number | `NW-NB-001` |

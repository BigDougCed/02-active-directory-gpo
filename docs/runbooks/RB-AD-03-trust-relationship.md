# RB-AD-03: "The trust relationship between this workstation and the primary domain failed"

**Audience:** 2nd-level service desk · **Time:** 10–15 min

## When to use
Domain users can't sign in to one PC and see the message above. Typical causes:
- The PC (or VM) was **restored from an old snapshot/image**, so its machine password is older than the one AD knows
- Someone **reset** the computer account in AD
- The computer account was deleted and recreated

## 1. Sign in locally
Use a **local** admin account (`.\Administrator`, or the LAPS password). Domain accounts don't work on this PC right now.
Without a local admin: disconnect the network cable and sign in with cached domain admin credentials.

## 2. Confirm
```powershell
Test-ComputerSecureChannel -Verbose
```
`False` → the secure channel between PC and domain is broken.

## 3. Repair without leaving the domain
```powershell
Test-ComputerSecureChannel -Repair -Credential NORTHWIND\<admin>
```
`True` → done. Restart the PC and sign in with a domain account.

Alternative (same effect): `Reset-ComputerMachinePassword -Server NW-DC01 -Credential NORTHWIND\<admin>`

## 4. Only if the repair fails
Rejoin: remove the PC from the domain (workgroup `TEMP`), restart, join again, restart. Group memberships of the computer account are lost if it was deleted, so re-add them (e.g. to computer groups used for GPO filtering) and move the account back to `OU=Workstations`.

## 5. Verify
```
nltest /sc_verify:corp.northwind.internal
whoami
```

## Prevention
- Don't revert domain-joined VMs to snapshots older than about 30 days (machine password change interval), or repair the channel right after reverting
- Never "Reset account" on a computer object unless you plan to rejoin it

## Lab reproduction
Planned on NW-WS-001: ADUC → `Workstations` → right-click NW-WS-001 → *Reset Account* → sign-in fails with the trust message → repair with step 3.

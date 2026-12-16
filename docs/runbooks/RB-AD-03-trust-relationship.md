# RB-AD-03: "The trust relationship between this workstation and the primary domain failed"

**Audience:** 2nd-level service desk · **Tested in the lab:** 2026-12-16 · **Time:** 10–15 min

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
✅ **Tested 2026-12-16** on NW-WS-001.

| Step | What I did | Result |
|---|---|---|
| Prepare | Set a new password for the local admin `labadmin` **while the trust still worked**. The domain password policy (12+ characters, complexity) also applies to local accounts on domain members, so the first attempt was rejected | Way back in confirmed with `.\labadmin` |
| Break | NW-DC01: ADUC → `Workstations` → NW-WS-001 → *Reset Account*; restart NW-WS-001 | Domain sign-in refused: *"The trust relationship between this workstation and the primary domain failed."* → [screenshot](../../screenshots/trust-error.png) |
| Repair | Signed in as `.\labadmin`: `Test-ComputerSecureChannel` → **False** (*secure channel … is broken*), `-Repair -Credential NORTHWIND\Administrator` → **True**, test again → **True** (*in good condition*) → [screenshot](../../screenshots/trust-repair.png) | |
| Verify | Signed in as `NORTHWIND\Administrator` | Works: no rejoin, no restart needed |

**Lesson:** check that you know a local admin password **before** you need it. In a company, Windows LAPS stores a unique local admin password per PC in AD or Entra ID.

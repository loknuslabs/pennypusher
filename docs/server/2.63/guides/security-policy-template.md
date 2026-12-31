# Security policy template

A starting point for the owner of a small, self-hosted installation who needs written policies, for example because
[Plaid asks for them](bank-sync.md#plaids-security-questions). It is not legal advice.

!!! warning "Write down what you do, not what sounds good"
    Replace everything in `[brackets]`, delete the rules you don't follow, and put the missing ones in place before you
    approve the policy. Never confirm a policy to anyone while it describes something you don't do.

Copy everything below this line into your own document.

---

## Information security policy

**Objective.** Keep the financial data in PennyPusher confidential, accurate and available, and give access only to the
people named here.

**Scope.** This policy covers the PennyPusher installation at `[address]`, the server it runs on, its database and backups,
the computers used to manage it, and the accounts used to run it: `[Plaid, email, domain, hosting and others]`.

**Accountability.** `[Name]` owns and operates this installation and is responsible for every control below.

1. **Encryption.** Traffic from the internet uses HTTPS. Bank tokens and provider keys are encrypted in the database.
   Backups are stored only on an encrypted drive, because they hold those secrets in plain text.
2. **Secrets.** Keys, passwords and tokens stay out of source code, logs and screenshots. A secret that may have leaked is
   replaced within `[1 day]`.
3. **Exposure.** Only the services PennyPusher needs can be reached from the internet. The database cannot. Server
   administration is reached only `[from the home network / through a sign-in that requires two-factor]`.
4. **Vulnerability scanning.** The Docker images, the server and the computers used to manage it are scanned at least every
   `[month]` with `[tool]`.
5. **Updates.** Critical findings are fixed within `[7]` days, high findings within `[30]` days and the rest within `[90]`
   days. Automatic security updates are on.
6. **Backups.** A backup runs every `[day]`, and a restore is tested at least once a `[year]`.
7. **Third parties.** Bank data comes in through `[Plaid]`. It is not sold, and it is shared only with
   `[nobody / the services you connected, such as an AI provider]`.

**If something goes wrong:**

1. Take PennyPusher off the internet and sign out all sessions.
2. Disconnect the banks, check that their sign-ins have ended, and replace the affected keys and passwords.
3. Tell `[Plaid and the people whose data is affected]` if their data or keys may be involved.
4. Fix the cause, restore from a clean backup if needed, and write down what happened.

## Access control policy

Access is denied unless it is listed here.

| Role | Can do | Held by |
| ---- | ------ | ------- |
| Administrator | Manage the server, database, backups, settings and provider keys | `[names]` |
| User | Use PennyPusher and connect bank accounts | `[names]` |
| Service account | Only what one automated job needs | No person |

1. **Least privilege.** Administrator access is used only for administration. Automated jobs and keys get the narrowest
   permissions that work.
2. **Two-factor sign-in** is required for PennyPusher administrators, the server, and `[Plaid, email and others]`.
3. **Passwords.** Each account has its own strong password in a password manager. Accounts are not shared.
4. **Granting access.** `[Name]` approves new access first, and records who, what, why and when it ends.
5. **Changing and removing access.** Access that is no longer needed is removed within `[1 day]`, with its sessions and keys.
   A lost device is signed out and its passkeys are removed at once.
6. **Review.** Every `[three months]`, `[name]` checks accounts, sessions, passkeys and keys, and removes what is unused.

## Data retention and deletion policy

| Data | Kept for | How it is deleted |
| ---- | -------- | ----------------- |
| Bank tokens and connection details | Until the bank is disconnected | The sign-in is ended at Plaid, and the connection is deleted |
| Transactions and account records | Until a person deletes them | Deleted in PennyPusher |
| Backups | `[30 days]` (`BACKUP_KEEP_DAYS`) | Older archives are deleted automatically |
| Copies of backups elsewhere | `[30 days]` | `[how]` |
| Change history | `[1 year]` (`AUDIT_KEEP_DAYS`) | Older entries are deleted automatically |
| AI chat conversations | 30 days after the last message | Deleted automatically |

1. Disconnecting a bank, or deleting a user or an environment, ends the bank sign-ins at Plaid. `[Name]` checks that none is
   left waiting.
2. Backups can hold deleted data until the last archive that contains it expires. After a restore, that data is deleted again.
3. Retired drives and devices are securely erased or destroyed.
4. Closing the installation means disconnecting every bank first, then erasing the database, backups and keys.

## Approval and review

These policies are reviewed at least once a year, and after any security incident or major change.

| Version | Approved by | Date | Changes |
| ------- | ----------- | ---- | ------- |
| 1.0 | `[name]` | `[date]` | First version |

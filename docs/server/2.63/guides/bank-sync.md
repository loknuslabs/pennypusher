# Bank sync

PennyPusher turns bank transactions into expenses, income, bills and subscription payments. Every source
(a provider) produces the same normalized transactions and feeds one import pipeline, so duplicate
detection and the budget, fund and card updates behave the same whichever provider you use.

`GET /api/v2/sync/providers` lists each provider with `available` (the server can use it) and `connected`
(the current user has linked it).

| Provider | Key | Needs | Status |
| -------- | --- | ----- | ------ |
| File import (CSV, OFX, QFX) | `file` | Nothing; works offline | Available |
| Plaid with your own keys | `plaid` | A Plaid developer account; keys in Settings → Server → Providers | Available |
| PennyPusher Connect | `connect` | A licence (hosted bank linking) | Planned |
| SimpleFIN Bridge | `simplefin` | A SimpleFIN token | Planned |

## File import

Download an export from your bank (CSV, OFX or QFX; Quicken's QFX is OFX with extra tags), then:

1. **Preview.** `POST /api/v2/sync/file/preview` as multipart form data with `pusher_key` and `file`. Nothing is
   saved. The response lists transactions (positive `amount` is money out) and leaves out rows this pusher
   already imported (`skipped_imported_count`); send `include_imported=true` to see them.
2. **Map columns if asked.** CSV columns are recognised from common header names (`Date`, `Description`,
   `Amount`, `Debit`/`Credit`, ...). When they are not, the preview answers **400** with the file's `columns`.
   Send them back as `mapping`, a JSON object:

    ```json
    {"date": "Booking date", "description": "Text", "amount": "Value", "date_format": "%d/%m/%Y"}
    ```

    Use `debit` and `credit` instead of `amount` for two-column exports. Most banks write spending as a negative
    number; set `"outflow_positive": true` if yours writes it as positive. The preview echoes the mapping it
    used, so the client can save it per bank.
3. **Import.** `POST /api/v2/sync/file/transactions/ingest/<entity>` with `entity` one of `expense`, `income`,
   `bill` or `subscription`. The body matches the Plaid ingest endpoints, with `transaction_id` from the preview
   on each item. Each item succeeds or fails on its own; check `failed_count`.

### Duplicates

OFX and QFX carry the bank's own transaction id (`FITID`). CSV rows use an id column when one exists, otherwise a
fingerprint of date, amount and description plus the row's position among identical rows in that file. Importing
an overlapping export therefore skips what was already imported, while two identical purchases on one day stay
two transactions.

Limits: 5 MB, 10,000 rows and 200 columns per file.

## Plaid (bring your own keys)

Each server uses its owner's own Plaid account. You set it up once, then everyone on the server can connect their banks.
Read [Running Plaid safely](#running-plaid-safely) before you connect a real bank.

The steps were checked against Plaid's documentation in December 2026. Plaid changes its dashboard now and then, so follow
[Plaid's own docs](https://plaid.com/docs/) where they differ.

### 1. Try the sandbox

1. Sign up at [dashboard.plaid.com](https://dashboard.plaid.com).
2. Copy the **client ID** and the **Sandbox secret** from **Developers → Keys**. Each environment has its own secret.
3. In PennyPusher, a server admin opens **Settings → Server → Providers → Plaid**, enters both, chooses **Sandbox**, and
   uses **Test**, then **Save**.
4. Connect one of Plaid's made-up banks with its
   [test sign-in](https://plaid.com/docs/sandbox/test-credentials/).

### 2. Ask for Production access

Real banks need Plaid's approval.

- **Trial plan.** Newer teams in the US and Canada can
  [apply for a free trial](https://dashboard.plaid.com/trial-plan) with 10 bank sign-ins. Removing a bank does not give
  its place back.
- **Paid plans.** [Request Production access](https://dashboard.plaid.com/overview/request-products) for the
  *Transactions* product. Plaid asks for company information, its Master Services Agreement and a security questionnaire
  in the dashboard's compliance center. A trial team does this when it upgrades.

### 3. Fill in the app profile

Plaid asks for an application name, an icon (a 1024 x 1024 PNG), a website, a contact email and why you need the data.

!!! warning "The app profile is public"
    People see it when they connect a bank, and banks can show it too. Don't put anything in it that you want to keep
    private, such as your home server's address.

### 4. Choose your use cases

Plaid requires this before Link works in Production in the US and Canada. In the dashboard, open **Customize → Link**, find
**Data Transparency Messaging**, choose up to three use cases, and **Publish**. For personal use, *Track and manage your
finances* fits.

### 5. Banks with their own sign-in page

Many large banks open their own site to sign in (OAuth).

- **In a normal browser**, that page opens in a pop-up or a new tab, so allow pop-ups for PennyPusher. PennyPusher sends
  Plaid no redirect address, so there is none to register under **Allowed redirect URIs**.
- **Inside another app's built-in browser**, these banks can't finish the sign-in. Open PennyPusher in the normal browser
  instead.
- **Approval per bank.** Plaid registers you with these banks after you complete step 2. Most are ready within hours, but
  some, such as Fidelity and Charles Schwab, take longer. The dashboard shows each one's status under
  [US OAuth institutions](https://dashboard.plaid.com/settings/compliance/us-oauth-institutions).

### 6. Switch to Production

Back in **Settings → Server → Providers → Plaid**, enter the **Production** secret, choose **Production**, then **Test** and
**Save**. Bank sign-ins belong to one environment, so connect the banks again. The call limits on the same page apply from
now on.

### Disconnect a bank

Delete the connection under **Settings → Connections**. PennyPusher deletes its copy of the bank token and ends the sign-in at
Plaid. The same happens when you delete a user or an environment. If you use one bank sign-in in several environments, it
ends with the last one.

If Plaid can't be reached, PennyPusher keeps the token, encrypted, only to try again: first after an hour, later at most a
week apart. That needs the worker and beat containers. To check that nothing is left, or to try right away:

```bash
docker compose exec api python manage.py revoke_sign_ins
```

It prints `Still waiting: 0` when every deleted sign-in has ended. Otherwise it lists what is left and why. A sign-in can
only end while Plaid is switched on with the same keys and environment, so **disconnect your banks before you replace the
Plaid account or remove its keys**.

You can also see and end access from the other side at [my.plaid.com](https://my.plaid.com), and in the connected-apps page
of banks that have one. Such a page may still list a connection that has already ended at Plaid.

### Running Plaid safely

You are responsible for your own server, your Plaid account and the bank data they hold.

**Required**

- Use your own Plaid keys. Never share them, and keep them out of source code, logs, screenshots and problem reports.
- Use HTTPS for any server that can be reached from the internet ([Reverse Proxy](../../../install/https.md)).
- Turn on two-factor sign-in for PennyPusher administrators, Plaid, the server, and the email account behind them.
- Keep the database off the internet. Keep server administration off it too, or behind a sign-in with two-factor.
- Store backups on an encrypted drive. They contain bank tokens and the server's keys in plain text.
- Keep PennyPusher, the server and the Docker images up to date.
- Before you erase a whole installation, disconnect every bank and check that nothing is left, as above. Once the server is
  gone, nothing can end those sign-ins for you.
- If a key or token may have leaked, disconnect the affected banks, then replace the Plaid secret in the dashboard and in
  PennyPusher.

**Recommended**

- Run [daily backups](../../../manage/backup.md), let them expire, and test a restore.
- Scan the server and its Docker images for known vulnerabilities at least once a month, for example with
  [Trivy](https://trivy.dev).

### Plaid's security questions

Plaid may ask you to confirm how you protect the data, for example in its security questionnaire or in later attestations.

- The answers are about **your** installation, and you are responsible for them.
- Confirm only what you actually do. Don't copy another installation's answers, and don't confirm something because
  PennyPusher has a setting for it: check that the setting is on.
- If Plaid asks for written policies, start from the [policy template](security-policy-template.md).

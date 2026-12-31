# Integrations

Optional features are switched on by configuration. `REDIS_HOST` stays in the environment, the Discord test limits are
in the [setup wizard](setup.md), and the keys of banks, brokers and sign-in services are entered in the app.

## Redis, Celery and auto-pay

Setting `REDIS_HOST` to a Redis URL enables background processing:

```bash
REDIS_HOST=redis://redis_container:6379/0
```

- **Auto-pay** scheduled tasks run through Celery. The Compose stack runs the worker and Celery Beat as
  separate containers of the same image. Beat is a single scheduler. The API container does not start either process.
- **Discord notifications** are available only when this infrastructure is enabled.

Without `REDIS_HOST`, both features are off.

## Discord notifications

Users register Discord webhooks through the API. Webhook URLs are stored encrypted with `FERNET_KEY` (or
`SECRET_KEY` as a fallback), so set a stable key before enabling the feature.

| Wizard field | Purpose |
| ----------- | ------- |
| Discord test limit | Per-user rate limit for the webhook test endpoint (default `5/min`). Seeded from `DISCORD_TEST_THROTTLE_RATE`. |
| Wait between Discord tests | Seconds between tests of the same webhook (default `5`). Seeded from `DISCORD_TEST_COOLDOWN_SECONDS`. |

## Provider keys

A server admin enters them in the web app under **Settings → Server → Providers**. They are stored encrypted in the
database, never shown again, and work at once in every process, without a restart. Environment variables such as
`PLAID_CLIENT_ID` are not read.

| Provider | Needs |
| -------- | ----- |
| Plaid | Client ID and secret. Also here: sandbox or production, the plan's call limits, and how long balances are kept |
| SnapTrade | Client ID and consumer key |
| RentCast | API key |
| Crypto wallets | Nothing. Optional: Etherscan and CoinGecko keys, and your own Bitcoin, Ethereum and Solana lookup addresses |
| SimpleFIN, Mercury, Coinbase | Nothing from the server: each person enters their own token. An admin only switches them on |

**Test** makes one real call with the values in the form and saves nothing. For RentCast that uses one of the month's
lookups.

Switching a provider off, or removing its keys, pauses its connections. They keep their history and links and go on when
the same keys return. With the keys of another provider account, people have to sign in to their banks again. Sign-ins that were
deleted while the provider was off or unreachable can end only with the keys they were made with.

To set up a Plaid account and run it safely, see [Bank Sync](../guides/bank-sync.md#plaid-bring-your-own-keys).

Plaid's daily limits count per kind of call and never apply in the sandbox. While Plaid is off its endpoints return
`503`.

## Social login

People can sign in with Google, GitHub, Microsoft, Apple, GitLab, Discord and any number of OpenID Connect servers, such
as Authentik or Keycloak. An admin sets each one up under **Settings → Server → Providers**, which also shows the
callback address to register there. Every server needs its own registration at the service. Changes work at once; an
admin who uses two-factor confirms them first.

- **Sign in with Google, GitHub and others** in the wizard (default on, seeded from `LOKDOWN_SOCIALAUTH_ENABLED`) allows or forbids all of it.
  Changing that switch requires a restart.
- Redirect URLs use `https` when HTTPS is on or any server URL starts with `https://`, so set **Server addresses** to your
  public API URL.
- People who already have an account connect the service first, under **Settings → Your account**, and confirm it with their
  second factor or password. Until then the service doesn't sign them in, also when it has the same email address. See
  [Sign-in services](security.md#sign-in-services).
- Someone new gets an account this way only when the server allows public registration, and not when their email address
  is already used here.

## Passkeys (WebAuthn)

Set the passkey domain, name, and addresses in the wizard to match the site users sign in
from. On the first start those fields are filled from `WEBAUTHN_RP_ID`, `WEBAUTHN_RP_NAME`, and
`WEBAUTHN_ORIGINS` (or `FRONTEND_URLS` when the origin list is empty). Changing them requires a restart and
a new relying party ID invalidates existing passkeys. See
[Environment Variables](environment-variables.md#webauthn_rp_id).

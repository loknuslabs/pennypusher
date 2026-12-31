# HTTPS and other devices

## At home

Every device in your home network can open the address that the install script shows, such as `http://192.168.1.20:8080`.

- **The address can change** when your router restarts. Give the computer a fixed address in your router's settings, often called "DHCP reservation".
- **Can't connect?** Allow Docker through the firewall of the computer, for private networks only.

Two things to know about an address that starts with `http://`:

- Passwords and balances travel over your home network without encryption.
- Passkeys don't work, except on the computer itself.

!!! danger "Never open this port to the internet"

    Don't forward PennyPusher's port in your router while it uses `http://`. Anyone in between could read your password.

## Away from home, or to be safer at home

You need an address that starts with `https://`. There are three good ways.

| | Tailscale | Cloudflare Tunnel | Caddy |
| --- | --- | --- | --- |
| Who can reach it | Only your own devices | Anyone with the address | Anyone with the address |
| Your own domain | Not needed | Needed | Needed |
| Open ports in your router | No | No | Yes, 80 and 443 |
| Good for | Most people | Sharing with people outside your home | People who run their own server |

After any of these, tell PennyPusher its new address: sign in at the old address, open **Settings → Server settings**, and change **Server addresses** and **Web app addresses** to the `https://` one. PennyPusher then restarts, and only works at that address.

If you haven't installed PennyPusher yet, choose **I have a reverse proxy** in the custom installation, or use `--https-address`.

### Tailscale

[Tailscale](https://tailscale.com/kb/1017/install) makes a private network of your own devices.

1. Install it on the computer that runs PennyPusher and on your phone, and sign in to the same account.
2. In Tailscale's admin console, turn on MagicDNS and HTTPS certificates.
3. On the computer, run:

    ```bash
    tailscale serve --bg 8080
    ```

It prints an address such as `https://my-computer.my-network.ts.net`.

### Cloudflare Tunnel

You need a domain that uses Cloudflare. Traffic passes through Cloudflare, which can read it.

1. In Cloudflare's dashboard, open **Zero Trust → Networks → Tunnels** and make a tunnel.
2. Run the connector it shows on the computer that runs PennyPusher.
3. Add a public hostname, such as `money.example.com`, that points to `http://localhost:8080`.

Consider [Cloudflare Access](https://developers.cloudflare.com/cloudflare-one/applications/) in front of it, so only people you name can open the page. The phone app can't get past that extra sign-in.

### Caddy

[Caddy](https://caddyserver.com/docs/install) gets and renews certificates by itself. You need a domain that points to your home, and ports 80 and 443 forwarded to the computer.

```text
money.example.com {
    reverse_proxy localhost:8080
}
```

### Traefik, Nginx Proxy Manager and others

Send everything for the domain to port 8080 of the PennyPusher computer. The proxy has to pass on the original host name, `X-Forwarded-For` and `X-Forwarded-Proto`. Most do that by default. Allow uploads of 20 MB.

If the proxy is on the same computer, set `LISTEN_ADDRESS=127.0.0.1` in `.env`, so nobody can go around it.

If the proxy has a public address, or one outside the usual private ranges, add it to [`TRUSTED_PROXIES`](https://pennypusher.net/docs/server/latest/configuration/environment-variables).

## Before anyone outside your home can reach it

- Turn on two-factor sign-in for every account, starting with administrators.
- Leave **Anyone can create an account** off.
- [Update](../manage/update.md) when a new version comes out.
- Read [Security](../trust/security.md#what-you-do-yourself).

# Choose a database

| | SQLite | MariaDB alongside | Your own database |
| --- | --- | --- | --- |
| What it is | One file | A container next to PennyPusher | MariaDB or MySQL somewhere else |
| Best for | A Raspberry Pi, little memory, a few people | A normal computer or home server | A database server you already look after |
| Extra work | None | None | You keep it running, updated and safe |

All three can do the same. You can change later with a [backup and restore](../manage/backup.md#move-to-another-database).

If you're not sure, let the install script choose.

## Your own database

PennyPusher needs a database that is:

- **MariaDB** 11.4 or newer, or **MySQL** 8.4 or newer
- **empty**, and used by nothing else. If an update has to be undone, PennyPusher's tables are deleted and filled again from a backup
- reachable from the computer that runs PennyPusher

You then have five details: address, port, database name, user and password.

### At home: a server you manage

Sign in to the database as its administrator and run this. Change the password first.

```sql
CREATE DATABASE pennypusher CHARACTER SET utf8mb4;
CREATE USER 'pennypusher'@'%' IDENTIFIED BY 'a-long-password-you-make-up';
GRANT ALL PRIVILEGES ON pennypusher.* TO 'pennypusher'@'%';
```

`%` lets the user in from any address. To be stricter, use the address of the computer that runs PennyPusher.

Then check that:

- the database listens on the network, not only on its own computer. In MariaDB's settings, `bind-address` decides that
- a firewall lets the PennyPusher computer reach port 3306, and nothing outside your home

| Where it runs | What to know |
| --- | --- |
| **Synology** | Install MariaDB from Package Center, turn on TCP/IP connections in it, and use phpMyAdmin to run the lines above. |
| **TrueNAS, Unraid, Proxmox** | Run the MariaDB app or container with a fixed address and its own storage. |
| **Another Docker computer** | Use the image `mariadb:11.4` and publish port 3306 only on your home network's address. |
| **The same computer as PennyPusher** | On macOS and Windows, use `host.docker.internal` as the address. On Linux, use the computer's network address, not `localhost`. |

### With a provider

A managed database costs money each month, and the provider does updates and backups. Choose one with MariaDB or MySQL 8.4, in a region near you.

**DigitalOcean, as an example.** It offers MySQL, which works too.

1. In the control panel, choose **Create → Databases** and pick **MySQL 8**.
2. In the cluster, add a database called `pennypusher` and a user called `pennypusher`.
3. Under trusted sources, allow only the public address of the computer that runs PennyPusher.
4. Open the connection details. You find the address, port (often `25060`) and password there.
5. Download the **CA certificate**.

Then install with those details:

```bash
bash install.sh --database external \
  --db-host your-database.db.ondigitalocean.com --db-port 25060 \
  --db-name pennypusher --db-user pennypusher --db-password-file password.txt \
  --db-certificate ca-certificate.crt
```

!!! note "How this was tested"

    We test PennyPusher with MySQL 8.4 over an encrypted connection with a checked certificate. We haven't tested it on DigitalOcean itself. Menus there can change; [their own guide](https://docs.digitalocean.com/products/databases/mysql/) is always right.

Amazon RDS, Google Cloud SQL, Azure and others work the same way: an empty database, a user with all rights on it, the address, and the provider's certificate file.

### Encryption

| `DB_SSL_MODE` | What it does | Use it for |
| --- | --- | --- |
| `verify` | Always encrypts, and checks that it's really your database | A provider, or anything over the internet |
| `required` | Always encrypts, without checking | Your own server with a certificate it made itself |
| `preferred` | Encrypts only when the database offers it | Your own home network |

With `verify`, put the provider's certificate file in the folder `certificates` and set `DB_SSL_CA=/certificates/database-ca.pem`. The install script does this for you.

### If it doesn't connect

The install script tests the connection before it starts anything, and says what's wrong. See also [common problems](../manage/troubleshooting.md#the-database-doesnt-connect).

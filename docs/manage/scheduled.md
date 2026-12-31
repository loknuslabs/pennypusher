# What runs by itself

PennyPusher does some work without you, such as marking bills as paid. This is always on, with every way of installing. You don't have to turn on or install anything for it.

## What happens, and when

| What | When | You choose it |
| --- | --- | --- |
| Marks due bills and subscriptions as paid | 4:00 and 16:00 UTC | For each bill and subscription, with **Auto-pay** |
| Syncs connected banks | Daily, weekly or monthly, as you choose | With **Auto-sync**, under **Settings → Connections** |
| Records scheduled transfers between your accounts | Every hour | When you schedule a transfer |
| Sends Discord notifications | Every hour, and when something happens | When you set up notifications |
| Updates your goals | 5:00 UTC | Always |
| Updates home values | The 1st of the month, 6:00 UTC | When you connect a service for it |
| Makes a [backup](backup.md) | 3:00 UTC | With `BACKUP_SCHEDULE_ENABLED` and `BACKUP_HOUR` |
| Deletes old backups, change history and chats | Every night | Always. How long backups and the change history are kept is a server setting |

## Mark bills and subscriptions as paid

- **A bill:** turn on **Auto-pay** when you add or edit it. It's off for new bills.
- **A subscription:** **Auto-pay** is on for new ones. Turn it off to mark each payment yourself.

PennyPusher only writes down that something was paid. It never moves money, so set up the payment itself with your bank or the company.

Was the computer off? PennyPusher catches up when it's on again, up to 3 missed payments for each bill or subscription. If more were missed, it leaves that one for you.

## See whether it works

In PennyPusher's folder:

```bash
docker compose ps
docker compose logs --since 24h worker beat
```

With SQLite, everything is in one container, so use `api` instead of `worker beat`. On Kubernetes:

```bash
kubectl -n pennypusher logs deploy/pennypusher-server -c worker --since 24h
```

A line that ends in `succeeded` is a job that ran.

## The parts behind it

| | SQLite | MariaDB or an external database | Kubernetes |
| --- | --- | --- | --- |
| Does the work (Celery worker) | In `api` | `worker` | `worker`, in the server's pod |
| Starts it on time (Celery beat) | In `api` | `beat` | `beat`, in the server's pod |
| Holds the queue (Redis) | `redis` | `redis` | `pennypusher-redis` |

Only ever run one `beat`. Two would do everything twice.

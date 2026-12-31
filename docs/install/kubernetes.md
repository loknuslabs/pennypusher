# Kubernetes

For people who already run a cluster. If you don't, the [install script](first-run.md) is much simpler.

The files are in [`kubernetes/`](https://github.com/loknuslabs/pennypusher/tree/main/kubernetes). They use Kustomize, which `kubectl` and Argo CD have built in.

## What you need

- Kubernetes 1.29 or newer, with a default storage class
- An Ingress controller, such as Traefik or ingress-nginx, and a certificate for your address
- A [license key](../account/license.md)

## Install

1. Copy the folder `kubernetes/examples/secret` into your own repository.
2. In `kustomization.yaml`, replace the three folders that start with `../../` by their addresses on GitHub, with a version:

    ```yaml
    resources:
      - namespace.yaml
      - https://github.com/loknuslabs/pennypusher//kubernetes/base?ref=v1.0.0
      - ingress.yaml
      - secret.yaml
    components:
      - https://github.com/loknuslabs/pennypusher//kubernetes/components/mariadb?ref=v1.0.0
    ```

3. Change `money.example.com` to your address, in both files.
4. Set the two versions under `images`. See [which versions go together](../reference/versions.md).
5. Fill in the secrets. See [below](#secrets) for better ways than a file.
6. Apply it, and wait until it's ready:

    ```bash
    kubectl apply -k .
    kubectl -n pennypusher rollout status deployment/pennypusher-server --timeout 10m
    ```

7. Get the text for your setup link:

    ```bash
    kubectl -n pennypusher exec deploy/pennypusher-server -c api -- cat /data/setup-token
    ```

    Open `https://your-address/setup#token=` with that text behind it, and make your administrator account.

## What it makes

| Part | What it is |
| --- | --- |
| `pennypusher-server` | One pod: a setup step, the server, background work, the schedule, and nginx |
| `pennypusher-web` | The web client |
| `pennypusher-redis` | The queue of background work |
| `pennypusher-database` | MariaDB, if you keep that component |
| Volumes | Settings and keys, documents, backups, the queue, and the database |

The pod also has the worker and the scheduler, for [what runs by itself](../manage/scheduled.md). Only ever run **one** server pod. Two would do the scheduled work twice.

Everything runs without root and fits the `restricted` security level of Kubernetes.

## Secrets

PennyPusher reads its secrets from one Kubernetes Secret, called `pennypusher-secrets`:

| Name | What it is |
| --- | --- |
| `LOKSTEP_LICENSE_KEY` | Your license key |
| `DB_PASSWORD` | The database password. Make one up for the MariaDB component |
| `SECRET_KEY`, `FERNET_KEY` | Encrypt bank sign-ins and sign people in. **Keep a copy and never change them** |

Make the last three with `openssl rand -hex 32`.

How the Secret gets there is up to you:

| Way | Good for | Know this |
| --- | --- | --- |
| [Plain Secret](https://github.com/loknuslabs/pennypusher/tree/main/kubernetes/examples/secret) | Trying it out | Not encrypted in the file. Never put it in Git. In the cluster, anyone who may read Secrets can read it |
| [Sealed Secrets](https://github.com/bitnami-labs/sealed-secrets) | Git, without another service | Only your cluster can open the encrypted file. Back up the controller's key |
| [External Secrets Operator](https://github.com/loknuslabs/pennypusher/tree/main/kubernetes/examples/external-secrets) | A vault you already have: AWS, Google, Azure, 1Password, HashiCorp Vault and more | Git holds only names |
| [Infisical](https://github.com/loknuslabs/pennypusher/tree/main/kubernetes/examples/infisical) | Infisical, with its own operator | Git holds only names |

For Sealed Secrets, fill in `secret.yaml` and turn it into a file that's safe for Git:

```bash
kubeseal --format yaml --namespace pennypusher < secret.yaml > sealed-secret.yaml
rm secret.yaml
```

Then use `sealed-secret.yaml` in `kustomization.yaml`.

With any of these, a changed secret only counts after a restart:

```bash
kubectl -n pennypusher rollout restart deployment/pennypusher-server
```

## A database somewhere else

Remove the `mariadb` component and add the details to the settings in `kustomization.yaml`:

```yaml
data:
  DB_HOST: your-database.example.com
  DB_PORT: "3306"
  DB_NAME: pennypusher
  DB_USER: pennypusher
  DB_SSL_MODE: verify
```

`verify` works right away when the certificate comes from a public authority. For a provider's own certificate, put the file in a ConfigMap, mount it in the containers `init`, `api`, `worker` and `beat`, and set `DB_SSL_CA` to its path. See [Choose a database](database.md#your-own-database).

## Argo CD

Put your folder in a Git repository and use [this example](https://github.com/loknuslabs/pennypusher/blob/main/kubernetes/examples/argocd/application.yaml). Don't put a plain Secret in that repository.

The volumes are marked so that Argo CD asks before it deletes them.

## Update

Read the [release notes](https://pennypusher.net/docs/server/latest/reference/release-notes), change both versions under `images`, and apply. The setup step makes a backup before it changes the database.

## Go back

Changes since the backup are lost.

1. Stop the server: `kubectl -n pennypusher scale deployment/pennypusher-server --replicas 0`
2. Find the backup that was made just before the update, in the volume `pennypusher-backups`.
3. Set the old versions, but keep `replicas` at 0. Run a pod with the old server image, the same volumes, settings and secrets, and this command:

    ```bash
    python manage.py restore <backup> --rebuild
    ```

4. Set `replicas` back to 1.

## Remove

```bash
kubectl delete -k .
```

**This also deletes the volumes with your data**, and the namespace. [Make a backup](../manage/backup.md#kubernetes) and copy it out first. Then write to [support@pennypusher.net](mailto:support@pennypusher.net), so your license can be used somewhere else.

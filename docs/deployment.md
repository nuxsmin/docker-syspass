# Deployment

Use Docker Engine with Buildx and a current Compose V2-compatible CLI that supports `up --wait`. The [quick start](../README.md) provisions a loopback-only single-host evaluation with bundled MariaDB. Compose waits for MariaDB engine health before starting Apache. On restart, Apache checks required mount permissions and lets sysPass handle database connections. The HTTP probe checks availability and can pass before installation. Verify readiness with an authenticated operation.

The bundled database listens on a private Compose network with no published port. Start fresh with independently generated database account and root passwords. Store the files outside version control, with directory mode 0700 and file mode 0600. The official MariaDB image reads the secrets via its own `_FILE` interface and scopes the root account to localhost. Compose secrets in this deployment are file mounts. Protect the underlying files and host backups.

## Settings

Copy [the environment example](../.env.example) to `.env` when overriding defaults. Shell settings take precedence over the Compose `.env` file. These settings are optional strings at the Compose layer and take effect on recreation. Secret path variables contain filenames. Keep the secret contents out of shell arguments, Compose diagnostics and environment files.

Compose defaults to the explicit project name `docker-syspass`, including for checkouts in differently named directories. Use `COMPOSE_PROJECT_NAME` or `docker compose -p NAME` consistently to select another project. For an existing deployment, identify the project and volumes before applying the new Compose definition. Select its existing project explicitly to preserve its volume namespace.

| Setting | Default | Scope and accepted values |
| --- | --- | --- |
| `SYSPASS_IMAGE` | `syspass-local:dev` | App image reference. Prefer a digest for reviewed deployments. `make build` uses the shell setting when present. |
| `SYSPASS_BIND` | `127.0.0.1` | Host address. Keep loopback with a host reverse proxy. |
| `SYSPASS_PORT` | `8080` | Available host TCP port. |
| `SYSPASS_HTTPS_ONLY` | `0` | Set to `1` for a private Apache backend dedicated to a trusted HTTPS terminator. Valid values are `0` and `1`. |
| `DB_PASSWORD_FILE` | `./secrets/db-password` | Nonempty secret file for the bundled `syspass` account. |
| `DB_ROOT_PASSWORD_FILE` | `./secrets/db-root-password` | Independent nonempty secret file for bundled MariaDB administration. |

Compose provisions `MARIADB_DATABASE=syspass`, `MARIADB_USER=syspass`, `MARIADB_ROOT_HOST=localhost`, and the two `MARIADB_*_PASSWORD_FILE` paths inside the database container. These bootstrap inputs apply to an empty database volume. Rotating a database secret requires changing the account in MariaDB and coordinating the credentials stored in the installed application configuration. Compose settings do not supply sysPass credentials. Use the installer or an approved database configuration procedure.

## Persistent state

| Storage | Purpose and sensitivity | Handling |
| --- | --- | --- |
| `config` at `/opt/syspass/app/config` | Required. Configuration, database credentials, encryption-related files and application logs. | Private to UID/GID 33. Capture alongside the database. |
| `backup` at `/opt/syspass/app/backup` | Generated backup and export files. Treat as credential material. | Private to UID/GID 33. Preserve where required by retention. |
| `db` at `/var/lib/mysql` | Required. Accounts, attachments, application metadata and authentication state. | Official MariaDB image manages ownership. Use compatible logical backup tooling. |
| tmpfs mounts at `/tmp`, `app/cache`, `app/temp` | PHP sessions, Apache runtime files, compilation cache and transient files. | UID/GID 33, mode 0700. Session loss on container restart is expected. |
| Separately managed secret | Master password and recovery material held by the operator. | Store independently and verify access during recovery exercises. |

Mount durable directories individually. For imported state, inspect permissions and map ownership on an isolated copy before starting Apache. The application container runs with no added capabilities and a read-only root filesystem in Compose.

## TLS reverse proxy

Use a dedicated DNS hostname and a trusted proxy. Keep `SYSPASS_BIND=127.0.0.1` with Caddy on the Docker host. Set `SYSPASS_HTTPS_ONLY=1` in the Compose environment and recreate the app with `docker compose up -d --wait app`. Configure Caddy with the public hostname. [Example Caddy configuration](../examples/Caddyfile)

Overwrite forwarding headers at the proxy, preserve the public host, and restrict direct access to the backend. Keep the installer private until installation completes. Review proxy request limits alongside PHP's 16 MiB per file, 20 MiB per request, 30 second PHP execution limit and 60 second Apache I/O timeout. Configure CPU and memory budgets per deployment using a Compose override with service `cpus` and `mem_limit`. Size budgets using representative encrypted account and attachment traffic. Validate HTTPS redirects, login cookies and JSON-RPC through the deployed proxy.
Apache sets PHP's HTTPS flag from the deployment setting, independently of request headers. sysPass uses that flag to set the `Secure` session-cookie attribute. Enable this mode only when the TLS proxy is the sole public ingress. The Caddy example overwrites the legacy `Http-Forwarded-*` values that sysPass uses for request metadata. For local HTTP evaluation, use the default `SYSPASS_HTTPS_ONLY=0`.

## External database

Select the base file explicitly with `docker compose -f compose.yaml up --wait`. Provision a dedicated empty schema and a scoped account with permissions to create and manage that schema's objects. Configure an endpoint reachable from the app network. In the installer, select Hosting Mode and enter that endpoint (optionally with a port), schema, user and password. The app-only model was tested against MariaDB 11.4.14 in a separate project. Use protected connectivity and validate database TLS, grants and your engine version for your deployment. External MySQL remains unverified. [Verification report](verification.md)

## Development

Build and exercise the distribution using [the contributor workflow](../CONTRIBUTING.md). Upstream owns application development, Xdebug and application tests. Build the production candidate from a local, committed upstream source object using `UPSTREAM_REPO=/path/to/sysPass make build`. The build reads the pinned commit and ignores checkout edits.

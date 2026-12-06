<!-- Copyright 2026, Rubén Domínguez and contributors -->

# Operations

Run the examples from the distribution checkout with the same Compose project
name and environment used to create each deployment. The examples use
`docker-syspass` as the project name and `syspass` as the database schema.
See the [verification report](verification.md) for demonstrated coverage.

## Installation and container lifecycle

After configuring Compose and starting both services, open the installer on
`/index.php` through the intended browser URL. With the bundled database, use
hosting mode, which initializes the precreated database with the existing
schema-scoped account. Enter host `db`, database and user `syspass`, and the
application database password from the configured secret file. Keep the
administrator password and application master password in approved secret
storage. The installer writes its configuration and encryption material.
Keep the installer reachable only by the operator until installation finishes.

Use these commands to inspect the deployment and its recent logs.

```sh
docker compose -p docker-syspass ps
docker compose -p docker-syspass logs --tail=100 app db
```

The application HTTP probe checks that Apache serves the packaged favicon
without triggering application startup logic. The database health check tracks engine
connectivity and initialization. Confirm installation and full readiness
with administrator sign-in, a credential read using a synthetic account, and
any API operation your deployment depends on. A running or healthy container
can still have an uninstalled application or invalid application credentials.

Use `docker compose -p docker-syspass restart app` for a process restart and
`docker compose -p docker-syspass up -d --force-recreate app` to replace the app
container while preserving named volumes. Schedule downtime for either.
`docker compose -p docker-syspass stop app` stops the app. Preserve the volumes
during routine maintenance. Obtain approval before operating on an existing
deployment or removing any data.

| Symptom | Check |
| --- | --- |
| App exits at startup | Read the entrypoint error. Check that the config and backup mounts exist and are writable by UID/GID 33. Inspect only ownership and mode, for example `docker compose -p docker-syspass exec app stat -c '%u:%g %a %n' /opt/syspass/app/config /opt/syspass/app/backup`. |
| Database is unhealthy | Inspect the database container's health status and recent logs locally. Verify that initialization has completed and the local secret file is nonempty and readable by the database container. |
| Installer or login cannot connect | Verify the hostname, installation mode, schema and user. Check the current database password using a secure credential input. The image's initialization variables apply to an empty data directory. Changing a secret file by itself leaves an existing database account unchanged. |
| UI returns redirects or asset errors behind a proxy | Check the external hostname, scheme, route prefix, and forwarded headers. Keep the backend restricted to the trusted proxy and ensure that the proxy sets its own forwarding headers. Align the proxy and PHP request limits. |
| Config or key file appears lost | Stop and inspect the Compose project name and mount sources. Do not initialize a fresh install against retained data. Recover the matching config and database from backup. |

Apache and the database use container logs. The upstream file log defaults
to `app/config/syspass.log` unless the deployment redirects it. Operators
should bound retention for both the container logging driver and any file
log, and store logs with access controls. Redact URLs, account identifiers,
database details and request data before sharing diagnostics. Keep application
debugging disabled on deployed instances.

## Backup and recovery

The commands use the default Compose project `docker-syspass`. Confirm the
project before stopping services or reading volumes. If you selected another
project, use that same name for every Compose command and for the state script.

Data needed for recovery includes the database, the full application config
directory including XML and key files, any generated files kept in the backup
volume, and the master password maintained separately. Account attachments,
encrypted account values, TOTP enrollment and recovery verification data are
database state. Secure any backups and exports generated through the web
interface as credential material as well.

The [state script](../scripts/state.sh) targets the canonical bundled MariaDB.
It uses the configured database application secret inside the database container
and queries only the application schema. It requires Bash, Python 3, GNU
`sha256sum`, and Docker Compose. Keep the backup on an access-controlled,
preferably encrypted filesystem and copy it to authenticated off-host storage.
Store the source distribution revision, image digest, precise database image
digest, server version, schema account, and recovery secret references securely
with the backup inventory. Supply the same database hostname, account and
password during restore since these settings are in the recovered app config.

### Capture and check

1. Confirm that the app is installed, that it uses canonical database
   credentials, and that no application jobs, replicas or external writers
   remain active during the snapshot. Stop the app while leaving MariaDB
   running. Leave the app image available locally.
2. Run the following with a new backup directory under a private parent.

   ```sh
   docker compose -p docker-syspass stop app
   scripts/state.sh backup docker-syspass syspass /secure/backups/syspass-0001
   scripts/state.sh verify /secure/backups/syspass-0001
   docker compose -p docker-syspass up -d app
   ```

3. Confirm that the backup contains the SQL dump, config and backup archive,
   source metadata, and the verification manifest. The app log is excluded.
   Retain complete sets and apply storage retention outside the script.
   Checksums detect corruption. Authenticate the backup's origin independently
   before restoring it.

For an external database, coordinate a consistent snapshot with its
database administrator and capture the application state in the same
maintenance window. The external procedure also needs correct grants, engine
versions and logical dump or snapshot tooling. The distribution script covers
the bundled database only. For backup options, see the
[MariaDB dump documentation](https://mariadb.com/docs/server/clients-and-utilities/backup-restore-and-import-clients/mariadb-dump).

### Restore to an isolated project

Use a distinct project, separate volumes, and an unused loopback host port.
Initialize a fresh compatible database from the same credentials for the
schema account. Provision the original application version before attempting
an upgrade. Use the same Compose environment semantics for all steps. Ensure
only the project you intend to restore is selected.

```sh
docker compose -p syspass-recovery up -d --wait db
scripts/state.sh restore syspass-recovery syspass /secure/backups/syspass-0001 --confirm-empty-target
docker compose -p syspass-recovery up -d app
```

Have the original secret and image references available. The restore checks
for an empty database and unused configuration and backup mounts. Import can
leave partial writes if interrupted or unsuccessful. Keep the recovered app
stopped, diagnose the failure, and retry with a fresh project and new volumes.
Removing failed volumes requires explicit approval.

The native amd64 integration test uses the pinned upstream fixture to verify decrypted synthetic accounts and attachment contents after recovery. Rehearse your own recovery before relying on the procedure. Record checks
for web login, decrypting a saved credential, downloading and comparing an
attachment, API authorization, TOTP login, and using a recovery code in the
isolated copy. Use generated test data and record only pass or fail evidence.
The restore inherits enrollment and recovery-verifier state from the backup
timestamp. Coordinate use of factors and codes after an incident with your
security maintainer before returning service.

## Upgrades and legacy migration

The migration from 3.2 and application version-to-version upgrades require
separate compatibility evidence. This distribution documents recovery
preparation and a staging procedure. It has no verified direct 3.2 upgrade
or supported intermediate application/database sequence.

The legacy distribution at
[37be072](https://github.com/nuxsmin/docker-syspass/tree/37be07260ed0f1df4050ef512c37bd66416b06e0)
uses `syspass/syspass:3.2.3` with MariaDB 10.2 in its top-level Compose file.
Its version-specific definitions can select different tags.

| Legacy logical volume | Legacy path | New location or action |
| --- | --- | --- |
| `syspass-config` | `/var/www/html/sysPass/app/config` | Preserve the complete tree and test a copy at `/opt/syspass/app/config`. Verify configuration and private key paths and map ownership once for UID/GID 33. |
| `syspass-backup` | `/var/www/html/sysPass/app/backup` | Preserve existing exports and backup files separately or copy to `/opt/syspass/app/backup` after inspecting compatibility and permissions. |
| `syspass-db` | `/var/lib/mysql` | Preserve the original storage with its compatible database image. Use a staged, verified logical export/import path. |
| Additional mounts or files | Deployment-specific | Inspect the running deployment for custom config paths, extensions, plugins, mounts, and generated files. Capture them securely and evaluate individually. |

Compose commonly prefixes physical volume names with the project name.
Inspect actual mount sources before downtime. The original `USE_SSL` flag,
container TLS, legacy path layout and fixed container names change with
the new distribution. Configure a trusted TLS proxy and update dependent
automation before cutover. Replace plaintext database defaults with
file-based credentials on new deployments. Verify that any restored DB
configuration references the staged endpoint and that any retired
Authenticator plugin state has an upstream-approved recovery strategy.

1. Inventory source application/image versions, MariaDB version, real
   mount paths, plugins, authentication settings, and schema version.
   Securely record the master password and legacy runtime configuration.
2. Capture a consistent database export using source-compatible tooling and
   full filesystem backups. Verify a restore to the original versions
   before attempting conversion. The new state script is for the new
   distribution.
3. Rehearse the database transition independently with synthetic or
   sanitized data. Verify MariaDB's documented upgrade path, schema, SQL modes,
   grant compatibility, text encodings, and application connectivity. Never
   attach the 10.2 physical data directory directly to the new database
   image.
4. Starting from a known restorable baseline, establish available upstream
   application migration steps using the selected revision's upgrade service,
   schema scripts and release notes. The current upstream contains an upgrade
   service and build-numbered migrations, which still require an execution
   test for each source version. Run the actual application upgrade through
   the authenticated upstream workflow only after rehearsing it on a copy.
   Keep database and application transitions separate unless their
   tested sequence requires a specific pair.
5. Verify the same recovery smoke checks as for an isolated restore and
   review authorized and unauthorized API access. Rehearse rollback and get
   sign-off before moving production traffic.

Rollback requires the original application image, a compatible database
engine and the matched pre-upgrade database and app volumes. A tag change
by itself leaves schema and persisted content at their upgraded state.
Rollback to an earlier backup can discard writes after the snapshot. Keep
the previous deployment recoverable and plan reconciliation before cutover.

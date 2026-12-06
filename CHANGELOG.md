<!-- Copyright 2012-2026, Rubén Domínguez -->

# Distribution changelog

## Unreleased

- Replace the PHP 7.3 and 7.4 image definitions with a multi-stage image for a pinned sysPass 4.0 development snapshot.
- Move the production base to the digest-pinned Debian Trixie variant of PHP 8.4 to pick up Debian security fixes.
- Install the official Trixie backports of curl and libcurl to address remaining curl findings.
- Build locked application dependencies and frontend assets before assembling the runtime image. Run Apache as an unprivileged user.
- Replace legacy Compose definitions with `compose.yaml`, an official MariaDB service, explicit state storage and database secrets. The app serves HTTP on an unprivileged port. Terminate public TLS at the reverse proxy.
- Remove runtime dependency installation, self-signed TLS defaults and legacy development image settings. Use upstream for application development.
- Add packaging verification, deployment and recovery documentation, and release controls.
- Use `docker-syspass` as the default Compose project for deployment and recovery examples. Add HTTPS-only backend mode for Caddy and include Danish and Faroese locale aliases.
- Gate candidate export on a locked production Composer audit and retain the sanitized Trivy report alongside the candidate.
- Legacy migrations require separate rehearsals of database engine and application upgrades, with paired database and configuration backups. Consult the [operations guide](docs/operations.md) before replacing any existing service.

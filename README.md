# sysPass Docker distribution

This repository packages the [sysPass password manager](https://github.com/nuxsmin/sysPass) for Docker. The current candidate pins upstream `main` at revision `4b9d6776e02498b809e299becaa5cae4983fdfb5` (4.0.0 build 26120201) and targets PHP 8.4 on Debian Trixie with Apache and MariaDB 11.4. The upstream commit is a development snapshot. GitHub-hosted native amd64 and arm64 builds and recovery integration passed. The Trivy and Composer security gates block release. See the [verification report](docs/verification.md).

## Start a local evaluation

From the checkout, with Docker Engine, Buildx, Compose V2-compatible CLI, Git and OpenSSL:

```sh
(
  set -eu
  umask 077
  mkdir secrets
  openssl rand -hex 32 > secrets/db-password
  openssl rand -hex 32 > secrets/db-root-password
) && make build && make up
```

Generate those files for a fresh deployment only. Open `http://127.0.0.1:8080` and select **Hosting Mode**. Use `db` as the database host and `syspass` as both the database and username. Enter the password in `secrets/db-password`. Choose independent administrator and master passwords and retain the master password securely.

The Compose project defaults to `docker-syspass`. If you override it, use the same project name for startup, maintenance, and backup.

Protect production traffic with TLS and restrict installer access to the operator. Plan credentials, backups and recovery before exposing the service. Existing 3.2 deployments require staged migration with backups and compatible database tooling. [Deployment](docs/deployment.md) · [Operations and migration](docs/operations.md)

The historical images are in Docker Hub under [syspass/syspass](https://hub.docker.com/r/syspass/syspass). Maintainers can publish a candidate that passes validation using the [manual release workflow](docs/agents/release-management.md#publish-to-docker-hub).

[Documentation](docs/README.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md) · [GPL-3.0 license](LICENSE)

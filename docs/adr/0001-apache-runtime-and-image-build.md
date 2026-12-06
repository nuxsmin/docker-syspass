<!-- Copyright 2012-2026, Rubén Domínguez -->

# Apache runtime and multi-stage image build

**Status** · Accepted. See the [compatibility assessment](../compatibility.md) for runtime evidence.

## Context and decision

The application exposes Web and JSON-RPC entry points at the source root, serves static files from public and theme directories, and provides a separate CLI entry point. Retain Apache with the Debian-based official PHP Apache image. Start with PHP 8.4, which is within the upstream production constraint and avoids introducing the newest supported PHP minor during the packaging transition. Build PHP dependencies and frontend assets in dedicated stages from the pinned revision and its lockfiles. The application development environment stays in the upstream repository.

Use the official Trixie variant pinned by multi-platform index digest. The earlier Bookworm candidate carried findings in Kerberos, SQLite and zlib for which Trixie ships patched packages. Use the base release's Debian and Debian Security repositories for normal upgrades. Select cURL and libcurl explicitly from official Trixie Backports, including their required dependencies. Reassess that choice at each base refresh. Update the digest in the Dockerfile and upstream.env together, then repeat both platform checks. [Security verification](../verification.md)

## Alternatives and rationale

Nginx with PHP-FPM introduces a deployment boundary with no demonstrated requirement. PHP 8.3 and 8.5 are candidates for a future runtime selection with packaging evidence. A single build-and-runtime stage would retain toolchains in delivered images. The chosen design keeps routing close to the legacy architecture while narrowing the served paths and reducing runtime privileges.

## Consequences and security

Apache must explicitly allow the two HTTP entry points and required static paths. Keep the CLI, configuration, libraries and schema inventory private. Run on port 8080 as an unprivileged user with a read-only root filesystem and mount only the state and transient paths the application needs. Use build-time dependency installation and exclude credentials from the build context.

## Verification requirements

Inspect locked dependencies and the final inventory, verify Composer's actual platform requirements, check compiled assets and all entry points, check denied paths and private configuration, and test startup, shutdown and nginx or other reverse proxy integration where documented.

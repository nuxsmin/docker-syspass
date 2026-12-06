<!-- Copyright 2012-2026, Rubén Domínguez -->

# Contributing to the Docker distribution

Clone this repository and run the commands from its root. Start with `make help`. For builds and deployment tests, install Docker Engine with Buildx and the Docker Compose V2 plugin. Build inputs are listed in the [compatibility assessment](docs/compatibility.md). Application development and business logic tests belong in the [sysPass repository](https://github.com/nuxsmin/sysPass).

Read [AGENTS.md](AGENTS.md) for ownership and safe execution, and follow [verification and documentation](docs/agents/verification.md) when changing behavior. Prefer shared scripts and Make targets that work for contributors and CI. Keep scripts shell-lintable, quote arguments, propagate failures and make shutdown and cleanup target only resources the command owns. Keep image build and runtime configuration declarative where practical.

For a pull request, include the issue or motivation, affected deployment scenarios, migration requirements and executed checks. Report untested architecture and database combinations. Changes to encryption material, authentication, authorization, credential persistence or recovery require maintainer security review before merge. Follow the [security policy](SECURITY.md) for sensitive findings and [release management](docs/agents/release-management.md) when preparing a release.

Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) such as `fix(compose): preserve configuration on recreation`. Keep commits focused and mark breaking changes with `!` or a `BREAKING CHANGE:` footer that gives the migration requirement.

Use [distribution issues](https://github.com/nuxsmin/docker-syspass/issues) for packaging bugs and proposals. Include the distribution revision or image digest, upstream revision, platform and redacted reproduction details. Follow the [upstream contribution process](https://github.com/nuxsmin/sysPass/blob/main/CONTRIBUTING.md) for application changes.

To verify data recovery with the selected upstream fixture, run `make integration`.
The harness fetches only the pinned Git object when `UPSTREAM_REPO` is unset.
Set `UPSTREAM_REPO` to an existing checkout to use a local object.
The fixture is staged temporarily and stays outside the production image.
The integration suite starts an isolated Caddy proxy with a temporary local CA.
The host needs curl. Use `make integration TEST_CADDY=0` to skip the TLS check.

To also check browser sign-in against the restored deployment,
set `PACKAGING_PLAYWRIGHT_MODULE` to an absolute path to the Playwright module
from the upstream UI test environment. Set `PACKAGING_CHROMIUM` to a Chromium
executable if using the system browser. The browser test uses an ephemeral profile
and a loopback-only port. It runs as part of `make integration` when these optional
settings are provided.

Set `TEST_AUTH=1` for the additional authorized JSON-RPC, TOTP enrollment and
sign-in, and single-use recovery code checks. Keep Caddy enabled and point
`PACKAGING_PLAYWRIGHT_MODULE` to the upstream UI test environment, which also
provides `jsqr` for scanning the enrollment QR in memory. The test creates
synthetic state in the isolated restore project and reports only outcomes.

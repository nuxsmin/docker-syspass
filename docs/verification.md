# Modernization verification

**Status: partial.** GitHub-hosted static validation, native amd64 and arm64 builds, and isolated integration passed. Trivy and Composer blocked release on both architectures. Legacy migration and the manual release-candidate export still require evidence.

| Check | Command or evidence | Result |
| --- | --- | --- |
| Distribution baseline | `git status --short --branch`, `git rev-parse HEAD`, `git ls-remote --symref origin HEAD` | Initial feature checkout at 37be072. The remote default is now `main`. |
| Upstream | `git ls-remote --exit-code https://github.com/nuxsmin/sysPass.git refs/heads/main`, version provider and both lockfiles | Confirmed main at 4b9d6776e02498b809e299becaa5cae4983fdfb5 and 4.0.0 build 26120201. |
| Review rebuild | `UPSTREAM_REPO=../sysPass SYSPASS_IMAGE=syspass-local:verify-review ./scripts/build.sh --platform linux/amd64 --no-cache-filter production` | Native amd64 build passed with Debian Trixie, Apache and PHP 8.4.28. Composer platform requirements and the extension inventory passed. |
| Static validation | `make lint`, `git diff --check`, Ruby Psych YAML parse, ShellCheck 0.11.0, Hadolint 2.14.0 and actionlint 1.7.7 containers | Passed locally. The GitHub-hosted static job also passed. |
| Build | `UPSTREAM_REPO=../sysPass ./scripts/build.sh --platform linux/amd64` | Native amd64 build passed on Debian 13.8 (Trixie), with the production stage rebuilt using `--no-cache-filter production`. PHP 8.4.28 extension inventory and Composer requirement checks passed. Upstream asset build emitted Sass/CSS warnings and produced packaged assets. |
| Startup and routing | `UPSTREAM_REPO=../sysPass make integration` | With Docker Engine 29.10.1 and Compose 5.8.1, the isolated deployment reached the installer, installed through CLI in Hosting Mode, served the login form and JavaScript assets, denied private paths and returned a JSON-RPC error for an invalid token. |
| Unwritable config mount | Read-only isolated container with a mode 0555 config tmpfs | Entrypoint exited with the expected writable-directory error. Docker reported the configured `33:33` user and `SIGWINCH` stop signal. |
| Database and recreation | Same integration run | MariaDB 11.4.14 (image index `sha256:221c31c85c2243416cd7067326bc803694243bcf1d1edd3e655bee3e3124a476`). App and DB restart plus app container recreation preserved configuration and upstream fixture data. |
| Backup and recovery | Same integration run using the pinned upstream fixture | The SQL dump and app archive passed verification, restored into a separate project, and preserved the config fingerprint. The upstream verifier decrypted two synthetic accounts and checked vault data and attachment bytes on the restored app. |
| Caddy TLS and browser after restore | `make integration` with `PACKAGING_PLAYWRIGHT_MODULE` and `PACKAGING_CHROMIUM` | Native amd64 with Caddy 2.11.9 and its temporary CA. The response advertised the published TLS origin, including its nondefault port. Chromium signed in and had a `Secure`, `HttpOnly` session cookie. Forwarded scheme headers alone left direct HTTP cookies unchanged. The earlier exploratory browser credential-view check remains failed. |
| External MariaDB | Separate isolated database project and app-only `compose.yaml` on a shared test network | CLI Hosting Mode installation against MariaDB 11.4.14 succeeded and the login form loaded. External MySQL and TLS to the database remain unverified. |
| OCI and attestations | `OCI_OUTPUT=... ./scripts/build.sh --platform linux/amd64` on a disposable Buildx worker | The earlier Bookworm candidate contained SLSA provenance v1 and SPDX predicate entries. OCI export and GitHub loading for the current Trixie image have not been retested. |
| Authorization and cleanup | Docker execution with authorized sandbox escalation | The suites removed only their own Compose projects, networks and test-created volumes. Local image tags were retained for verification. No existing deployment was operated on. |
| Local platform | `docker buildx ls` | Native amd64. See the hosted run below for native arm64 coverage. |
| Security scan and SBOM | `./scripts/scan-image.sh` (Trivy 0.66.0) on the rebuilt app image; separate CycloneDX export | Zero secret matches. The explicit HIGH/CRITICAL gate returned exit 1 with 62 package findings (1 critical and 61 high). CycloneDX 1.6 lists 191 components. See the [sanitized scan inventory](image-scan.json). |
| Composer release gate | `UPSTREAM_REPO=../sysPass ./scripts/audit.sh` | Exit 1. Symfony YAML 7.4.22 and PHPMailer 6.12.0 account for nine advisories. Composer also reported three abandoned Doctrine packages. |

The first build exposed Debian's interactive guard for disabling `mod_autoindex`. The updated build disables it explicitly. Live integration also showed that visiting the installer can create configuration and that the installed entry point can redirect. The suite now checks the fresh volume before opening the installer and verifies the actual installed login route. The build removes inherited development headers and the unused mount executables, and applies available Debian package updates. One Trixie attempt hit an internal GCC error in PHP intl compilation. A rebuild compiled the extension with the same compiler, and the final-stage cleanup was adjusted for packages present in Trixie.

See the [completion report](modernization.yaml) for machine-readable status and repository changes.

## GitHub-hosted PR validation

The Packaging validation workflow ran for commit `fa4d7d6613821c10dd22fbc606e8b0140466b30a` on draft PR #66 against `main`. The static job passed. The workflow concluded **failure** because both security steps exited with code 1 on each platform. [Actions run 47661910682](https://github.com/nuxsmin/docker-syspass/actions/runs/47661910682)

| Native runner | Image build | Isolated integration | Trivy | Locked Composer audit |
| --- | --- | --- | --- | --- |
| `ubuntu-24.04` (amd64) | Passed | Passed | 62 HIGH or CRITICAL findings, 0 secret matches | 9 advisories across 2 packages |
| `ubuntu-24.04-arm` (arm64) | Passed | Passed | 62 HIGH or CRITICAL findings, 0 secret matches | 9 advisories across 2 packages |

On both platforms `make integration` covered fresh CLI installation, restart, recreation, the pinned fixture's backup and restore checks, and the Caddy HTTPS probe. The optional Chromium authentication suite was run separately on local amd64. Manual candidate export is a separate workflow dispatch on `main`.

## Isolated authentication checks

The authentication run used the same native amd64 Debian Apache candidate, MariaDB 11.4.14 and loopback Caddy 2.11.9 with its local test CA. The harness installed a disposable source deployment, restored its synthetic fixture into a second project, then ran the authentication checks there. The production image and upstream revision were unchanged.

```sh
TEST_AUTH=1 UPSTREAM_REPO=../sysPass SYSPASS_IMAGE=syspass-local:verify-review \
  PACKAGING_PLAYWRIGHT_MODULE="$PWD/../sysPass/tests/ui/node_modules/playwright" \
  PACKAGING_CHROMIUM=/usr/bin/chromium make integration
```

The command returned exit 0. Both test projects and their volumes were removed.

| Check | Observed result |
| --- | --- |
| Authorized JSON-RPC | A short-lived search token returned the expected synthetic account on each of two searches, with no browser session cookies on the API requests. The same token was denied access to `account/view`. |
| TOTP enrollment and sign-in | The administrator enrolled a new authenticator through the Security tab. In a fresh context, the pending session received HTTP 403 from the environment endpoint, and the next valid time-window code completed sign-in. |
| Recovery codes | Enrollment issued ten distinct codes. After the list was dismissed, an unused code completed sign-in and displayed the recovery notice. Reuse of that code in another fresh context was rejected. |

The initial browser attempts stopped at the production local-login challenge because the test omitted the primary credentials that the form requests again. The successful run filled those fields when present and kept the production authentication configuration. Enrollment and code issuance happened after backup and restore, so the run does not establish recovery of a previously enrolled factor. API tokens, TOTP seeds, session identifiers and recovery codes are excluded from retained evidence.

## Security review

| Area | Finding and remaining gate |
| --- | --- |
| Runtime and OS | The release candidate remains PHP 8.4 with Apache on the digest-pinned official Debian Trixie base. MariaDB remains 11.4. Keep exact digest evidence and refresh the security scan before release. |
| Build materials | Build source comes from an immutable Git object and dependencies from both upstream lockfiles. The PHP/Apache base index is digest-pinned. Node and Composer build-stage tags and apt resolution can change. Build recipes pass no registry credentials. |
| Runtime boundaries | Native smoke confirmed UID 33, app code cannot be written, required entry points serve, private paths are denied and Composer, Node and the mount executable are absent from runtime. Dedicated mount permissions and data recovery passed. |
| Network and secrets | Database port stays unpublished. MariaDB receives secret files, scopes root to localhost and creates an application account. Restrict HTTP to a trusted proxy and verify TLS, forwarding headers and secure cookies before production use. |
| Sensitive state | Config and database are a matched recovery set. Synthetic encrypted accounts, vaults and attachment bytes survived isolated restore. New TOTP enrollment and recovery-code sign-in passed after restore. Recovery of a factor enrolled before backup remains unverified. |
| CI and release | PR jobs have read-only GitHub permissions and no registry credentials. Actions use commit SHAs. Candidate export is manually dispatched on `main` and has no publishing step. |
| Vulnerabilities | CI's HIGH/CRITICAL gate remains active. No exceptions were accepted. The critical libxml2 finding remains open. CI independently gates locked Composer dependencies and retains sanitized Trivy results with candidate identity. Upstream tracks the Symfony YAML and PHPMailer updates. [sysPass #2181](https://github.com/nuxsmin/sysPass/issues/2181) · [sysPass #2182](https://github.com/nuxsmin/sysPass/issues/2182) |
| Signing | Signing and verification by published digest remain untested. No registry or Git release was created. |

## Vulnerability triage

The dashboard counts a CVE once per affected package. The comparison used the same Trivy database snapshot for both images. Gated findings fell from **106 to 62** across packages and from **45 to 25** across distinct CVEs. The [sanitized scan inventory](image-scan.json) lists individual HIGH, CRITICAL and fixable findings, including the IDs that entered or left the gate.

- **Distribution fixes applied.** The installed Trixie security update for Kerberos (`1.21.3-5+deb13u2`) clears the previous Kerberos findings repeated across four binaries. Trixie also clears SQLite CVE-2025-7458, zlib CVE-2023-45853 and OpenLDAP CVE-2023-2953. The app image omits the unused `mount` executable, while required packages from the same Debian source remain visible to the scanner. [Kerberos DSA](https://security-tracker.debian.org/tracker/DSA-6650-1), [SQLite](https://security-tracker.debian.org/tracker/CVE-2025-7458), [zlib](https://security-tracker.debian.org/tracker/CVE-2023-45853), [OpenLDAP](https://security-tracker.debian.org/tracker/CVE-2023-2953)
- **Debian libxml2 release blocker.** Trivy's remaining critical finding is libxml2 CVE-2026-6653. Debian still lists the installed Trixie package as vulnerable. The sysPass XML import service calls DOM to parse uploaded content. The web controller enforces the `CONFIG_IMPORT` profile permission, which is disabled by default in the profile model. Restricting that permission to privileged operators limits exposure through web import. Whether this parser configuration reaches the vulnerable libxml2 code is unverified. The installed package finding remains open and blocks release. [Import access check](https://github.com/nuxsmin/sysPass/blob/4b9d6776e02498b809e299becaa5cae4983fdfb5/app/modules/web/Controllers/ConfigImport/ImportController.php#L134-L138), [Profile defaults](https://github.com/nuxsmin/sysPass/blob/4b9d6776e02498b809e299becaa5cae4983fdfb5/lib/SP/Domain/User/Models/ProfileData.php#L56), [Debian libxml2 tracker](https://security-tracker.debian.org/tracker/CVE-2026-6653)
- **Other Debian findings.** Four HIGH IDs newly reported under Trixie are assigned to util-linux packages. Required libraries and essential utilities remain installed. Keep the existing capability drop and no-new-privileges settings and track Debian fixes. Ordinary Trixie/security upgrades exposed no later version for the remaining gated findings. The build uses Debian stable and security for normal upgrades and selects only curl and libcurl explicitly from official Trixie Backports. [CVE-2026-76642](https://security-tracker.debian.org/tracker/CVE-2026-76642), [CVE-2026-78408](https://security-tracker.debian.org/tracker/CVE-2026-78408), [CVE-2026-78409](https://security-tracker.debian.org/tracker/CVE-2026-78409), [CVE-2026-78410](https://security-tracker.debian.org/tracker/CVE-2026-78410)
- **sysPass upstream fix needed.** `composer.lock` pins Symfony YAML v7.4.22 and upstream `main` still points to the pinned commit. CVE-2026-123792 / GHSA-hwfg-qwvh-2wfx is fixed in 7.4.23. Upstream should update to a patched 7.4 release, run `composer audit --locked --no-dev` and the YAML storage, ACL actions and MIME type tests, then provide a reviewed commit for the distribution to repin. The selected application's default YAML inputs are packaged action and MIME-type resources. Untrusted YAML reachability was not established. Treat the advisory as outstanding even though Trivy gives it UNKNOWN severity. [sysPass #2181](https://github.com/nuxsmin/sysPass/issues/2181), [Symfony advisory](https://symfony.com/blog/ghsa-hwfg-qwvh-2wfx-exponential-and-quadratic-parse-times-in-the-yaml-parser-let-a-single-document-hold-a-process)

- **Additional upstream PHPMailer fixes needed.** The pinned lockfile contains PHPMailer v6.12.0. The independent Composer check found eight advisories fixed in PHPMailer 7.4.0. Upstream needs to validate a patched compatible release and exercise its mail integration before the distribution can repin. The [machine-readable report](modernization.yaml) lists all advisory IDs. Composer also reports `doctrine/annotations`, `doctrine/cache` and `doctrine/reflection` as abandoned. [sysPass #2182](https://github.com/nuxsmin/sysPass/issues/2182) · [PHPMailer 7.4.0 security release](https://github.com/PHPMailer/PHPMailer/releases/tag/v7.4.0)

### Release blocker recheck

- **Debian availability, 2026-12-06.** Refreshed APT metadata in a disposable amd64 copy of the release candidate. Trixie still selects the installed `libxml2` version `2.12.7+dfsg+really2.9.14-2.1+deb13u3`. Trixie Security offers `deb13u1` from the same package series. Debian marks both versions vulnerable to CVE-2026-6653. Trixie Backports offers `libxml2-16` at `2.15.4+dfsg-1~bpo13+1` with a different ABI. `ldd` confirmed that both PHP CLI and Apache’s PHP module load `libxml2.so.2`. There is no supported drop-in fix for this candidate in the checked repositories. Debian Apache remains the release candidate. [Debian libxml2 tracker](https://security-tracker.debian.org/tracker/CVE-2026-6653)
- **Applied backports.** The rebuild installed Debian curl and libcurl `8.23.0-2~bpo13+1` and their HTTP/3 dependencies. PHP reported libcurl `8.23.0` at runtime. The curl project identifies 8.21.0 as fixed for both CVE-2026-12064 and CVE-2026-8458. Trivy 0.66.0 still reports all four package entries and the gate remains at 62 findings. The [scan inventory](image-scan.json) retains the raw gate evidence and records the vendor version assessment separately. Backports support is best effort. [Debian Backports guidance](https://backports.debian.org/Instructions/), [CVE-2026-12064](https://curl.se/docs/CVE-2026-12064.html), [CVE-2026-8458](https://curl.se/docs/CVE-2026-8458.html)
- **Upstream availability.** The public upstream had no 4.x release tag and none of its 33 branch tips locked a patched Symfony YAML. Of the 22 tips with a production Symfony YAML entry, 21 locked 7.4.22 and one locked 6.4.8. The distribution still uses upstream `main` at the selected revision. [Upstream repository](https://github.com/nuxsmin/sysPass), [Symfony advisory](https://symfony.com/blog/ghsa-hwfg-qwvh-2wfx-exponential-and-quadratic-parse-times-in-the-yaml-parser-let-a-single-document-hold-a-process)

The first proxy integration run issued a Secure cookie and failed during browser initialization because the forwarded hostname omitted the high TLS port. The rerun preserved the full host and port and completed browser sign-in. The Compose project default is now explicit, and the default lifecycle and backup examples use the same name.

The scanned image ID is `sha256:f0256976ed75438efe72776c1ec5f6a702f0f8504bfb6e742ebf4c414cbada21`. The PHP base is `php:8.4-apache-trixie@sha256:95c1a1dfaaffef4bcfee563838c50620457a3c00196c4bf5ddb66934d707fea2`. The complete local CycloneDX SBOM is in `artifacts/syspass-review-amd64.cdx.json`. The refreshed database produced the same 62 gated package/advisory pairs. No scanner exceptions were accepted. Validate any newly patched base and upstream commit with the same isolated integration suite and a fresh scan.

## Coverage summary

| Test | Capability | Status | Limitation |
| --- | --- | --- | --- |
| PKG-01 | Compose and entrypoint | passed | Local checks and the hosted static job passed. |
| PKG-02 | Production build | passed | Hosted native amd64 and arm64 builds passed. |
| PKG-03 | Fresh install and CLI | passed | Hosted amd64 and arm64 integration used CLI installation. The local amd64 run also observed the installer form. |
| PKG-04 | Web, API and assets | passed | Invalid-token API request passed. Authorized API operations are tracked separately. |
| PKG-05 | Runtime security | passed | Native amd64. Private paths, nonroot execution, read-only code and startup denial for unwritable config verified. |
| PKG-06 | Restart and recreation | passed | Hosted native amd64 and arm64. The upstream fixture verifies encrypted accounts and attachment bytes after recreation. |
| PKG-07 | Backup and restore | passed | Hosted native amd64 and arm64. Config, SQL import, ciphertext decryption and attachment bytes verified. |
| PKG-08 | Functional recovery | passed | CLI fixture verified decryption and attachment bytes. Chromium sign-in was verified through Caddy. |
| PKG-09 | Legacy upgrade | not_run | No supported direct or intermediate sequence verified |
| PKG-10 | External database | passed | Isolated native amd64 MariaDB 11.4.14 in a separate project. External MySQL and database TLS remain unverified. |
| PKG-11 | Image scan | failed | Hosted scans found 62 HIGH or CRITICAL findings and zero secret matches per image. The local inventory records the detailed severities. |
| PKG-12 | OCI launch candidate | not_run | The PR workflow skipped manual candidate export. |
| PKG-13 | OCI attestations | not_run | Attestations passed for Bookworm. Current Trixie OCI export has not been rerun. |
| PKG-14 | Locale support | passed | The PHP runtime resolved `da.utf8` and `fo.utf8` and returned the expected translations from the packaged catalogs. |
| PKG-15 | Caddy TLS and session cookies | passed | Isolated TLS, public port preservation and Chromium sign-in passed. Production certificate provisioning remains deployment-specific. |
| PKG-16 | TOTP and recovery codes | passed | New enrollment, authenticator sign-in, recovery-code sign-in and rejection of the consumed code passed. Restoring an existing enrollment remains unverified. |
| PKG-17 | Browser credential retrieval | failed | Earlier exploratory browser credential-view check failed. CLI fixture decryption and attachment checks passed. |
| PKG-18 | Authorized JSON-RPC operations | passed | Two scoped account searches returned their expected synthetic records. The same token was denied account view. Requests traversed Caddy and Apache without browser cookies. |
| PKG-19 | Locked production Composer audit | failed | Both hosted jobs exited 1 with eight PHPMailer advisories and one Symfony YAML advisory. |
| PKG-20 | Docker Hub publication | not_run | Local synthetic archive checks and mock registry checks passed without Docker. The mock covered new stable tags, identical retries, conflicting digests, failed tag lookup and registry digest mismatch. Hosted reruns, queueing and publication require passing release checks and the configured Docker Hub environment. |

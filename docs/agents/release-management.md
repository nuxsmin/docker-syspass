<!-- Copyright 2012-2026, Rubén Domínguez -->

# Upstream synchronization and release management

## Update the upstream revision

1. Select an upstream tag or immutable commit and resolve it to a full commit SHA. Read the version provider and upstream security policy. Treat upstream `main` as a compatibility signal for development snapshots.
2. Compare the selected revision against the previous pin. Review PHP constraints and extension requirements, both lockfiles, generated asset paths, HTTP routing and entry points, database driver and schema upgrade scripts, configuration and writable paths, authentication, installation and the upstream test workflows.
3. Update the pin, compatibility assessment and release notes together. If a scheduled or manually triggered compatibility run fails, review the first failing layer and open a scoped proposal. A check against a newer upstream revision leaves the release pin unchanged. If a fix belongs upstream, identify the affected upstream files and expected behavior.
4. Validate the build, installed extensions and platform requirements. Run fresh install, upgrade, recreation and recovery checks on the supported combinations. Review both CPU targets independently. Record tests that ran natively or under emulation.

## Image identities

| Use | Tag shape and meaning |
| --- | --- |
| Stable release | `<application-version>-r<packaging-number>` for a verified upstream stable release. Increment the packaging number when packaging changes for the same application version. |
| Upstream pre-release | `<application-prerelease>-r<packaging-number>` when an upstream pre-release is explicitly selected. |
| Development snapshot | `main-<upstream-short-sha>-<distribution-short-sha>` for a pinned development revision. Retain the full SHAs in metadata. |
| Commit-specific alias | `sha-<upstream-short-sha>-<distribution-short-sha>`, when useful for an explicitly selected pair. |
| `latest` alias | Optional alias for the supported stable release after explicit approval and verification. |
| Digest | Record the OCI index and per-platform digests. Deploy by digest when an immutable identity is required. |

The legacy Docker Hub name is `syspass/syspass`. Preserving it for stable releases requires confirmation of maintainer access and explicit publication approval. GHCR is an additional option subject to the same authorization and verification. The default release line has one PHP version. Add PHP-specific variants only if a second runtime has a tested operational purpose.

## Candidate gates

Build a candidate from the reviewed distribution commit and pinned application source. Review provenance and SBOM for each platform, scan the final images and document every unresolved finding. A vulnerability exception needs maintainer approval, identifier, affected component, rationale, scope and expiration or review criteria. Verify image labels, digests and evidence against the candidate.

Review upstream production dependencies independently of the image severity gate. CI runs `./scripts/audit.sh` against the pinned production lockfile and retains a sanitized image scan report with the per-platform candidate evidence. Both checks must pass before CI exports the candidate archive. Keep dependency fixes in the upstream lockfile and repin after upstream validation. See [current blockers](../verification.md).

Use a protected authorization step before any publishing, tagging or change to a mutable alias. If adopting keyless signing, bind verification to the expected workflow identity and issuer, and verify signatures and attestations by digest. Record update proposals for base images, GitHub Actions and build tooling as separate reviewable changes. Require the packaging checks before promoting any dependency update.

## Publish to Docker Hub

1. Confirm write access to `syspass/syspass`. Configure a GitHub Actions environment named `docker-hub` with required reviewers, prevent self-review, and restrict deployments to `main`. Store `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN` as environment secrets. Use a Docker Hub credential with the permissions needed to read and push the target repository. Enable [Docker Hub tag immutability](https://docs.docker.com/docker-hub/repos/manage/hub-images/immutable-tags/) for stable tags using the regex `^[0-9]+\.[0-9]+\.[0-9]+-r[1-9][0-9]*$`. This protects stable tags from concurrent writes outside the workflow.
2. Run [Publish to Docker Hub](../../.github/workflows/publish.yaml) from `main`. Leave `packaging_revision` blank for a development snapshot. The workflow uses 12 characters from each source revision in the snapshot tag. For a stable release, enter the packaging revision as a positive integer. The upstream tag matching `APPLICATION_VERSION` must resolve to the pinned commit. The resulting tag is `<application-version>-r<packaging-number>`.
3. Wait for static checks and native amd64 and arm64 packaging checks, including integration, Trivy and the locked Composer audit. Each run attempt retains its own candidate and scan artifacts. The publish job uses the artifact IDs returned by the successful jobs for each architecture, including when rerunning only failed jobs. Review those candidates, indexes, attestations and scan results before granting environment approval.
4. The publish job verifies the archive checksums and assembles one OCI index from the tested platform manifests and their attestations. An existing stable tag at the same digest is a successful retry. If it points to a different digest, use a new packaging revision. Record the verified index digest from the run summary and the platform digests from the candidate indexes. This workflow publishes only the planned tag.

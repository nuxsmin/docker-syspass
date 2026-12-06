<!-- Copyright 2012-2026, Rubén Domínguez -->

# Image identities, upstream synchronization and multi-platform evidence

**Status** · Accepted. See the [release policy](../agents/release-management.md) for promotion gates.

## Context and decision

Application changes, packaging changes and base image updates occur independently. Record the full upstream and distribution revisions in candidate metadata, publish only reviewed inputs, and retain OCI digests and evidence with a release. Use pinned revisions for release builds. Compare newer upstream revisions in compatibility jobs and propose pin updates for review. Target `linux/amd64` and `linux/arm64`.

## Alternatives and rationale

Building from a mutable branch for release would make content depend on checkout time. An application-version-only tag would hide packaging rebuilds. Treating a multi-platform build as runtime evidence would hide platform-specific extension and lifecycle failures. Versioned packaging releases, commit identifiers and digests provide traceability while preserving an optional stable alias for existing users.

## Consequences and security

A successful build qualifies the build target only. Link native or emulated runtime evidence to its platform and candidate digest. Keep untrusted workflows read-only. Registry permissions, stable aliases and release tagging require explicit authorization. Retain provenance, SBOMs and scan reports with the candidate. Maintenance updates pass the same gates.

## Verification requirements

Inspect OCI metadata and digests, test selected platforms and document execution mode. Confirm that the release workflow and credentials cannot be invoked by untrusted pull request code. Validate evidence retention and signature verification if signing is enabled.

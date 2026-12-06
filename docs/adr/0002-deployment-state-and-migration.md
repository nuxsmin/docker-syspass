<!-- Copyright 2012-2026, Rubén Domínguez -->

# Database service, persistent state and migration policy

**Status** · Accepted. Consult the [operations guide](../operations.md) for supported procedures and verification limits.

## Context and decision

Application and database replacements have different lifecycle and persistence constraints. Use a separate official MariaDB 11.4 service on the private Compose network. Preserve sysPass configuration and database contents as a matched recovery set. Give temporary files and sessions explicit writable storage. Configure connection details through the upstream installer. Use database password files for bundled database bootstrap and keep application credentials in the upstream-managed configuration.

## Alternatives and rationale

Bundling the database would couple engine upgrades to every application image replacement. Auto-installing from environment variables would introduce a second application configuration path, and could overwrite encryption-related state. Application installation and migration stay under upstream mechanisms. File-based database bootstrap credentials avoid plaintext values in Compose environment declarations.

## Consequences and security

The database and application state volumes have distinct access requirements and both require backup protection. Validate upgrades against disposable restore targets. Rehearse database and application upgrades separately, preserve encryption material and require evidence before claiming any legacy migration path. Rollback uses matching pre-upgrade state and a compatible image.

## Verification requirements

Test fresh installation, failure on unwritable state, container recreation, database restart and a restore of encrypted synthetic accounts. Validate the applicable legacy source, intermediate versions and database before publishing a migration support claim.

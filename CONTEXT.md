<!-- Copyright 2012-2026, Rubén Domínguez -->

# Distribution vocabulary

## Build and identity

| Term | Meaning |
| --- | --- |
| Upstream application revision | The exact sysPass source commit used as the application input. A release tag can identify a candidate whose resolved commit is recorded. |
| Application version | The version declared by that source, including its application build number where relevant. |
| Distribution revision | The docker-syspass commit used to package a given upstream revision. |
| Production image | A distributable image with the dependencies and compiled assets needed to run sysPass. |
| Development image | An image with tools for editing or testing application source. sysPass owns the application development environment. |
| Build context | Files and named inputs made available to the image builder. |
| Image digest | A content identifier for an OCI manifest or index. |
| Image tag | A registry alias for an image manifest or index. |

## Deployment and state

| Term | Meaning |
| --- | --- |
| Deployment | A running or stopped installation formed by services, configuration and persistent storage under a defined operator scope. |
| Runtime configuration | Settings controlling container operation or application behavior after the image is built. |
| Secret | Sensitive material required for access, authentication or cryptographic protection. |
| Persistent application state | Application data retained across container replacement, including application configuration and paired database contents. |
| Health | The result of a named check at a stated layer, such as process or HTTP availability. |
| Readiness | The ability to serve an intended operation with its dependencies in a usable state. Installation completion and database connectivity contribute to readiness. |

## Changes and recovery

| Term | Meaning |
| --- | --- |
| Application upgrade | Changing the sysPass revision in a deployment, including required upstream update steps. |
| Database migration | A change to the application database schema or data format. A database engine upgrade changes the server software and needs its own compatibility checks. |
| Distribution upgrade | Replacing the packaging revision and adapting deployment configuration or state layout as documented. |
| Backup | A matched recovery set containing the application state, database and metadata required by the restore procedure. |
| Restore | Reconstructing a deployment's state from a recovery set. |
| Rollback | Returning to a known-compatible deployment, using the matching application image and restoring pre-change state if necessary. |
| Compatibility | Evidence that a specified combination of upstream source, runtime, database, platform and deployment scenario works. |

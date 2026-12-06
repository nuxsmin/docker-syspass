<!-- Copyright 2012-2026, Rubén Domínguez -->

# Working on the sysPass Docker distribution

This repository owns images, Compose deployments, packaging verification and deployment lifecycle documentation. [Upstream sysPass](https://github.com/nuxsmin/sysPass) owns application behavior, application development and application tests. Agents are contributor tooling.

1. Read [CONTEXT.md](CONTEXT.md) and [the documentation index](docs/README.md). Check the worktree and preserve unrelated changes. Read the relevant issue and acceptance criteria when supplied.
2. Trace the change through the Dockerfile and runtime configuration, Compose, shared scripts, tests and CI. Confirm application behavior against the pinned revision's code, manifests and tests. Read the relevant [ADR](docs/adr/README.md) before changing an architectural decision.
3. Read [verification and documentation](docs/agents/verification.md) for all changes. For upstream updates or releases, also read [upstream synchronization and release management](docs/agents/release-management.md). For sensitive changes, follow [SECURITY.md](SECURITY.md).
4. Report scope, changed files, decisions, checks run, results and remaining blockers. Record the platform and execution mode for container results. Hand off unresolved work with the exact prerequisite and the next check.

## Execution and approvals

- Read [agent execution](docs/agents/execution.md) before CLI, Docker or GitHub operations. Delegation carries the same permissions as the parent task.
- Obtain explicit human approval before building or starting containers as an agent. Approval must cover the project and cleanup scope. Existing deployments, user services, volume removal, persistent data deletion, overwriting restores, production migrations, infrastructure changes and production secret access each require explicit authorization.
- Obtain explicit authorization before committing, pushing, tagging, publishing, changing repository settings or branch protection, dispatching remote workflows, or mutating the issue tracker. Follow [CONTRIBUTING.md](CONTRIBUTING.md) for commit and PR conventions.
- Use synthetic data for verification. Keep secrets, database dumps, generated state, authentication headers and decrypted credentials out of patches, logs and retained evidence.

## Codex routing

Use the least expensive available model that meets quality, latency and risk constraints. Handle trivial tasks directly. For substantial bounded read-only discovery use `routing_explorer`. Handle routine implementation directly or assign one independent change to `routing_implementer`. Use `routing_specialist` for complex cross-service, architecture or security analysis. The coordinator owns integration and validation.

Escalate only after a failed check or unresolved blocker, at most once per workstream. Keep assignments disjoint and avoid nested delegation. Report unavailable requested models and ask for an available alternative. When invoked by `codex-router`, let the wrapper own routing. No agent split is required for work one contributor can complete.

<!-- Copyright 2012-2026, Rubén Domínguez -->

# Verification and documentation

1. Read the acceptance criteria. Identify which build stages, runtime paths, services and operations the change affects. Verify upstream assumptions at the pinned revision.
2. Search Markdown and CI for changed paths, settings and commands. Update the source and guidance together. For a changed decision, preserve the original ADR and mark it superseded with a link to the new ADR.
3. Run the static checks listed by `make help`, including relevant shell, Dockerfile, YAML, Compose and documentation checks when their tools are available. Confirm local links resolve and command arguments match the actual Makefile or script. Inspect the patch with `git diff --check`.
4. Run relevant packaging checks after obtaining approval for Docker execution. Use an isolated Compose project and synthetic credentials. Verify the supported entry points, state survival and error paths affected by the change. Inspect project labels before any manual cleanup and clean only resources owned by the test.
5. Update the coverage inventory with the command, outcome, architecture, native or emulated execution and evidence. Record missing approvals or tools as blockers. A build result and a runtime result describe different checks.

When changing a dependency or image, review support lifecycle, runtime extension requirements, image contents, vulnerability findings and SBOM evidence. When changing a mount or recovery behavior, verify that a recreated or restored deployment can read data created before the change. Publish sanitized findings only.

---
name: docker
description: >
  Dockerfiles, Compose, Podman, BuildKit: build failures, networking, volumes, image size, multi-arch, signing, SBOMs, hardening. Not Kubernetes.
license: MIT
compatibility: "Requires docker or podman. Optional: docker compose, buildkit, cosign, trivy, syft"
metadata:
  source: iuliandita/skills
  date_added: "2026-03-24"
  effort: high
  argument_hint: "[dockerfile-or-compose-or-task]"
---

# Docker & Containers: Production Infrastructure

Build maintainable, reproducible container images and Compose stacks, from local development to production deployments a QSA can audit.

**Target versions**: see `references/versions.md` (verified per the receipt date
in that file). Do not restate version numbers here.

## When to use

- Build or review Dockerfiles, Compose stacks, multi-arch builds, and image supply chains.
- Diagnose build, cache, networking, or volume problems.
- Harden containers for production, PCI-DSS 4.0, or SOC 2.
- Containerize model serving and GPU workloads, or work with Podman, Buildah, Skopeo, or containerd.

## When NOT to use

- Kubernetes manifests, Helm charts, or cluster architecture (use **kubernetes**)
- Pipeline design around image builds, pushes, and deployment (use **ci-cd**)
- Application security audits or broader security audits covering images and supply chains (use **security-audit**)
- Infrastructure provisioning with Terraform (use **terraform**)
- Container management with `community.docker` (use **ansible**); database engine tuning (use **databases**)
- Git tags and release workflows (use **git**)

## AI Self-Check

**Before returning any generated Dockerfile or Compose file, verify against this list:**

- [ ] Multi-stage build used when the app has a build step (TypeScript, Go, Rust, Java, C/C++)
- [ ] Dependencies copied and installed BEFORE source code (layer caching)
- [ ] Final image is slim/distroless/scratch - no build tools, no package caches
- [ ] Non-root `USER` directive present. Verify the effective runtime user is non-root for every production container, including Compose `user:` overrides. Use a numeric UID in production for K8s compatibility.
- [ ] No secrets in `ENV`, `ARG`, or `COPY` - use `--mount=type=secret` or runtime injection
- [ ] Images, including bases, resolved to SHA256 digests before release for production or sensitive workloads; template tags are illustrative
- [ ] Long-running production services have meaningful Dockerfile, Compose, or orchestrator probes; one-shot jobs use exit status and external monitoring is documented
- [ ] `.dockerignore` exists and excludes `.git`, `node_modules`, `.env`, secrets, `__pycache__`, test fixtures, etc.
- [ ] Use `COPY` for ordinary local files; reserve `ADD` for deliberate `.tar.gz` extraction (`ADD` can also fetch URLs)
- [ ] Compose: no `version:` field (obsolete, ignored, and emits a deprecation warning in current Compose - omit it)
- [ ] Compose: health-gated dependencies (see Compose exception below)
- [ ] CPU and memory limits set on production containers
- [ ] Package caches cleaned in same layer: `--no-cache` (apk), `rm -rf /var/lib/apt/lists/*` (apt). For pip: use `--mount=type=cache` OR `--no-cache-dir`, not both.
- [ ] CMD uses exec form (JSON array), not shell form: `CMD ["node", "app.js"]` not `CMD node app.js`
- [ ] **HEALTHCHECK uses available tools**: probe command uses a binary present in the final image (wget in Alpine, curl in Debian, none in scratch/distroless - use the app's own health endpoint)
- [ ] **Engine/Compose syntax checked**: Dockerfile, Compose, BuildKit, and runtime flags match the installed versions
- [ ] **Image provenance considered**: base images, registries, tags, SBOMs, and signatures are handled where risk warrants
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

## Performance

- Order layers from stable to volatile and use BuildKit cache mounts for package-manager caches where available.
- Keep build contexts small, especially in monorepos. Measure startup and debugging needs before stripping runtime tools.

## Best Practices

- Track rebuild cadence for security updates.
- Preview prune and volume-removal commands; persistent data must never be collateral cleanup.

## Workflow

Track progress through these steps.

### Step 1: Determine the domain

Choose Dockerfile, Compose, Security, Registry & CI, or alternative runtimes (Podman, rootless, daemonless). Apply the Production Checklist and AI Self-Check in reviews.

### Step 2: Gather context

Identify language, framework, build system, runtime, dev and production needs, and base image. Check secret delivery (environment, files, Docker secrets, or vault), PCI CDE or other compliance scope, scanning and signing requirements, registry and OCI support, and GPU or Model Runner needs.

### Step 3: Build

Follow the domain-specific section below. Before finishing, run Step 4, the `## Production Checklist`, and the AI self-check.

### Step 4: Validate

On any failure, fix it, return to Step 3, and rerun from `docker build --check` until all checks
pass and no unaccepted HIGH/CRITICAL findings remain. Report any tool that was unavailable.

```bash
# Dockerfile
docker build --check .                # lint without building
docker build -t test-build .          # Use --no-cache only when investigating stale cache or clean-build reproducibility
docker history test-build --format "{{.Size}}\t{{.CreatedBy}}" | head -15

# Compose
docker compose config                 # validate and render
docker compose --dry-run up           # dry-run startup (Compose v5)

# Security (Trivy default; Grype or Docker Scout if the repo already uses them)
if command -v trivy >/dev/null; then
  trivy image --severity HIGH,CRITICAL --exit-code 1 <image>   # see the Trivy versions below
else
  echo "trivy not installed: image scan NOT run; report it as unverified"
fi
syft <image> -o spdx-json             # generate SBOM
cosign verify --key <key> <image>     # verify signature
```

## Dockerfile

Read `references/dockerfile-patterns.md` for complete, production-ready Dockerfile templates (Node.js/Bun, Python, Go, Rust, static site) and BuildKit syntax reference.

### Base image selection

- Need a shell or package manager: use slim Debian or Ubuntu bases (glibc), or Alpine if musl is compatible.
- Need the smallest static runtime: use distroless or `scratch`.
- Need a hardened minimal userspace: use Chainguard or another verified Wolfi-style base.
- Keep builders and runtimes separate; `golang`, `rust`, and other heavy toolchain images stay in build stages only.

### Key patterns

Use `# syntax=docker/dockerfile:1` or enable BuildKit with `DOCKER_BUILDKIT=1`. See `references/dockerfile-patterns.md` for the multi-stage Node.js 22 example with a distroless Debian 13 runtime and for cache mounts, secret mounts, heredocs, and SLSA/SBOM attestations.

**`docker init`**: scaffolds Dockerfile + compose.yaml + .dockerignore. Good starting point, always review.

### What NOT to write

- `MAINTAINER` (deprecated - use `LABEL maintainer="..."`)
- `RUN cd /dir && ...` (use `WORKDIR /dir`)
- Separate `RUN` for each package install (chain with `&&`)
- `chmod 777` on anything
- Mutable `:latest` and implicit tags
- `ENTRYPOINT` + `CMD` together unless ENTRYPOINT is the binary and CMD is overridable default args (e.g., `ENTRYPOINT ["/app"]` + `CMD ["--config", "/etc/app.yaml"]`)

## Compose

Read `references/compose-patterns.md` for complete Compose v5 templates (web+db, dev override, production hardened, AI/ML stack) and network/volume patterns.

### Compose v5

- Expect Bake-based builds, `watch`, dry-run validation, and newer model-oriented service wiring.

### Key patterns

Keep `compose.yaml` production-ready. Put hot reload, source bind mounts, and debug ports in the auto-loaded `compose.override.yaml`, and select production files explicitly. See Dev/Prod Separation in `references/compose-patterns.md`.

**Secrets**: use top-level `secrets:` with `file:` or `external: true`, reference via `_FILE` env convention (e.g., `POSTGRES_PASSWORD_FILE: /run/secrets/db_pass`). Never hardcode secrets in `environment:`. See `references/compose-patterns.md` for the full template with secret wiring.

**Health-gated dependencies**: use `depends_on:` with `condition: service_healthy` - bare `depends_on` is ordering only, no readiness guarantee. Exception: dependencies that cannot expose a healthcheck; comment the exception inline.

### Compose anti-patterns

- `container_name` on every service (breaks `docker compose up --scale`)
- `restart: always` without healthcheck (infinite restart of broken containers)
- `network_mode: host` when port mapping works (replace with a user-defined bridge network and explicit `ports:` mapping)
- Mounting the entire project directory in production
- `privileged: true` on a compose service instead of the host LXC
- 20+ inline `environment:` entries (use `env_file:`)

## Security

Read `references/security-and-compliance.md` for runtime hardening and scanning tool comparisons.

### Critical vulnerabilities (2025-2026)

The full CVE table (Docker Desktop, runc, Trivy, Model Runner, BuildKit, Engine, Podman, go-archive) with impacts and fixed versions lives in `references/security-and-compliance.md`; read it when reviewing versions or answering a CVE question.

**Action items**: upgrade runc to >= 1.4.0, BuildKit to >= 0.33.1, Docker Desktop to >= 4.71.0 (prefer the current 4.93.0 snapshot), Docker Engine to >= 29.8.2, and Podman to >= 6.1.3 or 5.8.8.

### Hardened Compose baseline

Every production service should start from this, relax only what's needed:

```yaml
services:
  app:
    image: myapp:1.0.0          # pinned, never :latest
    read_only: true
    security_opt:
      - no-new-privileges:true
    cap_drop:
      - ALL
    cap_add: []                 # add ONLY what's needed (see note below)
    tmpfs:
      - /tmp
    user: "1001:1001"
    healthcheck:
      test: ["CMD-SHELL", "wget -qO /dev/null http://localhost:8080/health || exit 1"]
      interval: 30s
      timeout: 5s
      start_period: 15s
      retries: 3
    deploy:
      resources:
        limits:
          memory: 512M
          cpus: "1.0"
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"
```

**`cap_drop: ALL` warning**: many images (LSIO, HOTIO, official redis/postgres, anything using
gosu/setpriv/su-exec) start as root and drop privileges at runtime. They need at minimum
`cap_add: ["SETUID", "SETGID"]`, and images that chown files at startup also need `"CHOWN"`.
Always read the image's entrypoint to determine required capabilities before applying blanket
drops. Blind `cap_drop: ALL` with empty `cap_add` causes CrashLoopBackOff. See the
security-audit skill's "No blanket capability drops" rule for detailed guidance.

For a hardened Dockerfile pattern, see `references/dockerfile-patterns.md` (Language Templates section).

### Supply chain security

- **Sign images** with cosign (Sigstore): `cosign sign --key cosign.key <image>@<digest>`
- **Generate SBOMs** at build time: `syft <image> -o spdx-json`
- **Verify at deploy**: `cosign verify --key cosign.pub <image>@<digest>`
- **Rescan published images on a schedule** with the CI scanner or registry-side scanning.
- **Trivy**: use v0.76.2 from official releases, never below v0.72.0 (CVE-2026-63328 affects every earlier release). v0.69.4-6 contained credential-stealing malware; do not use any v0.69.x. Rotate ALL secrets if a compromised version ran, including in CI between March 19-23, 2026.

### PCI-DSS 4.0 container requirements (summary)

The per-requirement summary (Req 1 through Req 11.5) and the full mapping are in `references/security-and-compliance.md`.

## Registry & CI

### CI pipeline pattern

- Build with `docker build --check` first, then `buildx` with provenance and SBOM output.
- Scan before deploy, sign by digest, and keep an SBOM artifact even if the registry also stores one.

### Docker Model Runner (AI/ML)

Read `references/compose-patterns.md` for the Model Runner Compose integration and the GPU container settings (`deploy.resources.reservations.devices`, `shm_size`).

## Production Checklist

### Deploy-time additions

Run the deploy-time checklist (runtime and tool floors, signing, SBOMs, scanning, logging, hardening) in `references/production-checklist.md`.

### Compliance (PCI-DSS 4.0)

For PCI scope, run the compliance checklist in `references/production-checklist.md`.

## Reference Files

- `references/dockerfile-patterns.md` - Dockerfile templates and build patterns
- `references/compose-patterns.md` - Compose patterns and common stack layouts
- `references/security-and-compliance.md` - full 2025-2026 CVE table, Trivy compromise lessons, scanning and signing, container hardening, compliance guidance, and safe public custom image publishing
- `references/alternative-runtimes.md` - Podman, Buildah, Skopeo, and related runtime patterns
- `references/versions.md` - dated version receipts (pins, sources, security floors)
- `references/production-checklist.md` - deploy-time and PCI-DSS 4.0 compliance checklists; read before shipping to production

## Output Contract

Follow `references/output-contract.md` when analyzing, reviewing, auditing, or improving existing repo content. Save reports to `docs/local/audits/docker/<YYYY-MM-DD>-<slug>.md`.

## Rules

Apply the AI Self-Check and the Security section's Trivy requirements. Pin CI tools and actions to immutable digests, using SHA256 for tool images (Trivy CVE-2026-33634, March 2026, and tj-actions CVE-2025-30066 via reviewdog CVE-2025-30154, March 2025).

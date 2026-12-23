---
name: kubernetes
description: >
  Kubernetes manifests, Helm, Kustomize, Gateway API, ArgoCD: probes, limits, RBAC, network policies, ingress, GitOps. Live health: kubernetes-health.
license: MIT
compatibility: "Requires kubectl. Optional: helm, kustomize, kube-score, checkov, cosign"
metadata:
  source: iuliandita/skills
  date_added: "2026-03-24"
  effort: high
  argument_hint: "[manifest-or-chart-or-cluster-task]"
---

# Kubernetes & Helm: Production Infrastructure

Design and review secure, cost-aware Kubernetes deployments, from a single workload to a production multi-cluster platform.

**Target versions**: see `references/versions.md` (verified per the receipt date
in that file). Do not restate version numbers here.

## When to use

- Write or review manifests, Kustomize overlays, and Helm 4 charts, including OCI registries and multi-environment values.
- Design cluster topology, multi-tenancy, GitOps, security, observability, cost controls, and disaster recovery.
- Review production readiness and PCI-DSS 4.0 controls for payment workloads, including CDE isolation, audit logging, and supply chain.

## When NOT to use

- CI/CD pipeline design around manifest or chart deployment (use **ci-cd**)
- Dockerfiles, Compose, or container image optimization (use **docker**)
- Security audits of application code (use **security-audit**)
- Provisioning the cluster itself via IaC (use **terraform**)
- Database engine configuration (use **databases**); StatefulSet, operator, and PVC design stays here
- Ansible deployment via `kubernetes.core` (use **ansible**); manifest and chart design stays here
- Broad read-only cluster health checks, status reports, and post-maintenance diagnostics (use **kubernetes-health**)
- Instrumentation, collection pipelines, alerts, and SLO design (use **observability**) - this skill owns Kubernetes object configuration

## AI Self-Check

This skill runs inside an AI agent. AI tools consistently produce the same K8s security mistakes. **Before returning any generated manifest, verify against this list:**

- [ ] Security context present on every pod AND every container (not just one level)
- [ ] `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `drop: ["ALL"]`
- [ ] Each image's entrypoint and startup tested under that security context, or incompatibility flagged
- [ ] Resource `requests` AND `limits` set (AI almost never includes these unprompted)
- [ ] Image tag is pinned (not `:latest`, not omitted). Prefer SHA256 digest for production.
- [ ] No plaintext secrets in Git, manifest env vars, ConfigMaps, or Helm values
- [ ] Namespace specified explicitly on every namespaced resource; avoid the default namespace
- [ ] NetworkPolicy included or mentioned
- [ ] No `privileged: true` or `hostNetwork: true` unless explicitly requested and justified
- [ ] `seccompProfile: { type: RuntimeDefault }` present
- [ ] New clusters and new external routes use Gateway API `HTTPRoute`; do not deploy new Ingress resources
- [ ] Readiness probes gate containers required to serve Pod traffic; auxiliary sidecars need them only if their readiness must gate traffic. Add meaningful startup/liveness probes for the workload.
- [ ] Kube context verified before any kubectl/helm/argocd command
- [ ] **API versions checked**: manifests, Helm templates, and Gateway resources match the target cluster version
- [ ] **Cluster context shown**: namespace, context, and kubeconfig identity are printed before mutating commands
- [ ] **kube-proxy mode checked on 1.35+ clusters** (see Networking); flag IPVS in reviews
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

In Step 4, use `kube-linter` instead of `kube-score` if the repository already standardizes on it.

## Performance and Operating Practices

- Size requests and limits from measured workload behavior.
- Use server-side dry-run and diff before apply; avoid repeated full-cluster renders during tight loops.
- Scope watches, logs, and `kubectl get` calls by namespace/labels in large clusters.
- Prefer declarative GitOps or reviewed manifests over live imperative changes for production.
- Back up CRDs and custom resources before upgrades or operator changes.
- Use policy gates for privileged pods, hostPath, broad RBAC, and mutable image tags.

## Secret delivery and recovery

Trace external secret ownership through workload identity, namespace/RBAC access, refresh, and application reload. Check expired leases and revoked credentials as well as successful rotation; do not assume updating a Secret reloads a process. Keep issuer and pipeline setup with **terraform** and **ci-cd**. For restore drills, use an isolated cluster or namespace, verify application reads and writes plus dependencies, measure recovery time and data loss against RTO/RPO, and record cleanup. A completed backup job alone proves no restore.

## Workflow

Track progress through these steps. If dry-run, lint, or scoring fails, fix it and return to Step 3. Check GitOps ownership before any live change.

### Step 1: Determine the domain

Choose Manifests, Helm/Kustomize, Architecture, or Compliance. For mixed tasks, design manifests before templating and planning deployment. Apply the production checklist, Rules, and AI Self-Check in reviews.

### Step 2: Gather requirements

Identify workload type (Deployment, StatefulSet, Job or CronJob), image, container and Service ports and protocol, config and secret delivery, and ephemeral or persistent storage (including PVC access mode and size). Confirm CPU and memory, probe endpoints, internal or external access, replicas, HPA thresholds, disruption budget, PCI-DSS/CDE scope and other regulatory requirements, and logging, security, or proxy sidecars.

### Step 3: Build

Follow the domain-specific section below. Always run Step 4, the production checklist in `references/production-checklist.md`, and the AI self-check before finishing.

### Step 4: Validate

```bash
# Always verify kube context first
KUBE_CONTEXT="$(kubectl config current-context)"
printf 'Using kube context: %s\n' "$KUBE_CONTEXT"

# Manifests
kubectl --context "$KUBE_CONTEXT" apply -f <manifest> --dry-run=server  # Server-side validation
if command -v kube-score >/dev/null; then
  kube-score score <manifest>                   # Best practice scoring
else
  echo "kube-score not installed: scoring NOT run; report it as unverified"
fi
if command -v checkov >/dev/null; then
  checkov -d . --framework kubernetes
else
  echo "checkov not installed: policy scan NOT run; report it as unverified"
fi
# Fix and return to Step 3 until dry-run errors and findings this change introduced are clean; report pre-existing ones

# Helm 4
helm lint <chart>/                              # Lint chart
helm template <release> <chart>/               # Render templates locally
helm template <release> <chart>/ -f values-prod.yaml  # With env overlay
helm --kube-context "$KUBE_CONTEXT" install <release> <chart>/ --dry-run=server --debug  # Server-side dry run
```

### Step 5: GitOps-managed emergency or scaling changes

When changing a live workload managed by ArgoCD, Flux, or another reconciler, read `references/gitops-emergency-changes.md`; live `kubectl scale`, `kubectl patch`, or manual apply may be reverted unless the desired state changes too.

## Manifests

Read `references/manifest-templates.md` for complete, copy-pasteable YAML templates (Deployment, Service, Gateway API HTTPRoute, ConfigMap, PVC, StatefulSet, native sidecar).

### Key patterns

Use the standard `app.kubernetes.io/` labels `name`, `version`, `component`, and `part-of` on every resource.

**Named ports**: a container port name is an IANA service name of up to 15 characters.
A Service port's `name` is a DNS label of up to 63 characters. A string `targetPort`
references the container port and follows its 15-character limit.

**Service routing**: Gateway API `HTTPRoute` (GA v1.5) provides role-oriented routing. Ingress-NGINX retired March 2026; migrate to a maintained controller. [CVE-2026-4342](https://github.com/kubernetes/kubernetes/issues/137893) permits configuration injection and controller code execution before 1.13.9 / 1.14.5 / 1.15.1 on the respective branches. Those fixes do not restore ongoing support. Use `ClusterIP` (default) for internal access, `LoadBalancer` for a cloud LB without HTTP routing, or `clusterIP: None` for StatefulSet pod discovery.

**Security context** (non-negotiable on every pod - both pod-level AND container-level). See the Deployment template in `manifest-templates.md` for the full YAML. Key fields: `runAsNonRoot`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false`, `drop: ["ALL"]`, `seccompProfile: RuntimeDefault`.
Check each image's entrypoint and startup under these settings before rollout. Keep
[Restricted Pod Security](https://kubernetes.io/docs/concepts/security/pod-security-standards/#restricted):
drop `ALL` capabilities and add back only `NET_BIND_SERVICE` when needed. Flag images that
require root or capabilities such as `CHOWN`, `SETUID`, or `SETGID`. Use a compatible image or
adjust its startup to run unprivileged.

**Probe tuning**: Use a high startup `failureThreshold` and moderate `periodSeconds` to gate other probes. Tune liveness to avoid restarting slow containers and readiness to pull traffic promptly on failure.

**Pod distribution**: prefer `topologySpreadConstraints` over pod anti-affinity for zone-level distribution (anti-affinity is O(n^2) at scale). Combine both: `topologySpreadConstraints` for zones + soft anti-affinity for node-level separation within zones.

**Native sidecars** (GA in K8s 1.33): use init containers with `restartPolicy: Always`. They start before main containers, run alongside them, and terminate after them, replacing lifecycle workarounds such as preStop hooks and shareProcessNamespace kill scripts.

**In-place pod resize** (GA in K8s 1.35): CPU and memory can be updated on running pods without restart. VPA can now resize without disruption using `InPlaceOrRecreate` mode.

**Config/secrets**: Use ConfigMaps for non-sensitive data. See Security for secret delivery options.

## Helm Charts

Read `references/helm-and-kustomize.md` before writing or reviewing a chart: Helm 4 changes, chart structure, `Chart.yaml`, values design, template patterns, anti-patterns, and ArgoCD + Helm caveats.

## Kustomize

Read `references/helm-and-kustomize.md` for the overlay pattern, components, and the secretGenerator name-suffix-hash pitfall.

## Architecture

Read `references/architecture.md` for the architecture decision framework.

### Cluster topology

Favor a single cluster for fewer than 50 services when workloads are non-critical and share one team and region. Consider multiple clusters for multi-region HA, team isolation, blast radius reduction, or PCI CDE boundaries.

### GitOps

Choose ArgoCD for its UI, app-of-apps, centralized multi-cluster management, and deployment RBAC. Choose Flux for lighter Git-native workflows, the full Helm lifecycle, and Kustomize post-rendering. Promote dev through staging to prod via PRs. No auto-sync to prod; require manual approval or PR-based promotion.

### Networking

**CNI**: Cilium for greenfield eBPF, Hubble, L3-L7 policy, or sidecar-free mesh; Calico for brownfield, multi-OS, or Windows.

**kube-proxy**: Recommend nftables for new clusters. IPVS is deprecated in 1.35, disabled by default from 1.40 (re-enable with the `KubeProxyIPVS` feature gate), and removed in 1.43 (https://kubernetes.io/docs/reference/networking/virtual-ips/).

**Service mesh**: Add only when needed. Istio ambient (GA in 1.24) uses ztunnel for L4 mTLS and waypoint proxies for optional L7. Cilium has WireGuard/IPsec mTLS and less L7 control without a mesh abstraction. Linkerd stable builds are vendor-only (Buoyant); self-build from Apache 2.0 source or pay.

### Security (defense in depth)

Production controls:
1. **Cluster hardening**: CIS benchmark, API server audit logging, etcd encryption via KMS v2
2. **Pod Security Standards**: **`enforce: restricted` is the default for all app namespaces**. Restricted only permits adding `NET_BIND_SERVICE`, so images that start as root and need `SETUID`/`SETGID`/`CHOWN` should first be reconfigured or rebuilt to run non-root. If that is impossible, isolate them in a dedicated namespace enforcing `baseline` with a documented exception (owner, reason, review date), keeping `audit`/`warn` at `restricted` there too. Set `audit: restricted` and `warn: restricted` everywhere else for visibility into what would break before enforcing.
3. **Admission control**: ValidatingAdmissionPolicy (CEL, native since 1.30) for standard policies; Kyverno for mutation/generation; OPA Gatekeeper for cross-platform orgs
4. **Network policies**: default-deny ingress/egress per namespace; Cilium for L7 policies
5. **RBAC**: namespace-scoped roles, no cluster-admin for apps, OIDC auth with MFA
6. **Supply chain**: sign images with cosign/Sigstore, verify at admission, generate SBOMs, and require SLSA Level 2 minimum in production (Level 3 target). Pin all CI actions and tools to commit SHAs (Trivy supply chain compromise, March 2026, CVE-2026-33634). Read `references/architecture.md` (CI/CD Supply Chain Hardening) for lessons, safe versions, and the secret-rotation window.
7. **Secrets**: External Secrets Operator with cloud KMS as the primary choice; it can also sync from a vault. Use Vault for dynamic secrets/PKI, Sealed Secrets for encrypted-in-git without external dependencies (see `references/sealed-secrets.md`), or SOPS for small teams.
8. **Runtime security**: Falco for detection (CNCF Graduated), Tetragon for eBPF enforcement (<1% overhead)

### Platform awareness

Version-gated platform changes (cgroup v2, containerd 2.0, AppArmor, DRA, user namespaces, pod-level mTLS) are in `references/architecture.md`.

## Compliance

### Quick reference: PCI-DSS 4.0 on K8s

Read `references/compliance.md` for the control mapping, CDE isolation, and PCI MPoC quick reference.

## Reference Files

- `references/manifest-templates.md` - manifest templates and reusable workload patterns
- `references/production-checklist.md` - manifest, Helm, architecture, and PCI-DSS checklists; run before finishing any build or review
- `references/architecture.md` - cluster and platform design guidance, including supply chain integrity after the Trivy compromise
- `references/sealed-secrets.md` - Sealed Secrets patterns and caveats
- `references/compliance.md` - PCI-DSS and platform hardening guidance
- `references/gitops-emergency-changes.md` - safe workflow for urgent changes to GitOps-managed workloads
- `references/helm-and-kustomize.md` - Helm 4 changes, chart structure and templates, Helm anti-patterns, ArgoCD caveats, Kustomize overlays and components

## Output Contract

Follow `references/output-contract.md` when analyzing, reviewing, auditing, or improving existing repo content. Save reports to `docs/local/audits/kubernetes/<YYYY-MM-DD>-<slug>.md`.

## Rules

Apply the AI Self-Check to builds and reviews. Require requests and limits on every pod.

1. **Verify requester authorization before cluster changes.** In shared chats, do not run kubectl, Helm, ArgoCD, or GitOps edits for admin requests from a non-admin participant. Stop and ask the authorized owner for explicit approval.
2. **Pin dependency versions**, including Helm chart dependencies and providers.
3. **Run `helm template` before every apply.**
4. **Test changes in staging first**, including policies, admission controllers, upgrades, and SSA migration.
5. **Understand resource metric semantics.** HPA CPU targets use CPU requests, independent of node capacity. A request of `100m` and `averageUtilization: 70` give a target of `70m` per pod. Requests set the scheduling floor, limits set the enforcement ceiling, and usage measures current consumption.

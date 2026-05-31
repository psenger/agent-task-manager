# Castellan — Run Configuration Specification

## Status

**DRAFT — PARTIALLY UNRESOLVED.** All `[UNRESOLVED]` items must be resolved before M1.5 (Workflow Engine) and M1.8 (Polling Agent) can be completed.

---

## Overview

A run is defined by a `.castellan.yml` file that lives **in the target repository**, alongside the code the agents will operate on. This means:

- The workflow definition is version-controlled with the code
- A PR that changes the code can also change how agents process it
- Castellan does not own the workflow definition — the repository does

The bootstrap sequence is:
1. A trigger (human via UI, CI via API, or webhook) tells Castellan: here is a repo, a branch, and optionally a config file path
2. Castellan fetches the config from the repo
3. Castellan parses the DAG and spawns the first container(s)
4. Each container starts with access to the repo and the information it needs to do its work

---

## Two Levels of Configuration

### 1. System Configuration (Castellan-level)

How the Castellan platform is deployed and what it connects to. Stored as environment variables on the Castellan backend process. Never stored in a repo.

Covered in `deployment-guide.md`. Not repeated here.

### 2. Run Configuration (repo-level)

What a specific workflow does: which agents run, in what order, with what images and parameters. Stored as `.castellan.yml` at the root of the target repository by convention.

The full schema is in `workflow-config-schema.md`. This document focuses on the config fields that govern **fetching**, **bootstrapping**, and **repo access** — the parts that connect the config file to the running containers.

---

## Extended Config Structure

The following fields are added to `.castellan.yml` beyond what `workflow-config-schema.md` currently defines:

```yaml
# .castellan.yml

name: "Refactor auth module"
description: "Optional"

# --- Repo and source control ---
repo:
  url: "https://github.com/org/repo"          # required
  branch: "main"                               # default branch; overridden at trigger time
  config_path: ".castellan.yml"               # path to this file within the repo (default: .castellan.yml)
  credentials: "repo-creds"                   # reference to a named credential stored in Castellan settings
                                               # [UNRESOLVED-RC1]

# --- How agents get access to the repo ---
workspace:
  strategy: clone                              # see Workspace Strategies below [UNRESOLVED-RC2]
  path: "/workspace"                          # mount point or clone target inside containers (default: /workspace)

# --- Agents (as per workflow-config-schema.md) ---
agents:
  - name: analyze
    image: myorg/analyst-agent:latest
    env:
      WORKSPACE: "/workspace"                 # agents reference the workspace via env var
```

---

## Trigger Sources

A run can be triggered from three sources. All three result in the same internal bootstrap sequence.

### 1. UI (human-initiated)

User pastes or uploads a `.castellan.yml` in the New Run screen. Optionally overrides `repo.branch`.

Castellan uses the `repo.url` and `repo.credentials` from the config to fetch the repo.

### 2. API (CI-initiated)

```bash
curl -X POST https://castellan.example.com/runs \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/yaml" \
  --data-binary @.castellan.yml
```

Or trigger by reference (Castellan fetches the config itself):

```bash
curl -X POST https://castellan.example.com/runs \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "repo": "https://github.com/org/repo",
    "branch": "feature/my-branch",
    "configPath": ".castellan.yml",
    "credentials": "repo-creds"
  }'
```

### 3. Webhook (event-initiated)

[UNRESOLVED-RC3] — see below.

---

## Bootstrap Sequence

```
Trigger received
      │
      ▼
1. Castellan fetches .castellan.yml from the repo
   (git clone --depth 1 --branch <branch> -- config file only)
      │
      ▼
2. Castellan parses and validates the DAG
   - Checks for cycles
   - Validates all depends_on references exist
   - Validates all condition expressions are parseable
   - Rejects if required fields are missing
      │
      ▼
3. Run record created in PostgreSQL (status: queued)
      │
      ▼
4. Polling agent picks up the run via GET /jobs/next
      │
      ▼
5. For each agent with no depends_on (root nodes):
   Castellan spawns the container via the runtime driver
   with:
     - CASTELLAN_* env vars (API URL, run ID, agent ID, token, MCP URL)
     - CASTELLAN_WORKSPACE_* vars (strategy, path, repo URL, branch, credentials token)
     - Agent-specific env vars from the config
      │
      ▼
6. Container starts → applies workspace strategy → begins work
      │
      ▼
7. Container posts events and result to Castellan
      │
      ▼
8. Castellan advances the DAG, spawning downstream agents
```

---

## Workspace Strategies

How does a container get access to the repository code?

This is one of the most environment-dependent decisions in the system. The right strategy depends on the runtime (Docker local vs ECS vs ACI) and the size of the repository.

### Strategy: `clone` (default)

Each container clones the repository itself at startup using credentials injected as environment variables. The repo is cloned to `workspace.path` inside the container.

```
Container startup:
  git clone --depth 1 --branch $CASTELLAN_WORKSPACE_BRANCH \
            $CASTELLAN_WORKSPACE_REPO /workspace
```

**Pros**: Works identically on Docker, ECS, and ACI. No shared filesystem needed. Simple.

**Cons**: Every container clones independently — N agents = N clones. Slow for large repos. Uses container ephemeral storage (limited on Fargate).

**Injected env vars**:

| Variable | Description |
|----------|-------------|
| `CASTELLAN_WORKSPACE_STRATEGY` | `clone` |
| `CASTELLAN_WORKSPACE_REPO` | Repository URL |
| `CASTELLAN_WORKSPACE_BRANCH` | Branch or commit SHA |
| `CASTELLAN_WORKSPACE_PATH` | Target directory inside container |
| `CASTELLAN_WORKSPACE_TOKEN` | Short-lived git credential (read-only) |

### Strategy: `volume` (Docker local only)

Castellan clones the repository once on the host into a named Docker volume. Each container mounts the volume read-only. Agents that need to write (commit code) mount a per-agent overlay or work in a git worktree.

**Pros**: Single clone shared across all agents in a run. Fast for large repos.

**Cons**: Docker-only. Cannot be used with ECS or ACI without a shared network filesystem (EFS/Azure Files).

**[UNRESOLVED-RC2]**: Determine whether `volume` strategy requires a separate `efs` / `azure-files` variant for cloud runtimes, or whether `clone` is mandated for cloud deployments.

### Strategy: `efs` / `azure-files`

[UNRESOLVED-RC4] — Network-attached filesystem shared across containers in a run. Allows single clone, shared across ECS tasks or ACI containers. Requires EFS (AWS) or Azure Files to be provisioned and mounted into the agent task/container group definition.

---

## Credential Management

### Repository Credentials

Agents need read access to the repository to clone it. Agents that commit back need write access.

Credentials are stored in Castellan's settings (never in `.castellan.yml`). The config references them by name: `credentials: "repo-creds"`.

At spawn time, Castellan issues a **short-lived token** (not the raw credential) to the container via `CASTELLAN_WORKSPACE_TOKEN`. This token:
- Has a TTL equal to the run's expected duration (default: 4 hours)
- Is read-only unless the agent's config explicitly requests write access
- Is revoked by Castellan when the container posts its result

**[UNRESOLVED-RC1]**: Define the credential types Castellan will support:

| Type | Description | Status |
|------|-------------|--------|
| GitHub App | Preferred for GitHub repos — scoped, auditable, revocable | [UNRESOLVED] |
| GitHub PAT | Personal access token — simple but user-scoped | [UNRESOLVED] |
| GitLab token | Project or group access token | [UNRESOLVED] |
| SSH key | Generic git credential | [UNRESOLVED] |
| Generic HTTPS | Username + password / token for any git host | [UNRESOLVED] |

Decide which credential types are supported in Phase 1 vs Phase 3.

### Image Registry Credentials

How containers pull their own images from ECR/ACR/Docker Hub is covered in `runtime-driver-spec.md`. Not repeated here.

### Agent Secrets

Agents often need secrets beyond git credentials (API keys, database URLs, etc.). These must not live in `.castellan.yml` (which is committed to the repo).

**[UNRESOLVED-RC5]**: Define how agent secrets are managed:

| Option | Description |
|--------|-------------|
| Castellan secret store | Secrets stored in Castellan's database, referenced by name in config, injected as env vars at spawn |
| External secret manager | Castellan retrieves secrets from AWS Secrets Manager / Azure Key Vault at spawn time and injects them |
| Runtime native | ECS task uses IAM roles; ACI uses managed identity — no secret injection needed for cloud-native resources |

Recommendation: Castellan secret store for Phase 1 (simple, self-contained). External secret manager integration in Phase 3.

---

## Config Validation

Castellan validates the config at two points:

### 1. At Submission (before the run is created)

- YAML is parseable
- All required fields present (`name`, at least one agent with `name` and `image`)
- DAG has no cycles
- All `depends_on` references resolve to defined agent names
- All `condition` expressions are syntactically valid
- `tools` list contains only known tool names
- No privilege escalation in `tools` (agent cannot grant tools it doesn't hold)

Returns a 400 with a structured error list if validation fails. The run is not created.

### 2. At Spawn Time (before each container starts)

- Referenced `credentials` name exists in Castellan settings
- Image URI is reachable (optional check — configurable, default: skip)
- Resource limits are within the deployment's configured maximum

Spawn-time validation failures mark the specific agent as `failed` and halt dependent agents. The run is not cancelled unless the failed agent is a root node with no alternate paths.

---

## [UNRESOLVED-RC3] Webhook Triggers

The question: can an external system (GitHub, GitLab, Bitbucket) push an event to Castellan that automatically triggers a run?

**Why it matters**: This is how a push to `main` automatically runs an agent workflow — the CI/CD integration story.

**Proposed design**:

```
GitHub push event → POST /webhooks/github → Castellan validates signature
                                          → reads trigger config from .castellan.yml
                                          → creates a run for the pushed branch
```

Trigger config in `.castellan.yml`:

```yaml
triggers:
  - on: push
    branches: ["main", "release/*"]
  - on: pull_request
    branches: ["main"]
```

**[UNRESOLVED]**:
- Which webhook providers to support in Phase 1 vs Phase 3? (GitHub is the obvious first.)
- How does Castellan verify webhook signatures?
- Should webhook-triggered runs use the config from the pushed commit, or the config from `main`?

---

## Impact on Roadmap

| Milestone | Blocked By |
|-----------|-----------|
| M1.5 (Workflow Engine) | UNRESOLVED-RC2 (workspace strategy must be decided before engine can bootstrap containers) |
| M1.8 (Polling Agent) | UNRESOLVED-RC1 (credential types must be decided — polling agent fetches the repo config) |
| M3.1 (ECSDriver) | UNRESOLVED-RC4 (EFS strategy for shared workspace in cloud) |
| M3.2 (ACIDriver) | UNRESOLVED-RC4 (Azure Files strategy) |
| M3.4 (API Keys + Webhooks) | UNRESOLVED-RC3 (webhook trigger design) |
| M3.5 (Secrets) | UNRESOLVED-RC5 (secret injection strategy) |

---

## Open Questions Summary

| ID | Question | Blocks |
|----|----------|--------|
| UNRESOLVED-RC1 | Which credential types are supported (GitHub App, PAT, SSH, etc.)? | M1.8 |
| UNRESOLVED-RC2 | Is `volume` strategy cloud-compatible, or is `clone` mandated for ECS/ACI? | M1.5, M3.1, M3.2 |
| UNRESOLVED-RC3 | Webhook trigger design — providers, signature verification, which config version to use | M3.4 |
| UNRESOLVED-RC4 | Shared filesystem strategy for cloud (EFS / Azure Files) | M3.1, M3.2 |
| UNRESOLVED-RC5 | Agent secret injection — Castellan store vs external secret manager | M3.5 |

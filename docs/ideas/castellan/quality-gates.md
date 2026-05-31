# Castellan — Quality Gates

Four categories: development gates (CI), phase completion criteria, runtime/operational gates, and agent output gates.

---

## A. Development Quality Gates (CI)

These must pass on every pull request before merge. No exceptions.

### TypeScript
- `tsc --noEmit` with `strict: true` — zero type errors
- No `any` without explicit `// eslint-disable` comment and justification

### Linting and Formatting
- ESLint: zero errors (warnings allowed, reviewed in PR)
- Prettier: no formatting diffs
- `import/no-unused-vars`, `no-console` (use structured logger instead)

### Tests
- Unit tests: all pass
- Integration tests: all pass against a real PostgreSQL and Redis instance (no mocks for DB or Redis)
- Coverage thresholds (enforced, build fails below):

| Scope | Threshold |
|-------|-----------|
| Statements | 80% |
| Branches | 75% |
| Functions | 80% |
| Lines | 80% |

- Runtime driver tests: each driver has an integration test that spawns a real container, receives an event callback, and cleans up. DockerDriver runs in CI via Docker-in-Docker. ECSDriver and ACIDriver tested against real cloud accounts in a dedicated CI environment (not on every PR — scheduled nightly).

### Security
- `npm audit --audit-level=high` — zero high or critical vulnerabilities
- No secrets committed: `detect-secrets` pre-commit hook
- OWASP dependency check on every release build
- Agent tokens must expire: any token with `expiresAt: null` fails a unit test

### Build
- `docker build` succeeds for `backend` and `polling-agent` images
- Image size regression: alert (not fail) if image grows more than 20% vs previous build

### Commit Hygiene
- Conventional commits enforced (`feat:`, `fix:`, `chore:`, etc.)
- No merge commits on `main` (rebase only)
- Branch naming: `feat/`, `fix/`, `chore/`

---

## B. Phase Completion Criteria

A phase is done when every item in its checklist is checked **and** the acceptance tests below pass.

### Phase 1 — Foundation

**Acceptance tests** (manual smoke tests, run against a fresh Docker Compose install):

- [ ] Start from zero: `docker compose up` with no existing volumes, admin user is created on first boot
- [ ] Login with local credentials
- [ ] Paste a valid `.castellan.yml` with two sequential agents, launch the run
- [ ] Both agent containers start, post events, and complete
- [ ] SSE log stream displays events in order with no gaps
- [ ] Cancel a running workflow — containers stop within 10 seconds, run marked `cancelled`
- [ ] Run history shows the completed and cancelled runs
- [ ] Concurrency: launch 5 runs simultaneously — only 3 run at once, 2 queue
- [ ] Viewer role cannot launch a run (403)
- [ ] Operator role can launch but cannot access Settings (403)

### Phase 2 — Workflow Engine

**Acceptance tests** (in addition to Phase 1):

- [ ] `depends_on`: agent B does not start until agent A posts a `completed` result
- [ ] `condition: "agents.a.status == 'failed'"`: agent runs when A fails, skipped when A succeeds
- [ ] `approval: human`: workflow pauses, UI shows approval gate, approving resumes the agent, rejecting cancels the run
- [ ] Orchestrator agent calls `spawn_agent` MCP tool → new container appears in Run Detail UI
- [ ] Spawn depth limit: orchestrator at depth 5 attempting to spawn returns an error, does not spawn
- [ ] `request_approval` from inside a container pauses execution and resumes after approval
- [ ] Privilege escalation blocked: orchestrator cannot grant spawned agent a tool the orchestrator does not hold

### Phase 3 — Cloud Runtimes

**Acceptance tests** (run against real AWS and Azure accounts in a dedicated test environment):

- [ ] Full Phase 1 + 2 acceptance tests pass with `CASTELLAN_RUNTIME=ecs`
- [ ] Full Phase 1 + 2 acceptance tests pass with `CASTELLAN_RUNTIME=aci`
- [ ] Images pulled from ECR in ECS runs without explicit registry credentials in the container config
- [ ] Images pulled from ACR in ACI runs using managed identity
- [ ] OIDC login with a real provider (Okta or Azure AD) creates a session and maps to correct RBAC role
- [ ] API key created in UI can create a run via `curl`; revoked key returns 401
- [ ] Webhook delivers `run.completed` event to a test endpoint within 5 seconds of run completion
- [ ] Log retention job: logs older than the configured window are purged in the next cleanup cycle

### Phase 4 — Enterprise

**Acceptance tests**:

- [ ] Audit log records: run created, run cancelled, approval granted, approval rejected, API key revoked
- [ ] Budget cap: run exceeding `maxContainers` config is rejected at creation time with a clear error
- [ ] SSO group → role mapping: a user in the `castellan-admins` IdP group gets Admin role on first login

---

## C. Runtime / Operational Gates

These are live checks the running system must satisfy in production.

### Health Endpoints

`GET /health` — returns 200 if all critical dependencies are reachable:
```json
{
  "status": "ok",
  "checks": {
    "postgres": "ok",
    "redis": "ok",
    "runtime": "ok"
  }
}
```

Any failed check returns 503. Load balancers and container orchestrators use this for traffic routing.

`GET /health/ready` — same as above but also checks that the polling agent has checked in within the last 60 seconds.

### Performance Baselines

| Metric | Target | Alert Threshold |
|--------|--------|----------------|
| SSE event delivery latency (agent POST → browser) | < 500ms p99 | > 1s |
| Run creation to first container started | < 5s (Docker), < 30s (ECS/ACI) | 2× target |
| API response time (non-streaming) | < 200ms p95 | > 1s |
| Approval notification delivery (webhook) | < 5s | > 30s |

### Stuck Run Detection

A background job runs every 60 seconds. A run is considered stuck if:
- Status is `running`
- No agent has posted an event in the last `CASTELLAN_STUCK_TIMEOUT_SECONDS` (default: 300)

Stuck runs trigger a `run.stuck` webhook event and appear with a warning indicator in the UI. They are not auto-cancelled — a human or an automated webhook consumer decides.

### Container Cleanup Verification

After any run reaches a terminal state (`completed`, `failed`, `cancelled`), a cleanup job confirms within 60 seconds that no containers tagged with the run ID are still running. If orphaned containers are found, they are stopped and a `warning` log entry is written.

### Concurrency Enforcement

The system must never exceed `CASTELLAN_MAX_CONCURRENT_RUNS` actively running containers simultaneously. This is tested in CI (Phase 1 acceptance test) and verified by a startup assertion on the workflow engine.

---

## D. Agent Output Quality Gates

Agent output quality gates are workflow steps that validate what a previous agent produced before the workflow proceeds. They are implemented as regular agents in the DAG whose sole job is validation.

### Pattern

```yaml
agents:
  - name: implement
    image: myorg/impl-agent:latest

  - name: gate-tests
    image: myorg/test-runner:latest      # runs the test suite, exits 0 on pass
    depends_on: implement
    env:
      TARGET_BRANCH: "{{ agents.implement.output }}"

  - name: gate-lint
    image: myorg/linter:latest           # runs linter, exits 0 on pass
    depends_on: implement

  - name: deploy
    depends_on: [gate-tests, gate-lint]
    condition: "agents.gate-tests.status == 'completed' && agents.gate-lint.status == 'completed'"

  - name: notify-failure
    depends_on: [gate-tests, gate-lint]
    condition: "agents.gate-tests.status == 'failed' || agents.gate-lint.status == 'failed'"
    image: myorg/notifier:latest
```

Gate agents are just containers. They run their validation logic and call `POST /runs/:id/agents/:agentId/result` with `status: completed` or `status: failed`. Castellan does not interpret what they validated — the result is the gate.

### Built-in Gate Shorthands (Phase 2+)

To avoid boilerplate, Castellan will support a `gate` agent type with built-in validators:

```yaml
agents:
  - name: gate-tests
    gate: test-runner          # built-in gate type
    depends_on: implement
    env:
      COMMAND: "npm test"      # command to run inside the implementation container's workspace

  - name: gate-human
    gate: human-review         # shorthand for approval: human
    depends_on: gate-tests
    condition: "agents.gate-tests.status == 'completed'"
```

Built-in gate types for Phase 2:

| Type | Behaviour |
|------|-----------|
| `test-runner` | Runs a shell command; exit 0 = completed, non-zero = failed |
| `human-review` | Alias for `approval: human` |
| `schema-validator` | Validates a URI-referenced artifact against a JSON Schema |

Custom gate types are just container images — the `gate` shorthand is syntactic sugar over the full agent definition.

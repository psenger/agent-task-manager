# Castellan — Roadmap

## How to Read This

Each phase is broken into milestones. A milestone is a coherent, independently testable deliverable — something you can demo or deploy. Milestones within a phase can sometimes run in parallel where noted.

**Placeholders** are marked `[PLACEHOLDER: ...]` where design is not settled enough to commit to specifics. These must be resolved before the milestone starts.

---

## Phase 1 — Foundation

**Goal**: A working single-runtime platform on local Docker. Humans can launch workflows, observe them live, and see history. No MCP tools, no conditions, no approval gates.

---

### M1.1 — Project Scaffold

**Delivers**: A runnable monorepo with correct tooling, no features yet.

- [ ] Monorepo structure: `packages/backend`, `packages/frontend`, `packages/polling-agent`
- [ ] TypeScript `strict: true` across all packages
- [ ] ESLint + Prettier config shared via root `package.json`
- [ ] Vitest for unit and integration tests
- [ ] Drizzle ORM wired to PostgreSQL with migration runner
- [ ] Fastify server boots and responds to `GET /health`
- [ ] Docker Compose: PostgreSQL + Redis + backend (no polling agent yet)
- [ ] CI pipeline: lint → typecheck → test → build (TypeScript); go vet → golangci-lint → go test → docker build (Go)
- [ ] `packages/polling-agent` contains a `go.mod` — Go module, not a pnpm package

**Decisions**:
- Monorepo tool: **pnpm workspaces**. Turborepo's build caching is useful but premature before there is anything meaningful to cache; it can be layered on later if CI times become painful. pnpm workspaces give the same monorepo structure with less setup and better disk efficiency than npm workspaces.
- The monorepo accommodates both pnpm (TypeScript packages) and Go (`packages/polling-agent`). A `go.mod` lives inside `packages/polling-agent`; the root `package.json` manages TypeScript packages only. CI runs two independent pipelines that share the same repository.

**Acceptance**: `docker compose up` → `curl /health` returns `{ "status": "ok" }`.

---

### M1.2 — Database Schema and Migrations

**Delivers**: All Phase 1 tables defined and migrated. Seed script for development.

Tables:
- [ ] `users` (id, email, password_hash, role, created_at)
- [ ] `sessions` (id, user_id, expires_at)
- [ ] `api_keys` (id, user_id, name, key_hash, created_at, revoked_at)
- [ ] `runs` (id, name, status, workflow_yaml, created_by, created_at, updated_at)
- [ ] `agents` (id, run_id, name, image, status, output_uri, started_at, completed_at)
- [ ] `agent_events` (id, agent_id, run_id, level, message, data, created_at)
- [ ] `settings` (key, value) — key-value store for system config

**Placeholders**:
- [PLACEHOLDER: `workflow_yaml` stored as raw YAML string vs parsed JSON. Decide: raw string is simpler and preserves author formatting; JSON enables querying. Recommendation: raw string.]
- [PLACEHOLDER: log retention — `agent_events` rows deleted by a background job. Decide retention default and whether to partition the table for performance at scale.]

**Acceptance**: `drizzle-kit migrate` runs clean on a fresh database. All tables exist with correct constraints.

---

### M1.3 — Authentication

**Delivers**: Local login, JWT session tokens, RBAC middleware.

- [ ] `POST /auth/login` — email + password, returns JWT
- [ ] `POST /auth/logout` — invalidates session
- [ ] `GET /auth/me` — returns current user and role
- [ ] Password hashing with bcrypt (cost factor 12)
- [ ] JWT signed with `CASTELLAN_SECRET`, 24h expiry
- [ ] RBAC middleware: `requireRole('admin' | 'operator' | 'viewer')`
- [ ] First-boot admin creation from `CASTELLAN_ADMIN_EMAIL` + `CASTELLAN_ADMIN_PASSWORD` env vars
- [ ] Frontend: login screen, protected routes, redirect to login on 401

**Placeholders**:
- [PLACEHOLDER: session storage — JWT only (stateless) vs JWT + server-side session table for revocation. Decide: stateless JWT for Phase 1; revocation via session table deferred to Phase 3 with OIDC.]

**Acceptance**: Login with correct credentials returns a token. Protected endpoint with no token returns 401. Viewer cannot POST to `/runs`.

---

### M1.4 — Runtime Driver + DockerDriver

**Delivers**: Castellan can spawn and stop containers via the Docker socket.

- [ ] `RuntimeDriver` interface (see `runtime-driver-spec.md`)
- [ ] `DockerDriver` implementation: `spawn`, `stop`, `status`, `cleanup`
- [ ] Per-run Docker network creation and teardown
- [ ] Registry auth config for private images (`CASTELLAN_REGISTRY_AUTH`)
- [ ] Environment variable injection (all `CASTELLAN_*` vars)
- [ ] Agent bearer token generation (scoped to `runId` + `agentId`, 24h expiry)
- [ ] Driver selected at startup via `CASTELLAN_RUNTIME` env var
- [ ] Integration test: spawn a real container, verify it starts, stop it, verify network cleanup

**Placeholders**:
- [PLACEHOLDER: resource limits in Docker — `--cpus` and `--memory` flags. Decide whether to enforce defaults or leave unlimited in Phase 1.]
- [PLACEHOLDER: image pull policy — always pull vs use local cache if present. Decide: always pull for production safety; configurable for dev speed.]

**Acceptance**: Integration test passes. Spawned container receives all `CASTELLAN_*` env vars. Network removed after cleanup.

---

### M1.5 — Workflow Engine (Basic)

**Delivers**: DAG parsing, sequential and parallel agent execution, run lifecycle. No conditions or approval gates.

- [ ] Parse `.castellan.yml` and build a dependency graph
- [ ] Validate the graph: no cycles, all `depends_on` references exist
- [ ] Spawn agents whose dependencies are satisfied
- [ ] Wait on `depends_on` before spawning downstream agents
- [ ] Handle agent `completed` and `failed` results — advance or halt the DAG
- [ ] Run reaches terminal state when all agents finish
- [ ] Concurrency limit: no more than `CASTELLAN_MAX_CONCURRENT_RUNS` agents running across all runs
- [ ] FIFO queue: runs exceeding concurrency limit wait with status `queued`

**Placeholders**:
- [PLACEHOLDER: what happens when an agent fails and has no `condition`-gated downstream — does the run fail immediately or do independent branches continue? Decide: fail-fast by default; a `continue_on_failure: true` flag on the run is a Phase 2 addition.]

**Acceptance**: Phase 1 acceptance tests B and C from `quality-gates.md`.

---

### M1.6 — Event Bus and Log Streaming

**Delivers**: Agent events flow from container → Redis → SSE → browser in real time.

- [ ] `POST /runs/:id/agents/:agentId/events` — agent token authenticated, writes to Redis Stream
- [ ] `GET /runs/:id/events` — SSE endpoint, fans out from Redis Stream
- [ ] `Last-Event-ID` support for automatic reconnect without log loss
- [ ] `POST /runs/:id/agents/:agentId/result` — agent token authenticated, advances workflow engine
- [ ] `GET /runs/:id/agents/:agentId/status` — returns `{ cancelled: true/false }` for agent polling
- [ ] `DELETE /runs/:id` — cancel: stops all running containers, marks run `cancelled`

**Placeholders**:
- [PLACEHOLDER: Redis Stream max length per run — unbounded vs capped. Decide cap to prevent unbounded memory growth. Recommendation: 10,000 events per run, configurable.]
- [PLACEHOLDER: SSE reconnect window — how long to keep a stream alive with no subscribers before stopping it. Decide: 5 minutes idle timeout.]

**Acceptance**: Browser receives events within 500ms of agent POST. Disconnect and reconnect replays missed events.

---

### M1.7 — Frontend Core

**Delivers**: All Phase 1 UI screens functional.

- [ ] **Dashboard**: active runs (status, agent count, elapsed time), recent runs list, polling agent online/offline indicator
- [ ] **New Run**: text editor for `.castellan.yml` with syntax highlighting, validate button, launch button
- [ ] **Run Detail**: agent list with status badges, live SSE log stream per agent (tabbed or expandable), cancel button
- [ ] **Run History**: paginated list, filterable by status (`running`, `completed`, `failed`, `cancelled`)
- [ ] **Settings (Admin only)**: concurrency limit, log retention days — read/write via `GET|PATCH /settings`
- [ ] Error states: 401 redirects to login, 403 shows permission denied, network error shows reconnecting indicator on SSE

**Placeholders**:
- [PLACEHOLDER: UI component library — build from scratch vs use an existing headless library (Radix, shadcn/ui). Decide before M1.7 starts.]
- [PLACEHOLDER: log stream UI — virtual scrolling required for long-running agents with thousands of log lines. Decide: use `react-virtual` or equivalent; do not render all lines to the DOM.]
- [PLACEHOLDER: `.castellan.yml` editor — plain `<textarea>` vs CodeMirror/Monaco with YAML validation. Decide: Monaco for Phase 1 because it gives inline validation against the schema for free.]

**Acceptance**: Phase 1 manual smoke tests from `quality-gates.md` pass in a browser against a live Docker Compose stack.

---

### M1.8 — Polling Agent

**Delivers**: A standalone Go binary that polls for jobs and triggers the workflow engine.

- [ ] Polls `GET /jobs/next` on a configurable interval (default: 5s)
- [ ] On job received: calls the workflow engine via internal API to begin execution
- [ ] Heartbeat: registers presence with Castellan every 30s (used for online/offline indicator)
- [ ] Runs as a separate process in Docker Compose
- [ ] Handles `SIGTERM` gracefully: stops polling, waits for in-flight runs to complete or times out after 60s

**Decisions**:
- Language: **Go**. The polling agent is a standalone binary with no shared types needed from the TypeScript backend. Go's goroutines, lightweight footprint, single-binary deployment, and idiomatic `SIGTERM` handling make it the natural fit. The Docker/ECS/ACI orchestration ecosystem is also Go-native.
- Registration: **named + API key**, created in the Settings screen. Multiple polling agents can register against one server.
- Poll strategy: **short-poll for Phase 1** (simpler to implement and debug); long-poll deferred to Phase 2 to reduce chattiness.

**Acceptance**: Polling agent starts, appears as online in the UI, receives a job within one poll interval of a run being created.

---

## Phase 2 — Workflow Engine

**Goal**: Full DAG execution — conditions, approval gates, orchestrator agents spawning sub-agents dynamically.

**Depends on**: All Phase 1 milestones complete.

---

### M2.1 — Condition Expressions

**Delivers**: Agents can be conditionally skipped based on prior agent outcomes.

- [ ] `condition` field parsed from workflow config
- [ ] Expression evaluator: supports `==`, `!=`, `&&`, `||` against `agents.<name>.status`
- [ ] Skipped agents are marked `skipped` (not `failed`) — do not halt the run
- [ ] Downstream agents of a skipped agent: skipped unless an alternate path exists

**Placeholders**:
- [PLACEHOLDER: expression language — hand-rolled simple parser vs embed a small expression library (e.g., `expr-eval`, `jexl`). Decide: embed a library to avoid parser edge cases.]

**Acceptance**: Phase 2 condition acceptance tests from `quality-gates.md`.

---

### M2.2 — Human Approval Gates

**Delivers**: A workflow can pause and require human sign-off before proceeding.

- [ ] `approval: human` field in workflow config
- [ ] Run pauses after dependencies resolve, before container is spawned
- [ ] `approval.required` SSE event emitted — UI shows pending gate with agent name and any context
- [ ] `POST /runs/:id/approvals/:agentName` — approve or reject with optional comment
- [ ] Approve: continues to spawn the agent
- [ ] Reject: marks agent `rejected`, run `cancelled`
- [ ] Webhook event `approval.required` fired when gate is reached

**Placeholders**:
- [PLACEHOLDER: approval timeout — should an unreviewed gate auto-reject after N days? Decide: configurable timeout per gate (`approval_timeout_hours`), default none.]

**Acceptance**: Phase 2 approval gate acceptance tests from `quality-gates.md`.

---

### M2.3 — MCP Server

**Delivers**: An embedded MCP server that containers can connect to and call tools.

- [ ] MCP HTTP transport (SSE + POST) embedded in the Fastify backend
- [ ] Agent token authentication on all MCP requests
- [ ] Tool registry: per-agent allowed tools enforced at request time
- [ ] `post_event` tool — auto-granted to all agents, no config needed
- [ ] Tool grant validation: rejected at workflow parse time if escalation attempted

**Placeholders**:
- [PLACEHOLDER: MCP server library — use the official `@modelcontextprotocol/sdk` server implementation vs implement the transport manually. Decide: use the SDK.]
- [PLACEHOLDER: MCP endpoint path — `/mcp` vs `/runs/:id/mcp`. Decide: `/mcp` with auth scoping handled by the agent token, not the URL.]

**Acceptance**: A container can connect to the MCP server, list tools, and call `post_event`. An agent without `spawn_agent` in its grant gets a 403 when calling it.

---

### M2.4 — `spawn_agent` Tool

**Delivers**: Orchestrator agents can launch new containers at runtime.

- [ ] `spawn_agent` MCP tool implementation (see `mcp-tool-spec.md`)
- [ ] `POST /runs/:id/agents` internal endpoint wired to runtime driver
- [ ] Dynamically spawned agents appear in Run Detail UI alongside static ones
- [ ] `maxSpawnDepth` enforcement (default: 5)
- [ ] `waitForCompletion: true` path: MCP call blocks until spawned agent posts result
- [ ] Spawned agents inherit run network isolation

**Placeholders**:
- [PLACEHOLDER: `waitForCompletion` timeout — how long can a blocking spawn wait? Decide: inherits the run's overall timeout; no separate per-spawn timeout in Phase 2.]

**Acceptance**: Phase 2 orchestrator acceptance tests from `quality-gates.md`.

---

### M2.5 — `request_approval` Tool

**Delivers**: A running container can pause itself and request human review.

- [ ] `request_approval` MCP tool implementation (see `mcp-tool-spec.md`)
- [ ] Blocks the MCP call until a human approves or rejects via UI
- [ ] Approval creates an `approval.required` SSE event and webhook
- [ ] Reject path: MCP call returns `{ decision: "reject" }` — agent is expected to post a `failed` result

**Acceptance**: Agent calls `request_approval`, UI shows gate, approving unblocks the MCP call.

---

### M2.6 — Frontend Phase 2

**Delivers**: UI updates for approval gates, dynamic agents, and DAG visualisation.

- [ ] Run Detail: approval gate UI (pending/approved/rejected badge, approve/reject buttons with comment)
- [ ] Run Detail: dynamically spawned agents appear as they are created (SSE-driven)
- [ ] DAG visualisation: static graph of the workflow with live status badges per node

**Placeholders**:
- [PLACEHOLDER: DAG visualisation library — `react-flow`, `d3-dag`, or `elkjs`. Decide before M2.6 starts. Recommendation: `react-flow` for ease of integration with React.]

---

## Phase 3 — Cloud Runtimes

**Goal**: Deploy Castellan to AWS or Azure. Runs execute on ECS or ACI.

**Depends on**: Phase 2 complete.

---

### M3.1 — ECSDriver

**Delivers**: `CASTELLAN_RUNTIME=ecs` works end-to-end.

- [ ] `ECSDriver` implementing `RuntimeDriver` interface
- [ ] `spawn`: calls `ecs:RunTask` with image override, env var injection, `awsvpc` network config
- [ ] `stop`: calls `ecs:StopTask`
- [ ] `status`: calls `ecs:DescribeTasks`
- [ ] `cleanup`: stops all tasks tagged `castellan-run-id={runId}`
- [ ] Integration test against real AWS account (nightly CI, not per-PR)

**Placeholders**:
- [PLACEHOLDER: ECS task definition management — one base task definition that Castellan overrides at spawn time (image, env, CPU, memory) vs Castellan creates a new task definition revision per spawn. Decide: override base definition — simpler, no task definition sprawl.]
- [PLACEHOLDER: Fargate vs EC2 launch type — Fargate has no persistent filesystem for git worktrees if needed. Decide: EC2 launch type for Phase 3 to avoid filesystem constraints; Fargate support deferred.]
- [PLACEHOLDER: VPC and subnet selection — static config vs Castellan queries AWS for available subnets. Decide: static config via env vars for Phase 3.]

**Acceptance**: Phase 3 ECS acceptance tests from `quality-gates.md`.

---

### M3.2 — ACIDriver

**Delivers**: `CASTELLAN_RUNTIME=aci` works end-to-end.

- [ ] `ACIDriver` implementing `RuntimeDriver` interface
- [ ] `spawn`: creates ACI container group with image, env vars, managed identity
- [ ] `stop`: deletes or stops the container group
- [ ] `status`: queries container group state
- [ ] `cleanup`: deletes all container groups tagged `castellan-run-id={runId}`
- [ ] Integration test against real Azure account (nightly CI)

**Placeholders**:
- [PLACEHOLDER: ACI networking — VNet integration required for containers to call back to Castellan without public internet exposure. Decide: VNet integration is required, document the setup. Public internet fallback is a security risk.]
- [PLACEHOLDER: managed identity vs service principal for ACR pull. Decide: managed identity preferred; service principal as fallback for environments where managed identity is unavailable.]

**Acceptance**: Phase 3 ACI acceptance tests from `quality-gates.md`.

---

### M3.3 — OIDC Authentication

**Delivers**: Users log in via an external identity provider.

- [ ] Admin configures OIDC provider in Settings (issuer URL, client ID, client secret)
- [ ] `GET /auth/oidc/login` — redirect to provider
- [ ] `GET /auth/oidc/callback` — exchange code, create session, redirect to UI
- [ ] Email-to-role mapping: admin configures which emails/domains map to which role
- [ ] Local login remains available as fallback if no OIDC provider is configured
- [ ] Tested against: Okta, Azure AD, Google Workspace (at minimum)

**Placeholders**:
- [PLACEHOLDER: OIDC library — `openid-client` vs `passport-openidconnect`. Decide: `openid-client` — more actively maintained.]
- [PLACEHOLDER: group-to-role mapping — map IdP groups to Castellan roles vs map individual emails. Decide: email/domain mapping in Phase 3; group mapping in Phase 4.]

---

### M3.4 — API Keys and Webhooks

**Delivers**: CI pipelines can trigger runs without human login. Webhook notifications on run events.

- [ ] `POST /api-keys` — creates key, returns raw value once
- [ ] `DELETE /api-keys/:id` — revokes key
- [ ] API key authentication on all API endpoints
- [ ] Webhook endpoint config in Settings (URL, event filter)
- [ ] Outbound webhook delivery with 3 retries + exponential backoff
- [ ] Frontend: API Keys screen (create, list, revoke)
- [ ] Frontend: Webhook config in Settings

**Placeholders**:
- [PLACEHOLDER: webhook delivery failure alerting — if all retries fail, how does the admin know? Decide: write a `warning` system event visible in the admin dashboard.]

---

### M3.5 — Log Retention and Cleanup

**Delivers**: `agent_events` rows are purged on a schedule. Orphaned containers are detected and stopped.

- [ ] Background job runs every hour
- [ ] Deletes `agent_events` rows older than `log_retention_days` (default: 30)
- [ ] Detects runs stuck in `running` state with no recent events — fires `run.stuck` webhook
- [ ] Detects orphaned containers (running containers with no matching active run) — stops them, logs warning
- [ ] Log retention setting editable in admin Settings screen

**Acceptance**: Phase 3 log retention acceptance test from `quality-gates.md`.

---

## Phase 4 — Enterprise

**Goal**: Multi-team usage, audit visibility, cost controls.

**Depends on**: Phase 3 complete.

**Note**: Phase 4 milestones are defined at lower resolution — detail will be added as Phase 3 nears completion.

---

### M4.1 — Audit Log

- [ ] Immutable audit log table: who did what and when
- [ ] Events: run created, run cancelled, approval granted/rejected, API key created/revoked, user role changed, settings changed
- [ ] Audit log viewer in Admin UI (filterable, paginated)

**Placeholders**:
- [PLACEHOLDER: audit log retention — separate from event log retention? Decide: yes, audit log is never auto-purged; manual export and clear only.]

---

### M4.2 — Budget Caps and Rate Limiting

- [ ] Per-user and per-run limits: max concurrent containers, max wall-clock time
- [ ] Run creation rejected at API level if limits exceeded (clear error message)
- [ ] Rate limiting on `POST /runs` per user (configurable, default: 10 runs/hour)

**Placeholders**:
- [PLACEHOLDER: budget cap enforcement — soft limit (warn + continue) vs hard limit (reject). Decide: hard limit by default, configurable per role.]

---

### M4.3 — Project-Scoped RBAC

- [ ] Projects group related runs and templates
- [ ] Per-project roles override global role
- [ ] Admin can assign a user as Operator on one project and Viewer on another

**Placeholders**:
- [PLACEHOLDER: project model — is a project a folder of runs, a separate OIDC scope, or a billing boundary? Fully resolve before starting M4.3.]

---

### M4.4 — Full Tenant Isolation (Optional)

- [ ] Separate ECS cluster or Azure resource group per organisation
- [ ] Separate PostgreSQL schema or database per organisation

**Placeholders**:
- [PLACEHOLDER: this milestone is only needed for regulated industries (healthcare, finance) or enterprise customers who contractually require it. Do not build until there is a concrete customer requirement.]

---

### M4.5 — Helm Chart / Kubernetes

- [ ] Helm chart for deploying Castellan on Kubernetes
- [ ] A `KubernetesDriver` implementing `RuntimeDriver` using the Kubernetes Jobs API

**Placeholders**:
- [PLACEHOLDER: Kubernetes Jobs vs Pods for agent execution. Decide before starting M4.5.]
- [PLACEHOLDER: this milestone is blocked until there is confirmed demand. Docker Compose and ECS/ACI cover the known deployment targets.]

---

## Milestone Dependency Summary

```
M1.1 → M1.2 → M1.3
              M1.4
              M1.5 → M1.6 → M1.7 → M1.8
                                        ↓
                              M2.1 → M2.2
                              M2.3 → M2.4 → M2.5
                              M2.6
                                        ↓
                              M3.1
                              M3.2
                              M3.3
                              M3.4
                              M3.5
                                        ↓
                              M4.1 → M4.2 → M4.3
                              M4.4 (independent, conditional)
                              M4.5 (independent, conditional)
```

Within Phase 1: M1.3, M1.4, and M1.5 can proceed in parallel after M1.2. M1.6 requires M1.4 + M1.5. M1.7 requires M1.6. M1.8 requires M1.7.

Within Phase 2: M2.1 and M2.3 can proceed in parallel. M2.4 requires M2.3. M2.5 requires M2.4. M2.2 requires M2.1. M2.6 can start after M2.2 and M2.4 are done.

Within Phase 3: M3.1, M3.2, M3.3, M3.4, and M3.5 can proceed in parallel.

---

## Explicitly Deferred (No Milestone Assigned)

- Auto-merge of agent branches
- Hosted SaaS offering
- Multi-runtime dispatch from a single Castellan instance
- AI-driven task decomposition
- Postgres → SQLite migration path (not planned)

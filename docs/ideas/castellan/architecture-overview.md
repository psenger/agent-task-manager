# Castellan — Architecture Overview

## What It Is

Castellan is a self-hosted container orchestration platform with a workflow engine. It lets humans and LLM agents launch containerized agent workloads, wire them into DAG-based workflows, and observe their execution in real time. It is runtime-agnostic: one deployment targets one runtime (local Docker, AWS ECS, or Azure ACI), configured at startup.

Castellan does not dictate what runs inside containers. The execution engine (Claude Code, a Python script, a custom binary) is the workflow designer's concern.

---

## Components

### Backend
- **Runtime**: Node.js + TypeScript + Fastify
- **ORM**: Drizzle
- **Database**: PostgreSQL — workflow state, run records, user data, approval gates
- **Event bus**: Redis Streams — agent event forwarding, log streaming
- **MCP Server**: embedded, exposes tools to containers (`spawn_agent`, `request_approval`)

### Frontend
- React + Vite, served as static files from the backend process

### Runtime Drivers
Pluggable. One driver is active per deployment, selected via config. All drivers implement the same `RuntimeDriver` interface.

| Driver | Target |
|--------|--------|
| `DockerDriver` | Local Docker daemon via socket mount |
| `ECSDriver` | AWS ECS (EC2 or Fargate launch type) |
| `ACIDriver` | Azure Container Instances |

### Polling Agent
A lightweight Go binary deployed on the execution host. It polls `GET /jobs/next`, receives a job, and instructs Castellan to spawn containers via the backend API. In Docker mode, this runs on the same host as the Docker daemon. Go was chosen over Node.js because the polling agent is a standalone process with no shared types needed from the TypeScript backend; Go's goroutines, single-binary deployment, low memory footprint, and idiomatic signal handling are a natural fit for a long-running polling process.

---

## Data Flow

```
Human / CI
    │
    ▼
  Frontend ──────────────────────────────────────────────┐
    │                                                     │
    ▼                                                     │
  Backend (Fastify)                                       │ SSE (log stream)
    │                                                     │
    ├── PostgreSQL (run state, users, workflow config)    │
    │                                                     │
    ├── Redis Streams (event bus) ───────────────────────►│
    │                                                     │
    └── Runtime Driver
              │
              ▼
        Container (agent)
              │
              ├── POST /runs/:id/agents/:agentId/events  (events → Redis → SSE)
              ├── POST /runs/:id/agents/:agentId/result  (completion)
              └── MCP call: spawn_agent                  (orchestrator spawns sub-agent)
```

---

## Workflow Execution Model

A workflow is a DAG of agents defined in a `.castellan.yml` file. Castellan's workflow engine:

1. Resolves the DAG at run start
2. Spawns agents whose dependencies are satisfied
3. Waits on `depends_on` gates before proceeding
4. Pauses on `approval: human` gates until a human approves via the UI or API
5. Evaluates inline `condition` expressions to choose branches
6. Marks the run complete when all terminal agents finish

Agents that can orchestrate sub-agents are identical to regular agents — they are granted the `spawn_agent` MCP tool by Castellan at launch time. Privilege is enforced server-side, not inside the container.

---

## Inter-Agent Communication

- **Events**: agents POST structured events to Castellan → Redis Streams → SSE to UI
- **Artifacts**: agents write to any storage (S3, Azure Blob, a database, a volume) and pass URI references via workflow config templating. Castellan does not own or interpret artifact content.
- **Completion**: agents POST a result payload to Castellan when done. The payload includes status, output URI (optional), and a summary.

---

## Container Isolation

Each run gets its own Docker network (or ECS task network). Containers in different runs cannot communicate. Castellan enforces run-scoped access: every container is issued a short-lived bearer token scoped to its run ID and agent ID. The MCP server and event endpoints reject tokens that don't match.

---

## Authentication and Authorization

- **OIDC-first** with local username/password fallback
- **RBAC**: three flat global roles

| Role | Capabilities |
|------|-------------|
| Admin | Manage users, OIDC config, system settings, all runs |
| Operator | Create and launch runs, manage templates |
| Viewer | View runs and logs only |

- **API Keys**: first-class, created in the UI, used by CI pipelines
- **Webhooks**: outbound HTTP notifications on run events (`started`, `completed`, `failed`, `cancelled`)

---

## Key Design Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Runtime abstraction | One driver per deployment | Avoids cross-cloud routing complexity |
| Event bus | Redis Streams | Durable, ordered, replayable; available managed on AWS and Azure |
| Database | PostgreSQL | Write concurrency required at multi-user cloud scale; SQLite too constrained |
| Artifact storage | URI references, format-agnostic | Castellan is not a storage system; workflow designers own the contract |
| Orchestrator privilege | MCP tool injection at launch | Uniform execution model; privilege enforced server-side |
| Container isolation | Network isolation per run | Sufficient for v1; full tenant isolation deferred |
| Deployment | Docker Compose locally, ECS/ACI in cloud | Self-hosted only; no SaaS offering |

---

## Deferred

- Auto-merge of agent branches
- Project-scoped RBAC (flat global roles in v1)
- Helm chart / Kubernetes support
- Multi-runtime dispatch from a single Castellan instance
- Full tenant isolation (separate clusters per org)
- Intelligent task decomposition (orchestration is config-driven, not AI-driven)

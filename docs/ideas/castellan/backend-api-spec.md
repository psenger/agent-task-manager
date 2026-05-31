# Castellan — Backend API Specification

## Authentication

All endpoints require a bearer token unless noted otherwise.

```
Authorization: Bearer <token>
```

Token sources:
- Session token (issued on login, OIDC or local)
- API key (created in UI, for CI pipelines)
- Agent token (issued by Castellan at container launch, scoped to `runId` + `agentId`)

Agent tokens can only call agent-scoped endpoints (`/runs/:id/agents/:agentId/*` and MCP endpoints). They cannot create runs, manage users, or access other runs.

---

## Runs

### Create a run

```
POST /runs
```

Body: `.castellan.yml` content as JSON or raw YAML (`Content-Type: application/yaml`).

Response:
```json
{
  "id": "run_abc123",
  "name": "Refactor auth module",
  "status": "queued",
  "createdAt": "2026-05-06T10:00:00Z"
}
```

### List runs

```
GET /runs?status=running&limit=20&offset=0
```

Filterable by `status`, `createdBy`. Paginated.

### Get run

```
GET /runs/:id
```

Returns run metadata, agent list with statuses, approval gate states.

### Cancel run

```
DELETE /runs/:id
```

Stops all running containers for the run. Marks run as `cancelled`.

### Stream run events (SSE)

```
GET /runs/:id/events
Accept: text/event-stream
```

Server-Sent Events stream. Each event:
```
event: agent.log
data: {"agentId":"analyze","timestamp":"...","level":"info","message":"..."}

event: agent.status
data: {"agentId":"analyze","status":"completed","outputUri":"s3://..."}

event: run.status
data: {"status":"completed"}

event: approval.required
data: {"agentName":"deploy","message":"Ready to deploy to production"}
```

Client reconnects automatically using `Last-Event-ID`.

---

## Approval Gates

### Approve a gate

```
POST /runs/:id/approvals/:agentName
```

Body:
```json
{ "decision": "approve" | "reject", "comment": "optional" }
```

Requires Admin or Operator role.

---

## Agent Callbacks (agent token required)

These endpoints are called by containers during execution.

### Post an event

```
POST /runs/:id/agents/:agentId/events
```

Body:
```json
{
  "timestamp": "2026-05-06T10:01:00Z",
  "level": "info" | "warn" | "error" | "debug",
  "message": "string",
  "data": {}   // optional arbitrary JSON
}
```

Events are written to Redis Streams and fanned out to all SSE subscribers for the run.

### Post completion result

```
POST /runs/:id/agents/:agentId/result
```

Body:
```json
{
  "status": "completed" | "failed",
  "outputUri": "s3://bucket/run-abc123/analyze/output.zip",  // optional
  "summary": "string",   // optional, shown in UI
  "error": "string"      // required if status == "failed"
}
```

Castellan uses this to advance the workflow DAG.

### Check for cancellation

```
GET /runs/:id/agents/:agentId/status
```

Response:
```json
{ "cancelled": false }
```

Agents poll this every few seconds. If `cancelled: true`, the agent should terminate cleanly.

---

## Spawning Sub-Agents (orchestrator agents only)

Orchestrators use the MCP server (`spawn_agent` tool) rather than calling this directly, but the MCP tool calls this endpoint internally.

```
POST /runs/:id/agents
```

Body:
```json
{
  "name": "sub-agent-1",
  "image": "myorg/worker:latest",
  "env": { "TASK": "do something" },
  "tools": [],
  "resources": { "cpu": "0.5", "memory": "1g" }
}
```

Response:
```json
{
  "agentId": "agent_xyz789",
  "status": "pending"
}
```

---

## Jobs (polling agent)

### Get next queued job

```
GET /jobs/next
```

Called by the polling agent. Returns the oldest queued run if one is available and concurrency limit is not reached.

Response (job available):
```json
{
  "runId": "run_abc123",
  "workflow": { /* parsed .castellan.yml */ }
}
```

Response (no job):
```
204 No Content
```

---

## Users and API Keys

### List users

```
GET /users
```

Admin only.

### Create API key

```
POST /api-keys
```

Body: `{ "name": "ci-pipeline" }`

Response includes the raw key value once — not stored, not retrievable.

### Revoke API key

```
DELETE /api-keys/:id
```

---

## System Settings (Admin only)

### Get settings

```
GET /settings
```

### Update settings

```
PATCH /settings
```

Fields: `oidcConfig`, `logRetentionDays`, `maxConcurrentRuns`, `webhooks`.

---

## Webhooks

Outbound HTTP POST to configured endpoints on run events.

Payload:
```json
{
  "event": "run.completed",
  "runId": "run_abc123",
  "runName": "Refactor auth module",
  "status": "completed",
  "timestamp": "2026-05-06T10:15:00Z",
  "triggeredBy": "user@example.com"
}
```

Events: `run.started`, `run.completed`, `run.failed`, `run.cancelled`, `agent.started`, `agent.completed`, `agent.failed`, `approval.required`.

Delivery: at-least-once, with 3 retries on non-2xx response (exponential backoff).

# Castellan — MCP Tool Specification

## Overview

Castellan runs an embedded MCP (Model Context Protocol) server. When a container is launched, Castellan injects the MCP server URL and an agent-scoped bearer token as environment variables. The container's LLM agent connects to the MCP server using these credentials.

Castellan enforces which tools each agent can access. An agent granted `spawn_agent` in its workflow config can call it; one that is not granted it receives a 403 on that tool.

---

## MCP Server Endpoint

Injected into every container as `CASTELLAN_MCP_URL`. Uses the standard MCP HTTP transport (SSE for server-to-client, POST for client-to-server).

Authentication: `Authorization: Bearer $CASTELLAN_AGENT_TOKEN`

---

## Available Tools

### `spawn_agent`

Launches a new container attached to the current run. The spawned agent appears in the UI alongside statically defined agents.

**Requires**: `spawn_agent` in the agent's `tools` config.

**Input schema**:
```json
{
  "name": "string",        // unique name for this agent within the run
  "image": "string",       // fully qualified container image URI
  "env": {                 // environment variables to inject
    "KEY": "value"
  },
  "tools": ["string"],     // MCP tools to grant the spawned agent (subset of caller's tools)
  "resources": {           // optional resource limits
    "cpu": "string",
    "memory": "string"
  },
  "waitForCompletion": false  // if true, blocks until the spawned agent posts its result
}
```

**Output**:
```json
{
  "agentId": "string",
  "status": "pending" | "running",
  "outputUri": "string | null"   // only present if waitForCompletion: true and agent finished
}
```

**Notes**:
- A spawned agent can itself spawn sub-agents if granted `spawn_agent`
- Spawn depth is configurable in system settings (`maxSpawnDepth`, default: 5)
- Spawned agents are subject to the same run concurrency limit as statically defined agents

---

### `request_approval`

Pauses the current agent's execution and creates an approval gate that a human must resolve via the UI before the agent continues.

**Requires**: `request_approval` in the agent's `tools` config.

**Input schema**:
```json
{
  "message": "string",     // displayed to the human reviewer in the UI
  "data": {}               // optional JSON payload shown alongside the message
}
```

**Output** (blocks until a human responds):
```json
{
  "decision": "approve" | "reject",
  "comment": "string | null"
}
```

If `decision` is `reject`, the agent should treat this as a terminal signal and post a `failed` result.

---

### `post_event`

Posts a structured log event visible in the run's real-time log stream in the UI. Equivalent to `POST /runs/:id/agents/:agentId/events` but available as an MCP tool for agents that prefer the tool interface over direct HTTP.

**Requires**: granted to all agents automatically (no config needed).

**Input schema**:
```json
{
  "level": "info" | "warn" | "error" | "debug",
  "message": "string",
  "data": {}   // optional
}
```

**Output**: `{ "ok": true }`

---

## Tool Grant Rules

- Tools are granted in the workflow config under each agent's `tools` field
- An orchestrator agent can only grant spawned agents tools it itself holds
- `post_event` is always available and cannot be removed
- Castellan validates the `tools` list at workflow parse time and rejects configs that escalate privilege

---

## Connecting to the MCP Server

The container is responsible for configuring its LLM runtime (e.g., Claude Code's `.claude/settings.json`) to connect to `CASTELLAN_MCP_URL` with `CASTELLAN_AGENT_TOKEN`. For Claude Code containers, this can be done via an entrypoint script:

```bash
#!/bin/sh
mkdir -p /root/.claude
cat > /root/.claude/settings.json <<EOF
{
  "mcpServers": {
    "castellan": {
      "url": "${CASTELLAN_MCP_URL}",
      "headers": {
        "Authorization": "Bearer ${CASTELLAN_AGENT_TOKEN}"
      }
    }
  }
}
EOF
exec claude ...
```

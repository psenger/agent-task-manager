# Castellan — Workflow Config Schema

## Overview

A `.castellan.yml` file is the canonical definition of a workflow. The UI loads and saves this file — it is a visual editor, not the source of truth. The file can be committed to a repository alongside the code it operates on.

---

## Full Schema

```yaml
name: string                      # human-readable workflow name
description: string               # optional

agents:
  - name: string                  # unique within this workflow
    image: string                 # fully qualified container image URI
    
    # dependency and flow control
    depends_on: string | string[] # agent name(s) that must complete before this one starts
    condition: string             # expression; agent skipped if false (see Conditions)
    approval: human               # pause and wait for human approval before starting
    
    # execution config
    env:                          # environment variables passed to the container
      KEY: value
      OTHER_KEY: "{{ agents.previous-agent.output }}"   # template from prior agent output
    
    tools:                        # MCP tools granted to this container
      - spawn_agent               # allows this agent to spawn sub-agents
      - request_approval          # allows this agent to pause and request human review
    
    # resource limits (optional, driver-dependent)
    resources:
      cpu: "1.0"
      memory: "2g"
    
    # notifications
    notify:
      on: [started, completed, failed]   # subset of global webhook events for this agent

# run-level settings
concurrency: 3                    # max simultaneous agents within this workflow (default: 3)

notifications:
  webhooks:
    - url: https://hooks.slack.com/...
      on: [started, completed, failed, cancelled]
```

---

## Conditions

Conditions are inline expressions evaluated by Castellan's workflow engine before an agent starts. An agent whose condition evaluates to false is skipped (marked `skipped`, not `failed`).

### Syntax

```
agents.<name>.status == "completed"
agents.<name>.status == "failed"
agents.<name>.status != "skipped"
```

### Examples

Run `deploy` only if `test` succeeded:
```yaml
- name: deploy
  depends_on: test
  condition: "agents.test.status == 'completed'"
```

Run `rollback` only if `deploy` failed:
```yaml
- name: rollback
  depends_on: deploy
  condition: "agents.deploy.status == 'failed'"
```

Multiple conditions (all must be true):
```yaml
condition: "agents.test.status == 'completed' && agents.lint.status == 'completed'"
```

---

## Template Variables

Agent `env` values and certain string fields support `{{ }}` template syntax, evaluated at the moment the agent is about to start.

| Variable | Value |
|----------|-------|
| `{{ run.id }}` | The Castellan run ID |
| `{{ run.name }}` | The workflow name |
| `{{ agents.<name>.status }}` | Status of a completed agent |
| `{{ agents.<name>.output }}` | Output URI from a completed agent (if set) |

---

## Human Approval Gates

```yaml
- name: deploy-to-prod
  depends_on: integration-tests
  approval: human
  image: myorg/deploy-agent:latest
```

When `approval: human` is set, Castellan pauses the workflow after `depends_on` resolves and before the container is spawned. A notification is sent (if webhooks are configured). An Admin or Operator must approve or reject via the UI or `POST /runs/:id/approvals/:agentName`.

Rejecting an approval gate marks the agent as `rejected` and the workflow as `cancelled`.

---

## Orchestrator Agents

An agent with `spawn_agent` in its `tools` list can call the Castellan MCP server to launch additional agents at runtime. Those dynamically spawned agents are attached to the same run and appear in the UI alongside statically defined agents.

```yaml
- name: orchestrator
  image: myorg/orchestrator-agent:latest
  tools:
    - spawn_agent
    - request_approval
```

Dynamically spawned agents do not appear in the static config — they are created at runtime by the agent itself and recorded by Castellan.

---

## Complete Example

```yaml
name: "Refactor and verify auth module"

agents:
  - name: analyze
    image: myorg/analyst-agent:latest
    env:
      TARGET_PATH: src/auth

  - name: write-tests
    image: myorg/test-writer:latest
    depends_on: analyze
    env:
      ANALYSIS_URI: "{{ agents.analyze.output }}"

  - name: implement
    image: myorg/impl-agent:latest
    depends_on: analyze
    approval: human
    env:
      ANALYSIS_URI: "{{ agents.analyze.output }}"

  - name: run-tests
    image: myorg/test-runner:latest
    depends_on: [write-tests, implement]

  - name: deploy
    image: myorg/deploy-agent:latest
    depends_on: run-tests
    condition: "agents.run-tests.status == 'completed'"
    approval: human

  - name: notify-failure
    image: myorg/notifier:latest
    depends_on: run-tests
    condition: "agents.run-tests.status == 'failed'"

concurrency: 3

notifications:
  webhooks:
    - url: https://hooks.slack.com/services/xxx
      on: [completed, failed, cancelled]
```

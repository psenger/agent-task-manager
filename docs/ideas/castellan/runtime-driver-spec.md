# Castellan — Runtime Driver Specification

## Purpose

A runtime driver is the only component in Castellan that knows how to spawn and manage containers. All other components call the driver interface. One driver is active per deployment, selected via the `CASTELLAN_RUNTIME` environment variable.

---

## Driver Interface

```typescript
interface RuntimeDriver {
  spawn(config: ContainerConfig): Promise<ContainerHandle>
  stop(containerId: string, runId: string): Promise<void>
  status(containerId: string): Promise<ContainerStatus>
  cleanup(runId: string): Promise<void>
}

interface ContainerConfig {
  image: string                          // fully qualified image URI
  env: Record<string, string>            // environment variables injected at launch
  runId: string                          // used to scope network and token
  agentId: string                        // unique within the run
  resourceLimits?: {
    cpu?: string                         // e.g. "1.0", "0.5"
    memory?: string                      // e.g. "2g", "512m"
  }
  network?: string                       // runtime-specific network identifier
}

interface ContainerHandle {
  containerId: string                    // runtime-native ID
  networkAddress?: string                // assigned IP or DNS name, if available
}

type ContainerStatus = 'pending' | 'running' | 'completed' | 'failed' | 'stopped'
```

---

## Environment Variables Injected by Castellan

Every container launched by Castellan receives these variables regardless of driver:

| Variable | Description |
|----------|-------------|
| `CASTELLAN_API_URL` | Base URL of the Castellan backend |
| `CASTELLAN_RUN_ID` | Run ID scoping this container |
| `CASTELLAN_AGENT_ID` | Agent ID for this container |
| `CASTELLAN_AGENT_TOKEN` | Short-lived bearer token for API authentication |
| `CASTELLAN_MCP_URL` | MCP server endpoint for tool access |

---

## Drivers

### DockerDriver

Connects to the host Docker daemon via the Unix socket (`/var/run/docker.sock`). The Castellan backend container must have the socket bind-mounted.

**Behavior**:
- Creates a dedicated Docker network per run on first spawn: `castellan-run-{runId}`
- Pulls images from the configured registry (Docker Hub, ECR, ACR) using credentials from `CASTELLAN_REGISTRY_AUTH`
- Launches containers connected to the run network
- `cleanup()` removes the run network and any containers still attached

**Config**:
```env
CASTELLAN_RUNTIME=docker
CASTELLAN_REGISTRY_AUTH={"username":"...","password":"..."}   # optional, for private registries
```

### ECSDriver

Uses the AWS SDK to call `ecs:RunTask`. The Castellan backend's ECS task execution role must have `ecs:RunTask` and `ecs:DescribeTasks` permissions.

**Behavior**:
- Spawns containers as ECS tasks on the configured cluster
- Uses `awsvpc` network mode; subnets and security groups are configured per deployment
- Images pulled from ECR using the task execution role (no separate auth config needed)
- `cleanup()` calls `ecs:StopTask` on any running tasks for the run

**Config**:
```env
CASTELLAN_RUNTIME=ecs
CASTELLAN_ECS_CLUSTER=arn:aws:ecs:us-east-1:123456789:cluster/castellan
CASTELLAN_ECS_SUBNETS=subnet-abc123,subnet-def456
CASTELLAN_ECS_SECURITY_GROUPS=sg-abc123
CASTELLAN_ECS_TASK_DEFINITION=castellan-agent   # base task definition, image is overridden at spawn
AWS_REGION=us-east-1
```

### ACIDriver

Uses the Azure SDK to create Azure Container Instances via the `ContainerGroups` API.

**Behavior**:
- Creates one container group per agent in the run's resource group
- Images pulled from ACR using a managed identity attached to the Castellan backend
- `cleanup()` deletes container groups tagged with `castellan-run-id={runId}`

**Config**:
```env
CASTELLAN_RUNTIME=aci
CASTELLAN_ACI_SUBSCRIPTION_ID=...
CASTELLAN_ACI_RESOURCE_GROUP=castellan-agents
CASTELLAN_ACI_LOCATION=eastus
AZURE_CLIENT_ID=...       # managed identity or service principal
AZURE_CLIENT_SECRET=...
AZURE_TENANT_ID=...
```

---

## Adding a New Driver

1. Implement the `RuntimeDriver` interface
2. Export it as a named class from `src/drivers/{name}.ts`
3. Register it in `src/drivers/index.ts` under the new `CASTELLAN_RUNTIME` value
4. Add its config variables to the deployment guide

No other files need to change.

---

## Image URI Conventions

Drivers accept any fully qualified image URI. The workflow config specifies the image; Castellan passes it through without transformation.

| Runtime | Example URI |
|---------|-------------|
| Docker Hub | `nginx:latest` |
| AWS ECR | `123456789.dkr.ecr.us-east-1.amazonaws.com/my-agent:v1` |
| Azure ACR | `myregistry.azurecr.io/my-agent:v1` |
| Private registry | `registry.internal/my-agent:v1` |

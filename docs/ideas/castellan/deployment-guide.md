# Castellan — Deployment Guide

## Local (Docker Compose)

Minimum viable local setup. All services run on a single machine.

### Prerequisites

- Docker and Docker Compose installed
- Docker socket accessible at `/var/run/docker.sock`

### `docker-compose.yml`

```yaml
version: "3.9"

services:
  postgres:
    image: postgres:16
    environment:
      POSTGRES_DB: castellan
      POSTGRES_USER: castellan
      POSTGRES_PASSWORD: changeme
    volumes:
      - postgres-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD", "pg_isready", "-U", "castellan"]
      interval: 5s
      retries: 5

  redis:
    image: redis:7-alpine
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 5s
      retries: 5

  backend:
    image: castellan/backend:latest
    depends_on:
      postgres:
        condition: service_healthy
      redis:
        condition: service_healthy
    environment:
      DATABASE_URL: postgres://castellan:changeme@postgres:5432/castellan
      REDIS_URL: redis://redis:6379
      CASTELLAN_RUNTIME: docker
      CASTELLAN_SECRET: changeme-replace-in-production
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock  # required for DockerDriver
    ports:
      - "3000:3000"

  polling-agent:
    image: castellan/polling-agent:latest
    depends_on:
      - backend
    environment:
      CASTELLAN_API_URL: http://backend:3000
      CASTELLAN_AGENT_KEY: your-api-key-here

volumes:
  postgres-data:
```

### First Run

```bash
docker compose up -d
# visit http://localhost:3000
# default admin credentials set on first boot via CASTELLAN_ADMIN_EMAIL / CASTELLAN_ADMIN_PASSWORD env vars
```

---

## AWS (ECS + ECR + RDS + ElastiCache)

### Architecture

```
ALB → ECS Service (Castellan backend) → RDS PostgreSQL
                                      → ElastiCache Redis
                                      → ECS (spawned agent tasks)
                                      → ECR (agent images)
```

### Prerequisites

- AWS account with permissions for ECS, ECR, RDS, ElastiCache, IAM, VPC
- Images pushed to ECR: `castellan/backend`, `castellan/polling-agent`

### Key IAM Permissions

The Castellan backend task execution role requires:

```json
{
  "Effect": "Allow",
  "Action": [
    "ecs:RunTask",
    "ecs:StopTask",
    "ecs:DescribeTasks",
    "iam:PassRole"
  ],
  "Resource": "*"
}
```

Plus `ecr:GetAuthorizationToken`, `ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer` for image pulls.

### Environment Variables (backend task definition)

```env
CASTELLAN_RUNTIME=ecs
CASTELLAN_ECS_CLUSTER=arn:aws:ecs:us-east-1:123456789:cluster/castellan
CASTELLAN_ECS_SUBNETS=subnet-abc123,subnet-def456
CASTELLAN_ECS_SECURITY_GROUPS=sg-abc123
CASTELLAN_ECS_TASK_DEFINITION=castellan-agent
DATABASE_URL=postgres://castellan:password@rds-endpoint:5432/castellan
REDIS_URL=redis://elasticache-endpoint:6379
CASTELLAN_SECRET=<strong-random-value>
AWS_REGION=us-east-1
```

### Agent Task Definition

Create a base ECS task definition named `castellan-agent`. Castellan overrides the `image` field at spawn time. The task definition sets the IAM execution role and log group. Agents pull images from ECR using the task execution role — no registry credentials needed in the container config.

### Registry

Push agent images to ECR:

```bash
aws ecr create-repository --repository-name my-agent
aws ecr get-login-password | docker login --username AWS --password-stdin 123456789.dkr.ecr.us-east-1.amazonaws.com
docker tag my-agent:latest 123456789.dkr.ecr.us-east-1.amazonaws.com/my-agent:latest
docker push 123456789.dkr.ecr.us-east-1.amazonaws.com/my-agent:latest
```

Reference in `.castellan.yml`:
```yaml
image: 123456789.dkr.ecr.us-east-1.amazonaws.com/my-agent:latest
```

---

## Azure (ACI + ACR + Azure Database for PostgreSQL + Azure Cache for Redis)

### Architecture

```
App Gateway → ACI (Castellan backend) → Azure Database for PostgreSQL
                                       → Azure Cache for Redis
                                       → ACI (spawned agent containers)
                                       → ACR (agent images)
```

### Prerequisites

- Azure subscription
- Service principal or managed identity with `Contributor` on the agent resource group
- Images pushed to ACR: `castellan/backend`, `castellan/polling-agent`

### Environment Variables (backend container)

```env
CASTELLAN_RUNTIME=aci
CASTELLAN_ACI_SUBSCRIPTION_ID=<subscription-id>
CASTELLAN_ACI_RESOURCE_GROUP=castellan-agents
CASTELLAN_ACI_LOCATION=eastus
AZURE_CLIENT_ID=<service-principal-client-id>
AZURE_CLIENT_SECRET=<service-principal-secret>
AZURE_TENANT_ID=<tenant-id>
DATABASE_URL=postgres://castellan:password@db-endpoint:5432/castellan
REDIS_URL=redis://cache-endpoint:6380
CASTELLAN_SECRET=<strong-random-value>
```

### Registry

Push agent images to ACR:

```bash
az acr login --name myregistry
docker tag my-agent:latest myregistry.azurecr.io/my-agent:latest
docker push myregistry.azurecr.io/my-agent:latest
```

Assign `AcrPull` role to the service principal on the ACR instance so spawned containers can pull images.

Reference in `.castellan.yml`:
```yaml
image: myregistry.azurecr.io/my-agent:latest
```

---

## Configuration Reference

| Variable | Required | Description |
|----------|----------|-------------|
| `CASTELLAN_RUNTIME` | Yes | `docker`, `ecs`, or `aci` |
| `DATABASE_URL` | Yes | PostgreSQL connection string |
| `REDIS_URL` | Yes | Redis connection string |
| `CASTELLAN_SECRET` | Yes | JWT signing secret, min 32 chars |
| `CASTELLAN_ADMIN_EMAIL` | First boot | Creates initial admin user |
| `CASTELLAN_ADMIN_PASSWORD` | First boot | Initial admin password |
| `CASTELLAN_MAX_CONCURRENT_RUNS` | No | Default: `3` |
| `CASTELLAN_MAX_SPAWN_DEPTH` | No | Default: `5` |
| `CASTELLAN_LOG_RETENTION_DAYS` | No | Default: `30` |
| `CASTELLAN_PORT` | No | Default: `3000` |

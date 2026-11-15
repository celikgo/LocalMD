# Relay API

> A small, fictional service. A useful place to read.

Relay turns incoming events into durable jobs. This repository documents the service contract, deployment workflow, and the decisions behind it. All examples use synthetic data.

**Status:** Development · **Runtime:** Node.js · **Storage:** PostgreSQL

## Quick start

```sh
npm ci
cp .env.example .env
npm run dev
```

The service listens on `127.0.0.1:4100`. Run `npm test` before sending a pull request. Configuration is read at startup; a changed environment file requires a restart.

## Request lifecycle

```mermaid
flowchart LR
  A[Incoming event] --> B{Valid payload?}
  B -->|Yes| C[Durable queue]
  B -->|No| D[422 response]
  C --> E[Worker]
  E --> F[Result store]
```

The API acknowledges an event only after the queue transaction commits.[^durability]

## API contract

| Method | Endpoint | Purpose | Response |
| :--- | :--- | :--- | ---: |
| `POST` | `/v1/events` | Enqueue an event | `202` |
| `GET` | `/v1/jobs/:id` | Read job status | `200` |
| `GET` | `/health` | Read process health | `200` |

```typescript
interface EventInput {
  idempotencyKey: string;
  type: "deployment.created" | "deployment.completed";
  payload: Record<string, unknown>;
}

export async function enqueue(input: EventInput): Promise<string> {
  const existing = await jobs.findByKey(input.idempotencyKey);
  if (existing) return existing.id;
  return jobs.create(input);
}
```

The **idempotency key** scopes retries to the same logical event. Different keys create different jobs, even when the payloads are identical. See the [retry policy](notes/retries.md#backoff) for failure handling.

## Capacity planning

For an arrival rate $\lambda$ and mean time in the system $W$, the mean number of in-flight jobs is:

$$
L = \lambda W
$$

This relationship helps estimate queue pressure; it does not predict tail latency. Watch the p95 processing time and the age of the oldest queued job together.

## Before shipping

- [x] Validate incoming payloads
- [x] Cover duplicate idempotency keys
- [x] Document graceful shutdown
- [ ] Add dead-letter replay tooling
- [ ] Run the staging soak test

> [!NOTE]
> Shutdown stops accepting requests, then waits for active transactions to finish. Never acknowledge an event that has not been committed.

## Reading this repository

Open [Architecture](notes/architecture.md) for the component boundaries or [Retries](notes/retries.md) for retry behavior. Use the outline to jump between sections. Search for **idempotency** to inspect the contract and implementation together.

An example local image is included below; it stays on disk and does not make a network request.

![Synthetic throughput series](assets/throughput.png)

[^durability]: The queue and result store in this example are fictional. This document is a renderer fixture, not deployment guidance.

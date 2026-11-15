# Architecture

[← Relay API](../README.md)

## Boundaries

The API validates input and records jobs. Workers process committed jobs. The result store owns job state and enforces uniqueness for idempotency keys.

```mermaid
sequenceDiagram
    participant Client
    participant API
    participant Queue
    participant Worker
    Client->>API: POST /v1/events
    API->>Queue: Commit event
    Queue-->>API: job_id
    API-->>Client: 202 Accepted
    Worker->>Queue: Claim job
    Worker->>Queue: Complete job
```

## Dependency direction

`transport → application → domain`

The domain does not import transport adapters. A test can call `enqueue` directly with an in-memory job repository. This keeps failure paths deterministic without an HTTP server.

## Decision record

| Decision | Reason |
| --- | --- |
| Acknowledge after commit | Retried requests can recover safely |
| Keep an idempotency key | Avoid duplicate jobs |
| Bound retries | Protect downstream systems |

Read the [retry policy](retries.md) for backoff details.

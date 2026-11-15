# Retry policy

[← Relay API](../README.md)

## Retryable errors

Transient connection failures and rate limits may be retried. Authentication failures and invalid payloads require intervention. The original idempotency key is reused for every attempt.

## Backoff

```typescript
export function retryDelay(attempt: number): number {
  const cap = 30_000;
  const base = 250 * 2 ** attempt;
  return Math.min(base, cap);
}
```

| Attempt | Delay |
| ---: | ---: |
| 0 | 250 ms |
| 1 | 500 ms |
| 2 | 1,000 ms |
| 3 | 2,000 ms |

## Exhaustion

After the retry budget is exhausted, move the job to a dead-letter state and surface a clear operator action. Do not retry indefinitely.

Find **retry** with whole-word search to distinguish it from `retryDelay`. Search for **idempotency** to find the cross-file contract.

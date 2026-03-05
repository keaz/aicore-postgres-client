# Connection Pooling (PCFG-005)

`pg.pool` provides an explicit pool state machine on top of `pg.client`.

## Core Types

- `PgPoolConfig`
  - `min_size`
  - `max_size`
  - `idle_timeout_ms`
  - `max_lifetime_ms`
  - `health_check_sql`
  - `leak_detection_threshold_ms`
- `PgPool`
- `PgPooledClient`
- `PgPoolAcquireOutcome`
- `PgPoolReleaseOutcome`
- `PgPoolCloseOutcome`
- `PgPoolStats`

## Main APIs

- `default_pool_config()`
- `normalize_pool_config(config)`
- `create_pool(db_config, pool_config)`
- `acquire(pool)`
- `release(pool, lease)`
- `close_pool(pool)`
- `inspect_stats(pool)`
- `inspect_stats_at(pool, now_ms)`

## Deterministic Behavior

- pool exhaustion returns `Config("pool exhausted: max_size reached")`
- releasing an unknown lease id returns `Config("pool release failed: unknown lease id")`
- unhealthy/expired clients are dropped and replaced up to `min_size`
- leak count is derived from active leases whose borrow age exceeds `leak_detection_threshold_ms`

## Example

```aic
let cfg = set_timeouts(with_auth(set_host_port(default_config(), "127.0.0.1", 55432), "aic", "aicpass", "aicdb"), 5000, 5000);
let pool_cfg = PgPoolConfig {
    min_size: 1,
    max_size: 4,
    idle_timeout_ms: 30000,
    max_lifetime_ms: 300000,
    health_check_sql: "SELECT 1",
    leak_detection_threshold_ms: 60000,
};
let pool = match create_pool(cfg, pool_cfg) {
    Ok(v) => v,
    Err(err) => panic(message(err)),
};
let acquired = match acquire(pool) {
    Ok(v) => v,
    Err(err) => panic(message(err)),
};
let query = match simple_query(acquired.lease.client, "SELECT 1") {
    Ok(v) => v,
    Err(err) => panic(message(err)),
};
let released = match release(
    acquired.pool,
    PgPooledClient {
        lease_id: acquired.lease.lease_id,
        client: query.client,
        created_at_ms: acquired.lease.created_at_ms,
        acquired_at_ms: acquired.lease.acquired_at_ms,
    }
) {
    Ok(v) => v,
    Err(err) => panic(message(err)),
};
let closed = match close_pool(released.pool) {
    Ok(v) => v,
    Err(err) => panic(message(err)),
};
let _closed_idle = closed.closed_idle_clients;
```

Runnable example: `examples/connection_pooling.aic`.

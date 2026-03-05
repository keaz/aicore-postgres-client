# Performance Workloads (PQA-003)

This directory contains SQL workloads used by `scripts/perf/run-pqa-003.sh`.

Scenarios:

- `pqa_003_simple.sql` - simple-query throughput workload (`SELECT 1`)
- `pqa_003_prepared.sql` - prepared-query throughput workload (`SELECT 1` with `pgbench -M prepared`)
- `pqa_003_pool.sql` - pool-throughput workload (`SELECT 1` with concurrent clients)
- `pqa_003_streaming.sql` - large-result streaming workload for `psql COPY ... TO STDOUT`

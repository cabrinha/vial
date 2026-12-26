# AGENTS.md — `vial`

Pure-Blood OTLP/HTTP telemetry collector (Traces, Metrics, and Logs) built on Blood `0.0.23`, `http`, `otel`, and `vitals`.

## Repository Layout

- `package.blood` — manifest (`name: "vial"`, `toolchain: "0.0.23"`, `entry: "vial.main"`, deps: `http`, `otel`, `vitals`).
- `src/collector.blood` — pure `CollectorStats`, `CollectorResponse`, and `handle_otlp_request` (no network I/O).
- `src/main.blood` — `VIAL_PORT` config (default `4318`), `http.Handler` adapter, signal-aware server lifecycle.
- `src/vial_tests.blood` — zero-network tests for `/healthz`, `/stats`, `/v1/{traces,metrics,logs}` (Protobuf, JSON, gzip), and `400`/`404`/`405`/`415` errors.

## Verification Commands

```sh
blood check --all-errors
blood lint 2>&1 | grep -E '^(src/|vial\.)'   # must produce no output
blood test
blood test --release
```

## Conventions

- Keep `src/collector.blood` free of network and host effects so tests remain pure and zero-network.
- Keep every function small and below `bandage complexity` 25.
- Do not duplicate `http` transitive `grants` for `vitals` in `package.blood`.
- Block `SIGTERM`/`SIGINT` on the main thread before entering `std.tasks.PoolTasks` so Linux `signalfd` handles clean shutdown.

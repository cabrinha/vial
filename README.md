# vial

[![BloodPkg](https://bloodpkg.org/badge/cabrinha/vial.svg)](https://bloodpkg.org/pkg/cabrinha/vial/)

**A tiny, fast, pure-Blood OpenTelemetry (OTLP/HTTP) collector for Traces, Metrics, and Logs.**

`vial` speaks the standard OTLP/HTTP wire protocol (Protobuf and JSON, with optional `gzip` decompression), loads **YAML**, **JSON**, and **TOML** configs matching Go `otel-collector`'s pipeline schema, batches signals per shard with zero cross-shard lock contention on the hot path, and ships as a **1.8 MB** static-friendly binary using **~4 MB RSS** under load.

## Why `vial`?

- **29× less memory under load** than `otel/opentelemetry-collector:0.123.0` (`4.3 MB` vs `126.5 MB` RSS after 800k requests).
- **1.65× to 6.91× higher throughput** on every OTLP/HTTP format — up to **887,346 req/s** on Protobuf and **820,093 req/s** on Protobuf+gzip.
- **6× to 29× lower p99 latency** (`0.061 ms` vs `0.535 ms` on Protobuf; `0.064 ms` vs `1.879 ms` on Protobuf+gzip).
- **2.0 MB release binary** (including the built-in `vial bench` load generator) with zero external C/Go runtime dependencies.
- **Drop-in config compatibility** with Go `otel-collector` YAML/JSON pipelines — plus TOML.
- **Zero-contention multi-sharding** via `http.listen_shards`, with per-shard stats and batch accumulators.

## Features

- **OTLP/HTTP ingestion** on:
  - `POST /v1/traces`
  - `POST /v1/metrics`
  - `POST /v1/logs`
- **Formats & compression**:
  - `application/x-protobuf` (decoded with `otel` / `vitals`)
  - `application/json` (zero-allocation single-pass `std.json.Cursor` validation & counting)
  - Optional `Content-Encoding: gzip` decompression (capped at 16 MiB to guard against gzip bombs)
- **Accurate signal counting** for both Protobuf and JSON:
  - `spans_received`
  - `metrics_received`
  - `data_points_received` (Gauge, Sum, Histogram, ExponentialHistogram, Summary)
  - `log_records_received`
- **Multi-format configuration** (`--config <path>` or `VIAL_CONFIG`):
  - **YAML** (`.yaml` / `.yml`) — matches Go `otel-collector` schema
  - **JSON** (`.json`) — matches Go `otel-collector` JSON-as-YAML schema
  - **TOML** (`.toml`) — equivalent TOML tables
- **Batch processor** (`processors.batch`):
  - `send_batch_size`, `send_batch_max_size`, and `timeout` (`ms`, `us`, `s`, `m`)
  - Per-shard accumulators with a background timeout flusher and forced drain on `SIGINT`/`SIGTERM`
- **Built-in observability & health endpoints**:
  - `GET /healthz` — liveness check (`{"status":"ok"}`)
  - `GET /stats` — cumulative JSON counters across all shards
  - `GET /metrics` — Prometheus text exposition format (`vial_*_total` counters)
- **Strict HTTP error handling**:
  - `400` malformed Protobuf / JSON / gzip or unsupported `Content-Encoding`
  - `404` unknown route
  - `405` wrong HTTP method
  - `415` unsupported `Content-Type`

## Quick Start

### Build & Run

```bash
blood build -o vial
./vial
```

With a config file (YAML, JSON, or TOML):

```bash
./vial --config config.yaml
```

### Verify Ingestion & Metrics

```bash
# Liveness
curl -sS http://127.0.0.1:4318/healthz

# Send OTLP/JSON metrics
curl -sS -X POST http://127.0.0.1:4318/v1/metrics \
  -H 'Content-Type: application/json' \
  -d '{"resourceMetrics":[{"scopeMetrics":[{"metrics":[{"name":"demo.hits","sum":{"dataPoints":[{"asInt":"1"}]}}]}]}]}'

# Inspect JSON stats
curl -sS http://127.0.0.1:4318/stats

# Scrape Prometheus metrics
curl -sS http://127.0.0.1:4318/metrics
```

## Configuration

`vial` auto-detects config format by file extension (`.yaml`, `.yml`, `.json`, `.toml`).

### YAML (standard `otel-collector` schema)

```yaml
receivers:
  otlp:
    protocols:
      http:
        endpoint: 0.0.0.0:4318
processors:
  batch:
    send_batch_size: 8192
    timeout: 200ms
exporters:
  nop: {}
service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [batch]
      exporters: [nop]
    metrics:
      receivers: [otlp]
      processors: [batch]
      exporters: [nop]
    logs:
      receivers: [otlp]
      processors: [batch]
      exporters: [nop]
vial:
  shards: 4
```

### JSON

```json
{
  "receivers": { "otlp": { "protocols": { "http": { "endpoint": "0.0.0.0:4318" } } } },
  "processors": { "batch": { "send_batch_size": 8192, "timeout": "200ms" } },
  "exporters": { "nop": {} },
  "service": {
    "pipelines": {
      "traces": { "processors": ["batch"], "exporters": ["nop"] },
      "metrics": { "processors": ["batch"], "exporters": ["nop"] },
      "logs": { "processors": ["batch"], "exporters": ["nop"] }
    }
  },
  "vial": { "shards": 4 }
}
```

### TOML

```toml
[receivers.otlp.protocols.http]
endpoint = "0.0.0.0:4318"

[processors.batch]
send_batch_size = 8192
timeout = "200ms"

[exporters.nop]

[service.pipelines.traces]
processors = ["batch"]
exporters = ["nop"]

[service.pipelines.metrics]
processors = ["batch"]
exporters = ["nop"]

[service.pipelines.logs]
processors = ["batch"]
exporters = ["nop"]

[vial]
shards = 4
```

### Environment Variable Overrides

| Variable | Description | Default |
|---|---|---|
| `VIAL_CONFIG` | Path to `.yaml`, `.yml`, `.json`, or `.toml` config (alternative to `--config`) | *(none)* |
| `VIAL_PORT` | Override listener port (`1..=65535`) | `4318` |
| `VIAL_SHARDS` | Override HTTP listener shard count (`1..=128`) | `4` |

## Endpoints

| Method | Path | Description |
|---|---|---|
| `POST` | `/v1/traces` | Ingest OTLP/HTTP traces (Protobuf or JSON, optional `gzip`) |
| `POST` | `/v1/metrics` | Ingest OTLP/HTTP metrics (Protobuf or JSON, optional `gzip`) |
| `POST` | `/v1/logs` | Ingest OTLP/HTTP logs (Protobuf or JSON, optional `gzip`) |
| `GET` | `/healthz` | Returns `200 {"status":"ok"}` |
| `GET` | `/stats` | Returns cumulative JSON counters across all shards |
| `GET` | `/metrics` | Returns Prometheus text exposition counters (`vial_*_total`) |

## Prometheus Metrics

`GET /metrics` exposes:

- `vial_traces_requests_total`
- `vial_spans_received_total`
- `vial_metrics_requests_total`
- `vial_metrics_received_total`
- `vial_data_points_received_total`
- `vial_logs_requests_total`
- `vial_log_records_received_total`
- `vial_batches_flushed_total`
- `vial_items_flushed_total`
- `vial_bytes_flushed_total`
- `vial_errors_total`

## Benchmark (`ultron`, apples-to-apples loopback with native `vial bench`)

Both collectors ran directly on `ultron` loopback (`127.0.0.1`) with an identical YAML pipeline (`otlp` HTTP receiver → `batch(send_batch_size: 8192, timeout: 200ms)` → `nop` exporter). Both were driven by the built-in pure-Blood keep-alive load generator (`./vial bench --port <port> --workers 32 --requests 200000` — **800,000 timed requests per collector**, `0` errors). `otel/opentelemetry-collector:0.123.0` ran in a `hostNetwork: true` pod pinned to `ultron`.

| Metric | `vial` (4 shards) | `otel-collector 0.123.0` | Comparison |
|---|---|---|---|
| **Binary size** | **2.0 MB** *(incl. `vial bench`)* | ~140 MB | **~70× smaller** |
| **Idle RSS** | **4.2 MB** (`4,320 kB`) | 82.3 MB (`84,264 kB`) | **19.5× less RAM** |
| **Post-load RSS** | **4.3 MB** (`4,400 kB`) | 126.5 MB (`129,536 kB`) | **29.4× less RAM** |
| **`json`** | **655,942 req/s** (p50 `0.032ms`, p99 `0.094ms`) | 396,753 req/s (p50 `0.044ms`, p99 `0.569ms`) | **1.65× faster · 6.1× lower p99** |
| **`json+gzip`** | **448,218 req/s** (p50 `0.041ms`, p99 `0.128ms`) | 105,496 req/s (p50 `0.109ms`, p99 `2.078ms`) | **4.25× faster · 16.2× lower p99** |
| **`protobuf`** | **887,346 req/s** (p50 `0.027ms`, p99 `0.061ms`) | 442,109 req/s (p50 `0.041ms`, p99 `0.535ms`) | **2.01× faster · 8.8× lower p99** |
| **`protobuf+gzip`** | **820,093 req/s** (p50 `0.027ms`, p99 `0.064ms`) | 118,607 req/s (p50 `0.109ms`, p99 `1.879ms`) | **6.91× faster · 29.4× lower p99** |

Reproduce it yourself:

```bash
./vial --config config.yaml &
./vial bench --port 4318 --workers 32 --requests 200000
```

## Architecture

- [`src/main.blood`](src/main.blood) — CLI/env loading, multi-shard `http.listen_shards` server, background batch timeout flusher, and `signalfd` graceful shutdown (`SIGINT`/`SIGTERM`).
- [`src/collector.blood`](src/collector.blood) — pure OTLP/HTTP handler, gzip decompression, Protobuf & zero-allocation JSON signal counting, `/stats` JSON, and `/metrics` Prometheus exposition.
- [`src/batch.blood`](src/batch.blood) — per-shard batch processor (`send_batch_size`, `send_batch_max_size`, `timeout_ms`, `flush_all`).
- [`src/config.blood`](src/config.blood) — YAML, JSON, and TOML config parsers using first-party `yaml`, `toml`, and `std.json`.
- [`src/prom.blood`](src/prom.blood) — Prometheus text exposition parser and Snappy-compressed Remote Write 1.0 protobuf encoder.
- [`src/scrape.blood`](src/scrape.blood) — periodic Prometheus scrape receiver and Remote Write pusher.
- [`src/bench.blood`](src/bench.blood) — native pure-Blood OTLP/HTTP keep-alive load generator (`vial bench`) using raw `std.sys.Net` TCP sockets with `TCP_NODELAY`.
- [`src/vial_tests.blood`](src/vial_tests.blood) — zero-network unit tests covering all endpoints, formats, batching, Prometheus parsing/encoding, and config parity.

## Documentation

- [Benchmarks](docs/benchmarks.md) — full native `vial bench` methodology, results, reproduction steps, and live k3s numbers
- [Configuration](docs/configuration.md) — YAML, JSON, and TOML config reference, exporters, `scrape_targets`, and JSON logging
- [Kubernetes Guide](docs/kubernetes.md) — minimal Deployment manifest, `kube-prometheus-stack` Remote Write, `ServiceMonitor`, and `OTEL_*` client setup

## Development

```bash
blood check --all-errors
blood lint
blood test
blood test --release
```

Requires Blood `0.0.23` (`toolchain: "0.0.23"` in `package.blood`).

## License

MIT — see [LICENSE](LICENSE).

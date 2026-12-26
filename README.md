# vial

A fast, tiny, pure-Blood OpenTelemetry (OTLP/HTTP) collector for **Traces**, **Metrics**, and **Logs**.

## Features

- **OTLP/HTTP ingestion** on `/v1/traces`, `/v1/metrics`, and `/v1/logs`
- **Protobuf and JSON** payloads with optional **`gzip`** decompression (`Content-Encoding: gzip`, capped at 16 MiB)
- **Accurate signal counting** for both Protobuf and JSON (`spans_received`, `metrics_received`, `data_points_received`, `log_records_received`)
- **Multi-format config loading** (`--config <path>` or `VIAL_CONFIG`):
  - **YAML** (`.yaml` / `.yml`) — matches Go `otel-collector`'s standard schema
  - **JSON** (`.json`) — matches Go `otel-collector`'s JSON-as-YAML schema
  - **TOML** (`.toml`) — equivalent TOML tables
- **Batch processor** (`send_batch_size`, `send_batch_max_size`, `timeout`) with per-shard accumulators and background timeout flushing + graceful shutdown flush
- **Multi-shard HTTP server** (`http.listen_shards`) with zero cross-shard mutex contention on the ingestion hot path
- **Admin & self-observability endpoints**:
  - `GET /healthz` — liveness check (`{"status":"ok"}`)
  - `GET /stats` — cumulative JSON counters
  - `GET /metrics` — Prometheus text exposition format (`vial_*` counters)

## Configuration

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

Environment variable overrides:
- `VIAL_CONFIG` — path to `.yaml`/`.yml`/`.json`/`.toml` config (alternative to `--config <path>`)
- `VIAL_PORT` — override listener port (`1..=65535`)
- `VIAL_SHARDS` — override shard count (`1..=128`)

## Running

```bash
blood build -o vial
./vial --config config.yaml
```

## Benchmark (`ultron`, apples-to-apples loopback)

Both collectors ran directly on `ultron` loopback (`127.0.0.1`) with an identical YAML pipeline (`otlp` HTTP receiver → `batch(send_batch_size: 8192, timeout: 200ms)` → `nop` exporter), tested with the same Python HTTP keep-alive client (`16` workers, `16,000` requests per format, `0` errors across all runs). `otel/opentelemetry-collector:0.123.0` ran in a `hostNetwork: true` pod pinned to `ultron`.

| Metric | `vial v0.2.0` (4 shards) | `otel-collector 0.123.0` | Comparison |
|---|---|---|---|
| **Binary size** | **1.8 MB** | ~140 MB | — |
| **Idle RSS** | **4.1 MB** (`4,176 kB`) | 82.4 MB (`84,396 kB` fresh boot) | **20.2× less RAM** |
| **Post-load RSS** | **4.2 MB** (`4,348 kB`) | 99.4 MB (`101,776 kB`) | **23.4× less RAM** |
| **`json` req/s (p50)** | **17,247.6** (0.764 ms) | 16,113.6 (0.851 ms) | **+7.0%** |
| **`json+gzip` req/s (p50)** | **17,283.8** (0.752 ms) | 14,924.0 (0.912 ms) | **+15.8%** |
| **`protobuf` req/s (p50)** | **17,472.8** (0.754 ms) | 16,232.2 (0.854 ms) | **+7.6%** |
| **`protobuf+gzip` req/s (p50)** | **15,804.2** (0.812 ms) | 15,227.4 (0.903 ms) | **+3.8%** |

*Note: both collectors were likely partially client-bound by the Python `http.client` benchmark harness at ~16–17.5k req/s; a native multi-core load generator can push both higher.*

## Development

```bash
blood check --all-errors
blood lint
blood test
blood test --release
```

## License

MIT — see [LICENSE](LICENSE).

# Configuration

`vial` supports **YAML** (`.yaml` / `.yml`), **JSON** (`.json`), and **TOML** (`.toml`), auto-detected from the file extension passed via `--config <path>` or `VIAL_CONFIG`.

## Full YAML Example (Collector + Prometheus Scraper)

```yaml
receivers:
  otlp:
    protocols:
      http:
        endpoint: 0.0.0.0:4318
processors:
  batch:
    send_batch_size: 8192
    send_batch_max_size: 0
    timeout: 200ms
exporters:
  debug:
    verbosity: detailed
  prometheusremotewrite:
    endpoint: http://kube-prometheus-stack-prometheus.monitoring.svc.cluster.local:9090/api/v1/write
service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [batch]
      exporters: [debug]
    metrics:
      receivers: [otlp]
      processors: [batch]
      exporters: [debug, prometheusremotewrite]
    logs:
      receivers: [otlp]
      processors: [batch]
      exporters: [debug]
vial:
  shards: 4
  scrape_interval: 15s
  scrape_targets:
    - job: vial-self
      url: http://127.0.0.1:4318/metrics
    - job: blocky
      url: http://blocky.base.svc.cluster.local:4000/metrics
```

## Exporters

| Exporter | Status | Config fields |
|---|---|---|
| `nop` | Implemented | `{}` |
| `debug` | Implemented | Emits structured JSON batch summaries to `stderr` |
| `prometheusremotewrite` | Implemented | `endpoint` (Snappy-compressed Remote Write 1.0 `POST`) |
| `file` | Config parsed | `path` |
| `otlphttp` | Config parsed | `endpoint`, `compression` |

## `vial` Extensions

| Field | Default | Description |
|---|---|---|
| `vial.shards` | `4` | Number of `http.listen_shards` worker listeners |
| `vial.max_body_bytes` | `16777216` | Maximum decompressed request payload size (16 MiB) |
| `vial.scrape_interval` | `15s` | Periodic Prometheus scrape interval (`ms`, `us`, `s`, `m`) |
| `vial.scrape_targets` | `[]` | List of `{ job, url, instance? }` HTTP `/metrics` targets |

## Environment Variable Overrides

| Variable | Description | Default |
|---|---|---|
| `VIAL_CONFIG` | Config file path (alternative to `--config <path>`) | *(none)* |
| `VIAL_PORT` | Override listener port (`1..=65535`). Kubernetes auto-injected `tcp://...` / `udp://...` service-link values are safely ignored. | `4318` |
| `VIAL_SHARDS` | Override HTTP listener shard count (`1..=128`) | `4` |

## Logging

`vial` emits structured JSON logs to `stderr` by default:

```json
{"ts":"2026-12-26T17:53:44.443115373Z","level":"info","service":"vial","msg":"listening","host":"0.0.0.0","port":4318,"shards":4,"batch":{"enabled":true,"send_batch_size":8192,"timeout_ms":200},"exporters":["debug","prometheusremotewrite"]}
{"ts":"2026-12-26T17:53:44.849948984Z","level":"info","service":"vial","component":"scraper","msg":"remote write complete","targets":8,"samples":15515,"status":204}
```

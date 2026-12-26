# Benchmarks

All benchmarks compare **`vial`** directly against **`otel/opentelemetry-collector:0.123.0`** on identical hardware, identical loopback networking, and an identical YAML pipeline (`otlp` HTTP receiver → `batch(send_batch_size: 8192, timeout: 200ms)` → `nop` exporter).

## Environment

- **Host:** `ultron` (Linux, Debian 13 trixie, `x86_64`, k3s agent node)
- **Networking:** Direct host loopback (`127.0.0.1`); `otel-collector` ran in a `hostNetwork: true` pod pinned to `ultron`
- **Load generator:** Built-in pure-Blood keep-alive client (`vial bench`) using raw `std.sys.Net` TCP sockets with `TCP_NODELAY`, pre-built HTTP/1.1 requests, and zero per-request heap allocations
- **Parameters:** `32` concurrent workers, `200,000` timed requests per format (`800,000` total timed requests per collector), warmup excluded, **`0` errors** on all runs

## Results (Native `vial bench`)

| Metric | `vial` (4 shards) | `otel-collector 0.123.0` | Comparison |
|---|---|---|---|
| **Binary size** | **2.0 MB** *(collector + `vial bench`, v0.2.0)* | ~140 MB | **~70× smaller** |
| **Idle RSS** | **4.2 MB** (`4,320 kB`) | 82.3 MB (`84,264 kB`) | **19.5× less RAM** |
| **Post-load RSS** | **4.3 MB** (`4,400 kB`) | 126.5 MB (`129,536 kB`) | **29.4× less RAM** |
| **`json`** | **655,942 req/s** (p50 `0.032ms`, p95 `0.070ms`, p99 `0.094ms`) | 396,753 req/s (p50 `0.044ms`, p95 `0.268ms`, p99 `0.569ms`) | **1.65× faster · 6.1× lower p99** |
| **`json+gzip`** | **448,218 req/s** (p50 `0.041ms`, p95 `0.103ms`, p99 `0.128ms`) | 105,496 req/s (p50 `0.109ms`, p95 `1.345ms`, p99 `2.078ms`) | **4.25× faster · 16.2× lower p99** |
| **`protobuf`** | **887,346 req/s** (p50 `0.027ms`, p95 `0.056ms`, p99 `0.061ms`) | 442,109 req/s (p50 `0.041ms`, p95 `0.229ms`, p99 `0.535ms`) | **2.01× faster · 8.8× lower p99** |
| **`protobuf+gzip`** | **820,093 req/s** (p50 `0.027ms`, p95 `0.058ms`, p99 `0.064ms`) | 118,607 req/s (p50 `0.109ms`, p95 `1.141ms`, p99 `1.879ms`) | **6.91× faster · 29.4× lower p99** |

*Note: `v0.3.x` adds `http.Client`, TLS, Snappy compression, the Prometheus text scraper, and Remote Write 1.0 encoding, bringing the release binary to `3.6 MB` (`~4.5 MB` `FROM scratch` container image).*

## Reproduce

```bash
blood build -o vial
./vial --config bench.yaml &
VPID=$!

./vial bench --port 4318 --workers 32 --requests 200000
kill "$VPID"
```

Minimal `bench.yaml`:

```yaml
receivers:
  otlp:
    protocols:
      http:
        endpoint: 127.0.0.1:4318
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
```

## Production Cluster Numbers (k3s `monitoring/vial`, `v0.3.4`)

Running in-cluster alongside `kube-prometheus-stack-prometheus` (`v3.16.0-distroless`):

- **Scrape targets:** 8 services (`vial-self`, `vial-blocky`, `vial-qbittorrent`, `vial-cert-manager`, `vial-cert-manager-cainjector`, `vial-cert-manager-webhook`, `vial-onepassword-connect`, `vial-coredns`)
- **Samples pushed:** **`15,515` samples every 15s** via Snappy-compressed Remote Write 1.0
- **Result:** HTTP **`204`**, **`0` errors**, **`0` restarts**, **`~400ms`** full scrape + encode + push cycle

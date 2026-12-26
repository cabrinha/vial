# vial

Pure-Blood OTLP/HTTP telemetry collector for traces, metrics, and logs, supporting Protobuf and JSON with optional gzip decompression.

Built on Blood `0.0.23`, `http`, `otel`, and [`vitals`](https://github.com/cabrinha/vitals).

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/healthz` | Returns `{"status":"ok"}` |
| `GET` | `/stats` | Returns cumulative ingestion counters as JSON |
| `POST` | `/v1/traces` | Ingests OTLP traces (`application/x-protobuf` or `application/json`, optional `Content-Encoding: gzip`) |
| `POST` | `/v1/metrics` | Ingests OTLP metrics (`Gauge`, `Sum`, `Histogram`, `ExponentialHistogram`, `Summary`) |
| `POST` | `/v1/logs` | Ingests OTLP logs |

Errors return JSON bodies with `400` (invalid gzip/encoding/protobuf/JSON), `404` (unknown path), `405` (wrong method), or `415` (unsupported `Content-Type`).

## Running

```sh
blood pkg fetch
blood run
```

Set `VIAL_PORT` to override the default listening port (`4318`). The server binds `0.0.0.0:<port>`, logs one summary line per ingested request or error to `stderr`, and shuts down cleanly on `SIGINT` / `SIGTERM`.

## Verification

```sh
blood check --all-errors
blood lint
blood test
blood test --release
```

## License

MIT — see [LICENSE](LICENSE).

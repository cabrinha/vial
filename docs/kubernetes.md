# Kubernetes Guide

`ghcr.io/cabrinha/vial` is a minimal **`FROM scratch`** image running as non-root (`65532:65532`) with only `/vial`, its `libc`/loader dynamic libs, and `/etc/nsswitch.conf`.

## Deploying `vial`

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: vial
  namespace: monitoring
  labels:
    app: vial
spec:
  replicas: 1
  selector:
    matchLabels:
      app: vial
  template:
    metadata:
      labels:
        app: vial
    spec:
      enableServiceLinks: false
      securityContext:
        runAsNonRoot: true
        runAsUser: 65532
        runAsGroup: 65532
      containers:
        - name: vial
          image: ghcr.io/cabrinha/vial:0.3.4
          args: ["--config=/etc/otel/config.yaml"]
          ports:
            - name: otlp-http
              containerPort: 4318
          readinessProbe:
            httpGet:
              path: /healthz
              port: otlp-http
            initialDelaySeconds: 1
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /healthz
              port: otlp-http
            initialDelaySeconds: 2
            periodSeconds: 15
          resources:
            requests:
              cpu: 10m
              memory: 8Mi
            limits:
              memory: 32Mi
          volumeMounts:
            - name: cfg
              mountPath: /etc/otel
      volumes:
        - name: cfg
          configMap:
            name: vial-cfg
```

> **Note:** As of `v0.3.2`, `vial` safely ignores Kubernetes' auto-injected `VIAL_PORT=tcp://<ip>:<port>` service-link variable, so `enableServiceLinks: false` is optional.

## Prometheus Integration (`kube-prometheus-stack`)

1. Enable Prometheus's remote write receiver so `vial` can push scraped metrics:
   ```yaml
   prometheus:
     prometheusSpec:
       enableRemoteWriteReceiver: true
   ```
2. Point `vial`'s `prometheusremotewrite` exporter at:
   ```yaml
   exporters:
     prometheusremotewrite:
       endpoint: http://kube-prometheus-stack-prometheus.monitoring.svc.cluster.local:9090/api/v1/write
   ```
3. Add a `ServiceMonitor` to scrape `vial`'s own `/metrics` endpoint:
   ```yaml
   apiVersion: monitoring.coreos.com/v1
   kind: ServiceMonitor
   metadata:
     name: vial
     namespace: monitoring
     labels:
       app: vial
       release: kube-prometheus-stack
   spec:
     selector:
       matchLabels:
         app: vial
     endpoints:
       - port: otlp-http
         path: /metrics
         interval: 15s
   ```

## Sending OTLP/HTTP Telemetry to `vial`

Configure apps with standard OpenTelemetry environment variables:

```yaml
env:
  - name: OTEL_EXPORTER_OTLP_ENDPOINT
    value: http://vial.monitoring.svc.cluster.local:4318
  - name: OTEL_SERVICE_NAME
    value: my-app
```

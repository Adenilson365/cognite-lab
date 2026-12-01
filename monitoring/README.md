## InfluxDB

### Teste
- Executar de dentro da VM monitoring
```sh
curl -i -X POST \
  "http://${MONITORING_IP}:8086/api/v2/write?org=${INFLUXDB_ORG}&bucket=${INFLUXDB_BUCKET}&precision=s" \
  -H "Authorization: Token ${INFLUXDB_TOKEN}" \
  -H "Content-Type: text/plain" \
  --data-binary \
  'equipment,asset=pump-01,unit=platform-01 temperature=75.4,pressure=120.5,flow=45.2'
```
- Executar no explorer do grafana
```sh
from(bucket: "industrial-data")
  |> range(start: -1h)
  |> filter(fn: (r) => r._measurement == "equipment")
  |> filter(fn: (r) => r.asset == "pump-01")
```
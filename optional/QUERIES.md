# Optional R3: queries

Index: `bytown-events`. Elasticsearch listens on `localhost:9200`.

## Count the events with status 500 or more

```bash
curl -s -X GET "localhost:9200/bytown-events/_count?pretty" \
  -H 'Content-Type: application/json' \
  -d '{"query": {"range": {"status": {"gte": 500}}}}'
```

Golden signal: the first command measures **errors**, the share of requests that fail with a server-side 5xx status.

## Count the events for each status code

```bash
curl -s -X GET "localhost:9200/bytown-events/_search?pretty" \
  -H 'Content-Type: application/json' \
  -d '{"size": 0, "aggs": {"by_status": {"terms": {"field": "status"}}}}'
```

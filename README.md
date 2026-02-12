# Template Client & SQL Assignment

This repository contains two assignments:

- Python CLI client for a template REST API.
- PostgreSQL schema + query for domain registrations and DNS record history.

## Python CLI

### Requirements

- Python 3.10+
- Poetry

### Install

```bash
poetry install
```

### Run Tests

```bash
poetry run pytest
```

### CLI Usage

Entry point: `template-client`

```bash
template-client [options] list
template-client [options] get UUID
template-client [options] render UUID CONTENT-DATA
```

Options:

- `--base-url=URL` Base URL for the REST server (default: `http://localhost/`)
- `--output=OUTPUT` Output path (default: `-` for stdout)

Example:

```bash
template-client --base-url=https://example.com/test-service \
  render "8f3c2c4e-9b7a-4c1e-9d8b-2f6f4a1c7b32" \
  '{"name":"Alice","age":25}'
```

## SQL Assignment

### Requirements

- PostgreSQL 14+

### Create Schema

```sql
assignment/sql/create_database.sql
```

### Query Records at a Timestamp

The query in `assignment/sql/query.sql` returns all DNS records (all attributes)
for a given domain and history timestamp.

### Optional Test Data

```sql
assignment/sql/testing_data.sql
```

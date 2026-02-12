-- Query: all DNS records (all attributes) for a domain at a history timestamp
-- :domain_fqdn (text), :at_ts (timestamptz)

WITH d AS (
  SELECT *
  FROM domain
  WHERE name = :domain_fqdn
    AND :at_ts::timestamptz <@ tstzrange(
      registered_at,
      COALESCE(unregistered_at, 'infinity'::timestamptz),
      '[)'
    )
  ORDER BY registered_at DESC
  LIMIT 1
)
SELECT
  r.*
FROM d
JOIN dns_record r
  ON r.domain_id = d.id
WHERE :at_ts::timestamptz <@ tstzrange(
    r.valid_from,
    COALESCE(r.valid_to, 'infinity'::timestamptz),
    '[)'
)
ORDER BY r.name, r.type, r.valid_from;

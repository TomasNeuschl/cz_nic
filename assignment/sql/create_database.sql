-- PostgreSQL 14+

BEGIN;

CREATE EXTENSION IF NOT EXISTS btree_gist;

-------------------------
-- DOMAIN REGISTRATIONS --
-------------------------

CREATE TABLE domain (
    id              bigserial PRIMARY KEY,
    name            text NOT NULL,
    registered_at   timestamptz NOT NULL,
    unregistered_at timestamptz NULL,

    CONSTRAINT domain_name_not_empty CHECK (length(btrim(name)) > 0),
    CONSTRAINT domain_time_order CHECK (unregistered_at IS NULL OR registered_at < unregistered_at)
);

-- No overlapping lifetimes for the same fully qualified domain name.
ALTER TABLE domain
ADD CONSTRAINT domain_no_overlapping_lifetimes
EXCLUDE USING gist (
    name WITH =,
    tstzrange(
      registered_at,
      COALESCE(unregistered_at, 'infinity'::timestamptz),
      '[)'
    ) WITH &&
);

CREATE INDEX domain_name_idx ON domain (name);

----------------
-- DNS RECORDS --
----------------

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'dns_record_type') THEN
    CREATE TYPE dns_record_type AS ENUM ('A', 'AAAA', 'CNAME', 'SSHFP');
  END IF;
END$$;

CREATE TABLE dns_record (
    id              bigserial PRIMARY KEY,
    domain_id       bigint NOT NULL REFERENCES domain(id) ON DELETE CASCADE,

    -- Owner name (relative): '@', 'www', 'api.v1', etc.
    name            text NOT NULL,

    type            dns_record_type NOT NULL,

    -- History validity: [valid_from, valid_to)
    valid_from      timestamptz NOT NULL,
    valid_to        timestamptz NULL,

    ttl_seconds     integer NULL,

    -- Type-specific attributes
    ipv4            inet NULL,       -- A
    ipv6            inet NULL,       -- AAAA
    cname_target    text NULL,       -- CNAME
    sshfp_algorithm smallint NULL,   -- SSHFP
    sshfp_fp_type   smallint NULL,   -- SSHFP
    sshfp_fingerprint bytea NULL,    -- SSHFP

    created_at      timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT dns_record_name_not_empty CHECK (length(btrim(name)) > 0),
    CONSTRAINT dns_record_time_order CHECK (valid_to IS NULL OR valid_from < valid_to),
    CONSTRAINT dns_record_ttl_positive CHECK (ttl_seconds IS NULL OR ttl_seconds > 0),

    -- Enforce correct columns per type (no “half-filled” records)
    CONSTRAINT dns_record_type_columns_match CHECK (
        CASE type
          WHEN 'A' THEN
            ipv4 IS NOT NULL AND family(ipv4) = 4
            AND ipv6 IS NULL
            AND cname_target IS NULL
            AND sshfp_algorithm IS NULL
            AND sshfp_fp_type IS NULL
            AND sshfp_fingerprint IS NULL

          WHEN 'AAAA' THEN
            ipv6 IS NOT NULL AND family(ipv6) = 6
            AND ipv4 IS NULL
            AND cname_target IS NULL
            AND sshfp_algorithm IS NULL
            AND sshfp_fp_type IS NULL
            AND sshfp_fingerprint IS NULL

          WHEN 'CNAME' THEN
            cname_target IS NOT NULL
            AND ipv4 IS NULL
            AND ipv6 IS NULL
            AND sshfp_algorithm IS NULL
            AND sshfp_fp_type IS NULL
            AND sshfp_fingerprint IS NULL

          WHEN 'SSHFP' THEN
            sshfp_algorithm IS NOT NULL
            AND sshfp_fp_type IS NOT NULL
            AND sshfp_fingerprint IS NOT NULL
            AND ipv4 IS NULL
            AND ipv6 IS NULL
            AND cname_target IS NULL

          ELSE false
        END
    )
);

CREATE INDEX dns_record_domain_name_idx ON dns_record (domain_id, name);
CREATE INDEX dns_record_domain_type_idx ON dns_record (domain_id, type);

-- Range index for “records active at timestamp” queries
CREATE INDEX dns_record_valid_range_gist_idx
ON dns_record USING gist (
  tstzrange(valid_from, COALESCE(valid_to, 'infinity'::timestamptz), '[)')
);

----------------------------------------------------------
-- HISTORY CLARITY: forbid overlapping DUPLICATE values  --
----------------------------------------------------------
-- This preserves “history of changes” without forbidding multi-value RRsets.

-- A: same (domain_id, name, ipv4) must not overlap
ALTER TABLE dns_record
ADD CONSTRAINT dns_record_no_overlap_same_a
EXCLUDE USING gist (
    domain_id WITH =,
    name WITH =,
    ipv4 WITH =,
    tstzrange(valid_from, COALESCE(valid_to, 'infinity'::timestamptz), '[)') WITH &&
)
WHERE (type = 'A');

-- AAAA: same (domain_id, name, ipv6) must not overlap
ALTER TABLE dns_record
ADD CONSTRAINT dns_record_no_overlap_same_aaaa
EXCLUDE USING gist (
    domain_id WITH =,
    name WITH =,
    ipv6 WITH =,
    tstzrange(valid_from, COALESCE(valid_to, 'infinity'::timestamptz), '[)') WITH &&
)
WHERE (type = 'AAAA');

-- CNAME: only one CNAME per (domain_id, name) at a time (standard DNS)
ALTER TABLE dns_record
ADD CONSTRAINT dns_record_no_overlap_cname_owner
EXCLUDE USING gist (
    domain_id WITH =,
    name WITH =,
    tstzrange(valid_from, COALESCE(valid_to, 'infinity'::timestamptz), '[)') WITH &&
)
WHERE (type = 'CNAME');

-- SSHFP: same (domain_id, name, alg, fp_type, fingerprint) must not overlap
ALTER TABLE dns_record
ADD CONSTRAINT dns_record_no_overlap_same_sshfp
EXCLUDE USING gist (
    domain_id WITH =,
    name WITH =,
    sshfp_algorithm WITH =,
    sshfp_fp_type WITH =,
    sshfp_fingerprint WITH =,
    tstzrange(valid_from, COALESCE(valid_to, 'infinity'::timestamptz), '[)') WITH &&
)
WHERE (type = 'SSHFP');

--------------------------------------------------------------------
-- REQUIREMENT: CNAME must not overlap with A/AAAA for same owner   --
-- Implemented strongly: CNAME cannot overlap ANY other type        --
--------------------------------------------------------------------

CREATE OR REPLACE FUNCTION dns_record_enforce_cname_exclusivity()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    new_range tstzrange;
    conflict_exists boolean;
BEGIN
    new_range := tstzrange(NEW.valid_from, COALESCE(NEW.valid_to, 'infinity'::timestamptz), '[)');

    IF NEW.type = 'CNAME' THEN
        SELECT EXISTS (
            SELECT 1
            FROM dns_record r
            WHERE r.domain_id = NEW.domain_id
              AND r.name = NEW.name
              AND r.type <> 'CNAME'
              AND tstzrange(r.valid_from, COALESCE(r.valid_to, 'infinity'::timestamptz), '[)') && new_range
              AND (TG_OP <> 'UPDATE' OR r.id <> NEW.id)
        ) INTO conflict_exists;

        IF conflict_exists THEN
            RAISE EXCEPTION
              'Cannot add CNAME: overlapping non-CNAME records exist for (domain_id=%, name=%) during %',
              NEW.domain_id, NEW.name, new_range
              USING ERRCODE = '23514';
        END IF;

    ELSE
        SELECT EXISTS (
            SELECT 1
            FROM dns_record r
            WHERE r.domain_id = NEW.domain_id
              AND r.name = NEW.name
              AND r.type = 'CNAME'
              AND tstzrange(r.valid_from, COALESCE(r.valid_to, 'infinity'::timestamptz), '[)') && new_range
              AND (TG_OP <> 'UPDATE' OR r.id <> NEW.id)
        ) INTO conflict_exists;

        IF conflict_exists THEN
            RAISE EXCEPTION
              'Cannot add %: overlapping CNAME exists for (domain_id=%, name=%) during %',
              NEW.type, NEW.domain_id, NEW.name, new_range
              USING ERRCODE = '23514';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_dns_record_enforce_cname_exclusivity ON dns_record;

CREATE TRIGGER trg_dns_record_enforce_cname_exclusivity
BEFORE INSERT OR UPDATE ON dns_record
FOR EACH ROW
EXECUTE FUNCTION dns_record_enforce_cname_exclusivity();

-----------------------------------------------------------
-- Ensure DNS record validity is within domain lifetime    --
-----------------------------------------------------------

CREATE OR REPLACE FUNCTION dns_record_within_domain_lifetime()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    d_range tstzrange;
    r_range tstzrange;
BEGIN
    SELECT tstzrange(
             d.registered_at,
             COALESCE(d.unregistered_at, 'infinity'::timestamptz),
             '[)'
           )
      INTO d_range
      FROM domain d
     WHERE d.id = NEW.domain_id;

    r_range := tstzrange(NEW.valid_from, COALESCE(NEW.valid_to, 'infinity'::timestamptz), '[)');

    IF NOT (r_range <@ d_range) THEN
        RAISE EXCEPTION
          'DNS record validity % must be within domain lifetime % for domain_id %',
          r_range, d_range, NEW.domain_id
          USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_dns_record_within_domain_lifetime ON dns_record;

CREATE TRIGGER trg_dns_record_within_domain_lifetime
BEFORE INSERT OR UPDATE ON dns_record
FOR EACH ROW
EXECUTE FUNCTION dns_record_within_domain_lifetime();

COMMIT;

-------------------------------------------
-- PROPOSED CONSTRAINTS / ENHANCEMENTS   --
-------------------------------------------
-- Proposed index enhancements (with rationale):
-- 1) Add  index on (domain_id, name, type, valid_from) in dns_record
--    to speed lookups by domain/name/type and ordered history scans.
-- 2) Add index on (domain_id, validity range) to accelerate
--    "records active at timestamp" queries scoped to a single domain.
-- 3) Add index on (name, registered_at) in domain to speed
--    history lookups for a given FQDN and time ordering.
-- Proposed constraint enhancements (with rationale):
-- 4) Enforce valid FQDN format for domain.name (regex-based CHECK) to prevent
--    malformed domain entries early.
-- 5) Enforce only one "current" domain record per name via the partial
--    unique index (see item 4) for direct correctness and fast lookups.

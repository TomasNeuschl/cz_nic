-------------------
-- TESTING DATA   --
-------------------
-- This block:
--  - inserts domains
--  - inserts valid records
--  - includes DO blocks with faulty inserts that MUST fail (caught + printed as NOTICE)
--
-- Safe to run after the schema is created.

-- Start clean (optional; comment out if you don't want to wipe)
TRUNCATE dns_record CASCADE;
TRUNCATE domain CASCADE;

-- 1) Domain: active indefinitely
INSERT INTO domain (name, registered_at, unregistered_at)
VALUES ('example.com', '2025-01-01T00:00:00Z', NULL);

-- 2) Domain: finite lifetime (to test "record must be within lifetime")
INSERT INTO domain (name, registered_at, unregistered_at)
VALUES ('expired.com', '2025-01-01T00:00:00Z', '2025-02-01T00:00:00Z');

-- 3) Domain: another active one
INSERT INTO domain (name, registered_at, unregistered_at)
VALUES ('other.com', '2025-01-01T00:00:00Z', NULL);

-- Helper: show IDs so you don't "assume id=1"
SELECT id, name, registered_at, unregistered_at
FROM domain
ORDER BY id;

-- -----------------------------------------------------------------------------
-- VALID INSERTS (should PASS)
-- -----------------------------------------------------------------------------

-- example.com (id should be 1 after truncates)

-- Multi-value A RRset for www (allowed, different ipv4 values)
INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ttl_seconds, ipv4)
VALUES
  (1, 'www', 'A',    '2025-01-01T00:00:00Z', NULL, 300, '203.0.113.10'),
  (1, 'www', 'A',    '2025-01-01T00:00:00Z', NULL, 300, '203.0.113.11');

-- AAAA for www (allowed alongside A)
INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ttl_seconds, ipv6)
VALUES
  (1, 'www', 'AAAA', '2025-01-01T00:00:00Z', NULL, 300, '2001:db8::10');

-- Another name with only CNAME
INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, cname_target)
VALUES
  (1, 'blog', 'CNAME', '2025-01-10T00:00:00Z', NULL, 'ghs.googlehosted.com');

-- SSHFP at zone apex
INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, sshfp_algorithm, sshfp_fp_type, sshfp_fingerprint)
VALUES
  (1, '@', 'SSHFP', '2025-01-01T00:00:00Z', NULL, 1, 1, decode('1234abcd', 'hex'));

-- History change: www A record changes from .10 to .12 at 2025-06-01
-- Close the old .10 record and open a new one
UPDATE dns_record
SET valid_to = '2025-06-01T00:00:00Z'
WHERE domain_id = 1
  AND name = 'www'
  AND type = 'A'
  AND ipv4 = '203.0.113.10'
  AND valid_to IS NULL;

INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ttl_seconds, ipv4)
VALUES
  (1, 'www', 'A', '2025-06-01T00:00:00Z', NULL, 300, '203.0.113.12');

-- expired.com (id should be 2): valid record inside lifetime
INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ipv4)
VALUES
  (2, 'www', 'A', '2025-01-15T00:00:00Z', '2025-01-20T00:00:00Z', '198.51.100.10');

-- other.com (id should be 3): independent domain records
INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ipv4)
VALUES
  (3, '@', 'A', '2025-01-01T00:00:00Z', NULL, '192.0.2.5');

-- -----------------------------------------------------------------------------
-- FAULTY INSERTS (should FAIL) - wrapped so the script continues
-- -----------------------------------------------------------------------------

DO $$
BEGIN
  -- 1) Overlapping domain lifetime for same name (should FAIL)
  BEGIN
    INSERT INTO domain (name, registered_at, unregistered_at)
    VALUES ('example.com', '2025-06-01T00:00:00Z', NULL);
    RAISE EXCEPTION 'Expected failure did not occur: overlapping domain lifetime';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): overlapping domain lifetime => %', SQLERRM;
  END;

  -- 2) Duplicate A with same ipv4 overlapping (should FAIL: dns_record_no_overlap_same_a)
  BEGIN
    INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ipv4)
    VALUES (1, 'www', 'A', '2025-02-01T00:00:00Z', NULL, '203.0.113.11'); -- .11 already active
    RAISE EXCEPTION 'Expected failure did not occur: duplicate overlapping A value';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): duplicate overlapping A value => %', SQLERRM;
  END;

  -- 3) CNAME overlaps with existing A/AAAA for same owner (should FAIL: trigger)
  BEGIN
    INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, cname_target)
    VALUES (1, 'www', 'CNAME', '2025-03-01T00:00:00Z', NULL, 'target.example.net');
    RAISE EXCEPTION 'Expected failure did not occur: CNAME overlaps A/AAAA';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): CNAME overlaps A/AAAA => %', SQLERRM;
  END;

  -- 4) A record overlaps with existing CNAME (blog) (should FAIL: trigger)
  BEGIN
    INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ipv4)
    VALUES (1, 'blog', 'A', '2025-02-01T00:00:00Z', NULL, '203.0.113.99');
    RAISE EXCEPTION 'Expected failure did not occur: A overlaps CNAME';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): A overlaps CNAME => %', SQLERRM;
  END;

  -- 5) Record outside domain lifetime (expired.com) (should FAIL: lifetime trigger)
  BEGIN
    INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, ipv4)
    VALUES (2, 'late', 'A', '2025-03-01T00:00:00Z', NULL, '198.51.100.20');
    RAISE EXCEPTION 'Expected failure did not occur: record outside lifetime';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): record outside lifetime => %', SQLERRM;
  END;

  -- 6) Bad type/columns combo: A but cname_target set (should FAIL: check constraint)
  BEGIN
    INSERT INTO dns_record (domain_id, name, type, valid_from, ipv4, cname_target)
    VALUES (1, 'bad', 'A', now(), '203.0.113.50', 'should-not-be-here');
    RAISE EXCEPTION 'Expected failure did not occur: invalid column combination';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): invalid column combination => %', SQLERRM;
  END;

  -- 7) Wrong IP family in A field (IPv6 in ipv4) (should FAIL: family(ipv4)=4)
  BEGIN
    INSERT INTO dns_record (domain_id, name, type, valid_from, ipv4)
    VALUES (1, 'badfam', 'A', now(), '2001:db8::1');
    RAISE EXCEPTION 'Expected failure did not occur: wrong IP family in A';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): wrong IP family in A => %', SQLERRM;
  END;

  -- 8) CNAME uniqueness over time: second overlapping CNAME for same owner (should FAIL: exclusion)
  BEGIN
    INSERT INTO dns_record (domain_id, name, type, valid_from, valid_to, cname_target)
    VALUES (1, 'blog', 'CNAME', '2025-01-15T00:00:00Z', NULL, 'another.target.example');
    RAISE EXCEPTION 'Expected failure did not occur: overlapping CNAME for same owner';
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'OK (expected fail): overlapping CNAME for same owner => %', SQLERRM;
  END;

END$$;

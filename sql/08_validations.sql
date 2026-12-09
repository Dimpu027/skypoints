USE CATALOG workspace;
USE SCHEMA skypoints;

WITH checks AS (

  -- ===== ERROR checks: must be 0 =====

  -- Mandatory fields from the spec: Member Name, Member ID, Enrollment Date
  SELECT 'stg_mandatory_fields' AS check_name, 'ERROR' AS severity,
    (SELECT count(*) FROM stg_members
      WHERE member_name IS NULL OR member_id IS NULL OR enrollment_date IS NULL) AS failed_rows

  -- Key uniqueness: exactly one row per member_key in the target
  UNION ALL SELECT 'member_key_unique', 'ERROR',
    (SELECT count(*) FROM (SELECT member_key FROM members
                            GROUP BY member_key HAVING count(*) > 1))

  -- Every target row's country must be configured in country_map
  UNION ALL SELECT 'member_country_mapped', 'ERROR',
    (SELECT count(*) FROM members
      WHERE country_code IS NULL
         OR country_code NOT IN (SELECT country_code FROM country_map))

  UNION ALL SELECT 'flight_before_enrollment', 'ERROR',
    (SELECT count(*) FROM members WHERE flight_date < enrollment_date)

  UNION ALL SELECT 'enrollment_in_future', 'ERROR',
    (SELECT count(*) FROM members WHERE enrollment_date > as_of_date)

  UNION ALL SELECT 'age_out_of_range', 'ERROR',
    (SELECT count(*) FROM members WHERE age < 0 OR age > 120)

  -- Row reconciliation: every landed row is either staged or rejected
  UNION ALL SELECT 'landing_reconciliation', 'ERROR',
    abs((SELECT count(*) FROM landing_members)
      - (SELECT count(*) FROM stg_members)
      - (SELECT count(*) FROM rejects_members))

  -- Every staged member must have reached the target
  UNION ALL SELECT 'staged_members_missing_in_members', 'ERROR',
    (SELECT count(DISTINCT member_key) FROM stg_members
      WHERE member_key NOT IN (SELECT member_key FROM members))

  -- Redemptions
  UNION ALL SELECT 'redemption_mandatory_fields', 'ERROR',
    (SELECT count(*) FROM redemptions
      WHERE txn_id IS NULL OR member_id IS NULL OR txn_date IS NULL)

  UNION ALL SELECT 'redemption_txn_unique', 'ERROR',
    (SELECT count(*) FROM (SELECT txn_id FROM redemptions
                           GROUP BY txn_id HAVING count(*) > 1))

  UNION ALL SELECT 'redemption_miles_invalid', 'ERROR',
    (SELECT count(*) FROM redemptions WHERE miles_redeemed IS NULL OR miles_redeemed <= 0)

  -- ===== WARN checks: review, do not stop the load =====

  -- Spec sample IDs are mostly 6 digits; shorter ones (2256, 22345) look suspicious
  UNION ALL SELECT 'member_id_unexpected_format', 'WARN',
    (SELECT count(*) FROM stg_members
      WHERE source_system = 'PIPE' AND NOT member_id RLIKE '^[0-9]{6}$')

  UNION ALL SELECT 'tier_code_unknown', 'WARN',
    (SELECT count(*) FROM members
      WHERE tier_code IS NOT NULL AND tier_code NOT IN ('GLD', 'SLV', 'PLT'))

  UNION ALL SELECT 'redemption_status_unknown', 'WARN',
    (SELECT count(*) FROM redemptions
      WHERE status NOT IN ('COMPLETED', 'PENDING'))

  -- Transactions whose member is not in the target
  UNION ALL SELECT 'orphan_redemptions', 'WARN',
    (SELECT count(*) FROM redemptions r
      LEFT JOIN members m ON r.member_id = m.member_key
      WHERE m.member_key IS NULL)

  -- Genuinely unknown country codes (absent from country_map). Countries that ARE
  -- configured never land here; this counts real gaps in the map for review.
  UNION ALL SELECT 'unmapped_country_rejects', 'WARN',
    (SELECT count(*) FROM rejects_members
      WHERE reject_reason LIKE '%UNMAPPED_COUNTRY%')

  UNION ALL SELECT 'rejected_rows_to_review', 'WARN',
    (SELECT count(*) FROM rejects_members)
)
SELECT check_name, severity, failed_rows,
       CASE WHEN failed_rows = 0 THEN 'PASS'
            WHEN severity = 'ERROR' THEN 'FAIL'
            ELSE 'WARN' END AS result
FROM checks
ORDER BY CASE WHEN failed_rows = 0 THEN 2 WHEN severity = 'ERROR' THEN 0 ELSE 1 END,
         check_name;

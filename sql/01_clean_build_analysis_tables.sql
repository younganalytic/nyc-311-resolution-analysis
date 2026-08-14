SELECT current_database();

SELECT
    table_schema,
    table_name
FROM information_schema.tables
WHERE table_schema IN ('raw', 'clean', 'analysis')
ORDER BY table_schema, table_name;

SELECT COUNT(*) AS nyc_311_rows
FROM raw.nyc_311;

SELECT COUNT(*) AS acs_rows
FROM raw.acs_zcta;

SELECT *
FROM raw.acs_zcta
LIMIT 10;

SELECT *
FROM raw.nyc_311
LIMIT 10;




CREATE TABLE clean.acs_zcta AS
SELECT
    NULLIF(TRIM(name), '') AS name,

    CASE
        WHEN TRIM(total_population) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(total_population)::NUMERIC
    END AS total_population,

    CASE
        WHEN TRIM(median_household_income) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(median_household_income)::NUMERIC
    END AS median_household_income,

    CASE
        WHEN TRIM(poverty_universe) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(poverty_universe)::NUMERIC
    END AS poverty_universe,

    CASE
        WHEN TRIM(poverty_population) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(poverty_population)::NUMERIC
    END AS poverty_population,

    CASE
        WHEN TRIM(education_universe) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(education_universe)::NUMERIC
    END AS education_universe,

    CASE
        WHEN TRIM(bachelors) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(bachelors)::NUMERIC
    END AS bachelors,

    CASE
        WHEN TRIM(masters) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(masters)::NUMERIC
    END AS masters,

    CASE
        WHEN TRIM(professional_degree) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(professional_degree)::NUMERIC
    END AS professional_degree,

    CASE
        WHEN TRIM(doctorate) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(doctorate)::NUMERIC
    END AS doctorate,

    CASE
        WHEN TRIM(zcta) ~ '^[0-9]{1,5}$'
        THEN LPAD(TRIM(zcta), 5, '0')
    END AS zcta,

    CASE
        WHEN TRIM(bachelors_or_higher) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(bachelors_or_higher)::NUMERIC
    END AS bachelors_or_higher,

    CASE
        WHEN TRIM(poverty_rate) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(poverty_rate)::NUMERIC
    END AS poverty_rate,

    CASE
        WHEN TRIM(bachelors_plus_rate) ~ '^-?[0-9]+(\.[0-9]+)?$'
        THEN TRIM(bachelors_plus_rate)::NUMERIC
    END AS bachelors_plus_rate

FROM raw.acs_zcta;

SELECT
    COUNT(*) AS clean_acs_rows,
    COUNT(zcta) AS valid_zip_rows,
    COUNT(DISTINCT zcta) AS distinct_zip_codes
FROM clean.acs_zcta;



CREATE TABLE clean.nyc_311 AS
WITH parsed AS (
    SELECT
        NULLIF(TRIM(unique_key), '') AS unique_key,

        CASE
            WHEN NULLIF(TRIM(created_date), '') IS NOT NULL
            THEN TRIM(created_date)::TIMESTAMP
        END AS created_date,

        CASE
            WHEN NULLIF(TRIM(closed_date), '') IS NOT NULL
            THEN TRIM(closed_date)::TIMESTAMP
        END AS closed_date,

        NULLIF(UPPER(TRIM(agency)), '') AS agency,
        NULLIF(TRIM(agency_name), '') AS agency_name,
        NULLIF(TRIM(complaint_type), '') AS complaint_type,
        NULLIF(TRIM(descriptor), '') AS descriptor,
        NULLIF(UPPER(TRIM(status)), '') AS status,

        CASE
            WHEN TRIM(incident_zip) ~ '^[0-9]{5}'
            THEN LEFT(TRIM(incident_zip), 5)
        END AS incident_zip,

        NULLIF(UPPER(TRIM(borough)), '') AS borough,

        CASE
            WHEN TRIM(latitude) ~ '^-?[0-9]+(\.[0-9]+)?$'
            THEN TRIM(latitude)::DOUBLE PRECISION
        END AS latitude,

        CASE
            WHEN TRIM(longitude) ~ '^-?[0-9]+(\.[0-9]+)?$'
            THEN TRIM(longitude)::DOUBLE PRECISION
        END AS longitude

    FROM raw.nyc_311
)
SELECT
    unique_key,
    created_date,
    closed_date,
    agency,
    agency_name,
    complaint_type,
    descriptor,
    status,
    incident_zip,
    borough,
    latitude,
    longitude,

    EXTRACT(EPOCH FROM closed_date - created_date) / 3600.0
        AS resolution_hours,

    EXTRACT(EPOCH FROM closed_date - created_date) / 86400.0
        AS resolution_days,

    created_date::DATE AS created_day,
    EXTRACT(YEAR FROM created_date)::INTEGER AS created_year,
    EXTRACT(MONTH FROM created_date)::INTEGER AS created_month,
    EXTRACT(DOW FROM created_date)::INTEGER AS created_day_of_week,
    EXTRACT(HOUR FROM created_date)::INTEGER AS created_hour

FROM parsed
WHERE unique_key IS NOT NULL
  AND created_date IS NOT NULL
  AND closed_date IS NOT NULL
  AND closed_date >= created_date;

SELECT
    MIN(resolution_hours) AS minimum_hours,

    PERCENTILE_CONT(0.50)
        WITHIN GROUP (ORDER BY resolution_hours)
        AS median_hours,

    PERCENTILE_CONT(0.75)
        WITHIN GROUP (ORDER BY resolution_hours)
        AS p75_hours,

    PERCENTILE_CONT(0.90)
        WITHIN GROUP (ORDER BY resolution_hours)
        AS p90_hours,

    PERCENTILE_CONT(0.95)
        WITHIN GROUP (ORDER BY resolution_hours)
        AS p95_hours,

    PERCENTILE_CONT(0.99)
        WITHIN GROUP (ORDER BY resolution_hours)
        AS p99_hours,

    MAX(resolution_hours) AS maximum_hours

FROM clean.nyc_311;

SELECT
    COUNT(*) AS total_311_requests,
    COUNT(a.zcta) AS matched_requests,
    COUNT(*) - COUNT(a.zcta) AS unmatched_requests,
    ROUND(
        100.0 * COUNT(a.zcta) / NULLIF(COUNT(*), 0),
        2
    ) AS match_percentage
FROM clean.nyc_311 n
LEFT JOIN clean.acs_zcta a
    ON n.incident_zip = a.zcta;



CREATE TABLE analysis.request_level AS
SELECT
    n.unique_key,
    n.created_date,
    n.closed_date,
    n.created_day,
    n.created_year,
    n.created_month,
    n.created_day_of_week,
    n.created_hour,

    n.agency,
    n.agency_name,
    n.complaint_type,
    n.descriptor,
    n.status,
    n.incident_zip,
    n.borough,
    n.latitude,
    n.longitude,

    n.resolution_hours,
    n.resolution_days,

    a.total_population,
    a.median_household_income,
    a.poverty_rate,
    a.bachelors_plus_rate,

    CASE
        WHEN n.resolution_hours <= 24 THEN 1
        ELSE 0
    END AS resolved_within_24_hours,

    CASE
        WHEN n.resolution_hours <= 72 THEN 1
        ELSE 0
    END AS resolved_within_72_hours

FROM clean.nyc_311 AS n
INNER JOIN clean.acs_zcta AS a
    ON n.incident_zip = a.zcta;

SELECT
    COUNT(*) AS analysis_rows,
    COUNT(DISTINCT unique_key) AS unique_requests
FROM analysis.request_level;

SELECT
    unique_key,
    complaint_type,
    borough,
    incident_zip,
    resolution_hours,
    median_household_income,
    poverty_rate,
    bachelors_plus_rate,
    resolved_within_72_hours
FROM analysis.request_level
LIMIT 20;

CREATE INDEX IF NOT EXISTS idx_request_level_zip
ON analysis.request_level(incident_zip);

CREATE INDEX IF NOT EXISTS idx_request_level_complaint
ON analysis.request_level(complaint_type);

CREATE INDEX IF NOT EXISTS idx_request_level_borough
ON analysis.request_level(borough);

CREATE INDEX IF NOT EXISTS idx_request_level_agency
ON analysis.request_level(agency);

CREATE INDEX IF NOT EXISTS idx_request_level_created_date
ON analysis.request_level(created_date);

SELECT
    complaint_type,
    COUNT(*) AS request_count
FROM analysis.request_level
GROUP BY complaint_type
ORDER BY request_count DESC
LIMIT 20;

SELECT
    borough,
    COUNT(*) AS request_count,
    ROUND(AVG(resolution_hours)::NUMERIC, 2) AS mean_hours,
    ROUND(
        PERCENTILE_CONT(0.50)
        WITHIN GROUP (ORDER BY resolution_hours)::NUMERIC,
        2
    ) AS median_hours
FROM analysis.request_level
GROUP BY borough
ORDER BY median_hours;


WITH grouped AS (
    SELECT
        *,
        NTILE(5) OVER (
            ORDER BY poverty_rate
        ) AS poverty_quintile
    FROM analysis.request_level
    WHERE poverty_rate IS NOT NULL
)
SELECT
    poverty_quintile,
    COUNT(*) AS request_count,
    ROUND(MIN(poverty_rate)::NUMERIC, 3) AS min_poverty_rate,
    ROUND(MAX(poverty_rate)::NUMERIC, 3) AS max_poverty_rate,
    ROUND(AVG(resolution_hours)::NUMERIC, 2) AS mean_hours,
    ROUND(
        PERCENTILE_CONT(0.50)
        WITHIN GROUP (ORDER BY resolution_hours)::NUMERIC,
        2
    ) AS median_hours
FROM grouped
GROUP BY poverty_quintile
ORDER BY poverty_quintile;

SELECT
    borough,
    COUNT(*) AS request_count,
    ROUND(
        PERCENTILE_CONT(0.50)
        WITHIN GROUP (ORDER BY resolution_hours)::NUMERIC,
        2
    ) AS median_hours,
    ROUND(
        PERCENTILE_CONT(0.90)
        WITHIN GROUP (ORDER BY resolution_hours)::NUMERIC,
        2
    ) AS p90_hours,
    ROUND(
        100.0 * AVG(resolved_within_24_hours)::NUMERIC,
        2
    ) AS percent_resolved_within_24_hours,
    ROUND(
        100.0 * AVG(resolved_within_72_hours)::NUMERIC,
        2
    ) AS percent_resolved_within_72_hours
FROM analysis.request_level
WHERE complaint_type = 'HEAT/HOT WATER'
GROUP BY borough
ORDER BY median_hours;



WITH zip_groups AS (
    SELECT
        incident_zip,
        MAX(poverty_rate) AS poverty_rate,
        NTILE(5) OVER (
            ORDER BY MAX(poverty_rate)
        ) AS poverty_quintile
    FROM analysis.request_level
    WHERE complaint_type = 'HEAT/HOT WATER'
      AND poverty_rate IS NOT NULL
    GROUP BY incident_zip
),
heat_requests AS (
    SELECT
        r.*,
        z.poverty_quintile
    FROM analysis.request_level AS r
    INNER JOIN zip_groups AS z
        ON r.incident_zip = z.incident_zip
    WHERE r.complaint_type = 'HEAT/HOT WATER'
)
SELECT
    poverty_quintile,
    COUNT(*) AS request_count,
    COUNT(DISTINCT incident_zip) AS zip_count,

    ROUND(MIN(poverty_rate)::NUMERIC, 3)
        AS minimum_poverty_rate,

    ROUND(MAX(poverty_rate)::NUMERIC, 3)
        AS maximum_poverty_rate,

    ROUND(
        PERCENTILE_CONT(0.50)
        WITHIN GROUP (ORDER BY resolution_hours)::NUMERIC,
        2
    ) AS median_hours,

    ROUND(
        PERCENTILE_CONT(0.90)
        WITHIN GROUP (ORDER BY resolution_hours)::NUMERIC,
        2
    ) AS p90_hours,

    ROUND(
        100.0 * AVG(resolved_within_24_hours)::NUMERIC,
        2
    ) AS percent_resolved_within_24_hours,

    ROUND(
        100.0 * AVG(resolved_within_72_hours)::NUMERIC,
        2
    ) AS percent_resolved_within_72_hours

FROM heat_requests
GROUP BY poverty_quintile
ORDER BY poverty_quintile;




CREATE TABLE analysis.heat_hot_water AS
SELECT
    unique_key,
    created_date,
    closed_date,
    created_year,
    created_month,
    created_day_of_week,
    created_hour,
    agency,
    descriptor,
    borough,
    incident_zip,
    latitude,
    longitude,
    resolution_hours,
    resolution_days,
    resolved_within_24_hours,
    resolved_within_72_hours,
    total_population,
    median_household_income,
    poverty_rate,
    bachelors_plus_rate
FROM analysis.request_level
WHERE complaint_type = 'HEAT/HOT WATER'
  AND borough IN (
      'BRONX',
      'BROOKLYN',
      'MANHATTAN',
      'QUEENS',
      'STATEN ISLAND'
  )
  AND poverty_rate IS NOT NULL
  AND median_household_income IS NOT NULL
  AND bachelors_plus_rate IS NOT NULL;


CREATE INDEX IF NOT EXISTS idx_heat_zip
ON analysis.heat_hot_water(incident_zip);

CREATE INDEX IF NOT EXISTS idx_heat_borough
ON analysis.heat_hot_water(borough);

CREATE INDEX IF NOT EXISTS idx_heat_month
ON analysis.heat_hot_water(created_month);


SELECT
    COUNT(*) AS rows,
    COUNT(DISTINCT unique_key) AS unique_requests,
    COUNT(DISTINCT incident_zip) AS zip_codes,
    MIN(created_date) AS earliest_request,
    MAX(created_date) AS latest_request
FROM analysis.heat_hot_water;



SELECT
    created_month,
    COUNT(*) AS request_count,
    ROUND(
        PERCENTILE_CONT(0.50)
        WITHIN GROUP (ORDER BY resolution_hours)::NUMERIC,
        2
    ) AS median_hours,
    ROUND(
        100.0 * AVG(resolved_within_72_hours)::NUMERIC,
        2
    ) AS percent_resolved_within_72_hours
FROM analysis.heat_hot_water
GROUP BY created_month
ORDER BY created_month;



CREATE TABLE analysis.heat_model AS
SELECT
    unique_key,

    resolved_within_72_hours AS outcome_resolved_72h,
    resolved_within_24_hours AS outcome_resolved_24h,

    resolution_hours,
    LN(1 + resolution_hours) AS log_resolution_hours,

    poverty_rate,
    median_household_income,
    bachelors_plus_rate,
    total_population,

    borough,
    descriptor,
    incident_zip,

    created_year,
    created_month,
    created_day_of_week,
    created_hour

FROM analysis.heat_hot_water
WHERE resolution_hours >= 0;


SELECT
    COUNT(*) AS model_rows,
    COUNT(DISTINCT unique_key) AS unique_requests,
    COUNT(DISTINCT incident_zip) AS zip_codes,

    COUNT(*) FILTER (
        WHERE outcome_resolved_72h = 1
    ) AS resolved_within_72h,

    COUNT(*) FILTER (
        WHERE outcome_resolved_72h = 0
    ) AS not_resolved_within_72h

FROM analysis.heat_model;


SELECT *
FROM analysis.heat_model
LIMIT 20;

CREATE INDEX IF NOT EXISTS idx_heat_model_zip
ON analysis.heat_model(incident_zip);

CREATE INDEX IF NOT EXISTS idx_heat_model_borough
ON analysis.heat_model(borough);

CREATE INDEX IF NOT EXISTS idx_heat_model_month
ON analysis.heat_model(created_month);



SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (
        WHERE poverty_rate IS NULL
    ) AS missing_poverty,

    COUNT(*) FILTER (
        WHERE median_household_income IS NULL
    ) AS missing_income,

    COUNT(*) FILTER (
        WHERE bachelors_plus_rate IS NULL
    ) AS missing_education,

    COUNT(*) FILTER (
        WHERE borough IS NULL
    ) AS missing_borough,

    COUNT(*) FILTER (
        WHERE descriptor IS NULL
    ) AS missing_descriptor

FROM analysis.heat_model;

SELECT
    COALESCE(descriptor, 'MISSING') AS descriptor,
    COUNT(*) AS request_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    ) AS percent_of_requests
FROM analysis.heat_model
GROUP BY COALESCE(descriptor, 'MISSING')
ORDER BY request_count DESC;
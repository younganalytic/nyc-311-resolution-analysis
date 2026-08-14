
CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS clean;
CREATE SCHEMA IF NOT EXISTS analysis;

DROP TABLE IF EXISTS raw.nyc_311;

CREATE TABLE raw.nyc_311 (
    unique_key TEXT,
    created_date TIMESTAMP,
    closed_date TIMESTAMP,
    agency TEXT,
    agency_name TEXT,
    complaint_type TEXT,
    descriptor TEXT,
    status TEXT,
    incident_zip TEXT,
    borough TEXT,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION
);

DROP TABLE IF EXISTS raw.acs_zcta;

CREATE TABLE raw.acs_zcta (
    name TEXT,
    total_population NUMERIC,
    median_household_income NUMERIC,
    poverty_universe NUMERIC,
    poverty_population NUMERIC,
    education_universe NUMERIC,
    bachelors NUMERIC,
    masters NUMERIC,
    professional_degree NUMERIC,
    doctorate NUMERIC,
    zcta TEXT,
    bachelors_or_higher NUMERIC,
    poverty_rate NUMERIC,
    bachelors_plus_rate NUMERIC
);
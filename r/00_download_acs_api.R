library(httr2)
library(readr)
library(dplyr)
library(stringr)
library(jsonlite)
library(tibble)

if (!dir.exists("data") || !dir.exists("r") || !dir.exists("sql")) {
  stop("You are not in the main project folder. Set your working directory to nyc-311-resolution-analysis.")
}

dir.create("data/raw", recursive = TRUE, showWarnings = FALSE)

census_key <- Sys.getenv("CENSUS_API_KEY")

if (census_key == "") {
  census_key <- readline("Paste your Census API key here, then press Enter: ")
  Sys.setenv(CENSUS_API_KEY = census_key)
}

acs_url <- "https://api.census.gov/data/2024/acs/acs5"

query <- list(
  get = paste(
    "NAME",
    "B01003_001E",
    "B19013_001E",
    "B17001_001E",
    "B17001_002E",
    "B15003_001E",
    "B15003_022E",
    "B15003_023E",
    "B15003_024E",
    "B15003_025E",
    sep = ","
  ),
  `for` = "zip code tabulation area:*",
  key = census_key
)

message("Downloading ACS ZCTA data...")

resp <- request(acs_url) |>
  req_url_query(!!!query) |>
  req_perform()

raw_text <- resp_body_string(resp)

if (resp_status(resp) != 200) {
  message(raw_text)
  stop("Census API request failed. HTTP status: ", resp_status(resp))
}

acs_json <- jsonlite::fromJSON(raw_text)

acs_raw <- as_tibble(as.data.frame(acs_json[-1, ], stringsAsFactors = FALSE))
names(acs_raw) <- acs_json[1, ]

message("Raw ACS rows: ", nrow(acs_raw))
message("Raw ACS columns: ", paste(names(acs_raw), collapse = ", "))

acs_clean <- acs_raw |>
  rename(
    name = NAME,
    total_population = B01003_001E,
    median_household_income = B19013_001E,
    poverty_universe = B17001_001E,
    poverty_population = B17001_002E,
    education_universe = B15003_001E,
    bachelors = B15003_022E,
    masters = B15003_023E,
    professional_degree = B15003_024E,
    doctorate = B15003_025E,
    zcta = `zip code tabulation area`
  ) |>
  mutate(
    zcta = stringr::str_pad(as.character(zcta), width = 5, pad = "0"),
    across(
      c(
        total_population,
        median_household_income,
        poverty_universe,
        poverty_population,
        education_universe,
        bachelors,
        masters,
        professional_degree,
        doctorate
      ),
      as.numeric
    ),
    bachelors_or_higher = bachelors + masters + professional_degree + doctorate,
    poverty_rate = dplyr::if_else(
      poverty_universe > 0,
      poverty_population / poverty_universe,
      NA_real_
    ),
    bachelors_plus_rate = dplyr::if_else(
      education_universe > 0,
      bachelors_or_higher / education_universe,
      NA_real_
    )
  )

if (nrow(acs_clean) == 0) {
  stop("ACS cleaned dataset has zero rows.")
}

write_csv(acs_clean, "data/raw/acs_zcta_2024.csv")

message("Saved ACS file: data/raw/acs_zcta_2024.csv")
message("Rows: ", nrow(acs_clean))

dplyr::glimpse(acs_clean)
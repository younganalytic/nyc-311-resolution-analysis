library(httr2)
library(readr)
library(dplyr)
library(lubridate)
library(purrr)

# ------------------------------------------------------------
# NYC 311 API download script
# Project: NYC 311 Resolution Analysis
# Purpose: Download closed 311 service requests for 2023–2024
# Source: NYC Open Data Socrata API
# Dataset ID: erm2-nwe9
# ------------------------------------------------------------

if (!dir.exists("data") || !dir.exists("r") || !dir.exists("sql")) {
  stop("You are not in the main project folder. Set your working directory to nyc-311-resolution-analysis.")
}

base_url <- "https://data.cityofnewyork.us/resource/erm2-nwe9.csv"

out_dir <- "data/raw/nyc_311_monthly"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

months <- seq.Date(
  from = as.Date("2023-01-01"),
  to   = as.Date("2024-12-01"),
  by   = "month"
)

download_one_month <- function(month_start) {
  month_end <- month_start %m+% months(1)
  
  file_name <- file.path(
    out_dir,
    paste0("nyc_311_", format(month_start, "%Y_%m"), ".csv")
  )
  
  if (file.exists(file_name)) {
    message("Already exists, skipping: ", format(month_start, "%Y-%m"))
    return(file_name)
  }
  
  where_clause <- paste0(
    "created_date >= '", format(month_start, "%Y-%m-%dT00:00:00"), "' ",
    "AND created_date < '", format(month_end, "%Y-%m-%dT00:00:00"), "' ",
    "AND closed_date IS NOT NULL ",
    "AND incident_zip IS NOT NULL"
  )
  
  query <- list(
    `$select` = paste(
      "unique_key",
      "created_date",
      "closed_date",
      "agency",
      "agency_name",
      "complaint_type",
      "descriptor",
      "status",
      "incident_zip",
      "borough",
      "latitude",
      "longitude",
      sep = ","
    ),
    `$where` = where_clause,
    `$limit` = 500000
  )
  
  message("Downloading ", format(month_start, "%Y-%m"))
  
  resp <- request(base_url) |>
    req_url_query(!!!query) |>
    req_perform()
  
  if (resp_status(resp) != 200) {
    stop("API request failed for ", format(month_start, "%Y-%m"))
  }
  
  writeBin(resp_body_raw(resp), file_name)
  
  test_data <- read_csv(
    file_name,
    n_max = 5,
    col_types = cols(.default = col_character())
  )
  
  if (!"unique_key" %in% names(test_data)) {
    stop("Downloaded file does not look like valid 311 data: ", file_name)
  }
  
  Sys.sleep(1)
  
  return(file_name)
}

files <- map(months, download_one_month)

message("Monthly files found: ", length(files))

all_311 <- map_dfr(
  files,
  ~ read_csv(
    .x,
    col_types = cols(
      unique_key = col_character(),
      created_date = col_datetime(),
      closed_date = col_datetime(),
      agency = col_character(),
      agency_name = col_character(),
      complaint_type = col_character(),
      descriptor = col_character(),
      status = col_character(),
      incident_zip = col_character(),
      borough = col_character(),
      latitude = col_double(),
      longitude = col_double()
    )
  )
)

if (nrow(all_311) == 0) {
  stop("The combined 311 dataset has zero rows. The monthly downloads did not work.")
}

write_csv(all_311, "data/raw/nyc_311_2023_2024.csv")

message("Saved combined file: data/raw/nyc_311_2023_2024.csv")
message("Rows: ", nrow(all_311))

glimpse(all_311)
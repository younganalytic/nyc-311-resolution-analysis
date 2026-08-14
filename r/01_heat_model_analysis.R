library(DBI)
library(RPostgres)
library(dplyr)
library(ggplot2)
library(broom)
library(sandwich)
library(lmtest)
library(tibble)

# ------------------------------------------------------------
# 1. Output folders
# ------------------------------------------------------------

project_dir <- "~/Desktop/nyc-311-resolution-analysis"
table_dir <- file.path(project_dir, "outputs", "tables")
figure_dir <- file.path(project_dir, "outputs", "figures")

dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(figure_dir, recursive = TRUE, showWarnings = FALSE)


# ------------------------------------------------------------
# 2. Connect to PostgreSQL
# ------------------------------------------------------------

con <- dbConnect(
  RPostgres::Postgres(),
  dbname = "nyc_311_analysis",
  host = "localhost",
  port = 5432,
  user = "postgres"
)

dbGetQuery(con, "SELECT current_database();")

dbGetQuery(
  con,
  "
  SELECT COUNT(*) AS model_rows
  FROM analysis.heat_model;
  "
)


# ------------------------------------------------------------
# 3. Load final analytical table
# ------------------------------------------------------------

heat_model <- dbGetQuery(
  con,
  "
  SELECT *
  FROM analysis.heat_model;
  "
)

dim(heat_model)
names(heat_model)
str(heat_model)


# ------------------------------------------------------------
# 4. Prepare variables
# ------------------------------------------------------------

heat_model <- heat_model |>
  mutate(
    borough = factor(borough),
    descriptor = factor(descriptor),
    incident_zip = factor(incident_zip),
    created_year = factor(created_year),
    created_month = factor(created_month),
    created_day_of_week = factor(created_day_of_week),
    created_hour = factor(created_hour),
    
    # Scaling chosen to make coefficients interpretable.
    poverty_10pct = poverty_rate / 0.10,
    income_10k = median_household_income / 10000,
    bachelors_10pct = bachelors_plus_rate / 0.10,
    population_10k = total_population / 10000
  )


# ------------------------------------------------------------
# 5. Save analytical sample summary
# ------------------------------------------------------------

sample_summary <- tibble(
  metric = c(
    "Complaints",
    "ZIP codes",
    "Resolved within 24 hours (%)",
    "Resolved within 72 hours (%)",
    "Median resolution hours"
  ),
  value = c(
    nrow(heat_model),
    n_distinct(heat_model$incident_zip),
    100 * mean(heat_model$outcome_resolved_24h, na.rm = TRUE),
    100 * mean(heat_model$outcome_resolved_72h, na.rm = TRUE),
    median(heat_model$resolution_hours, na.rm = TRUE)
  )
)

write.csv(
  sample_summary,
  file.path(table_dir, "01_sample_summary.csv"),
  row.names = FALSE
)

print(sample_summary)


# ------------------------------------------------------------
# 6. Descriptive poverty-quintile analysis
# ------------------------------------------------------------

zip_poverty_groups <- heat_model |>
  distinct(
    incident_zip,
    poverty_rate
  ) |>
  mutate(
    poverty_quintile = ntile(
      poverty_rate,
      5
    ),
    poverty_quintile = factor(
      poverty_quintile,
      levels = 1:5,
      labels = c(
        "Lowest poverty",
        "Q2",
        "Q3",
        "Q4",
        "Highest poverty"
      )
    )
  )

heat_plot_data <- heat_model |>
  left_join(
    zip_poverty_groups,
    by = c(
      "incident_zip",
      "poverty_rate"
    )
  )

poverty_summary <- heat_plot_data |>
  group_by(poverty_quintile) |>
  summarise(
    complaints = n(),
    zip_codes = n_distinct(incident_zip),
    median_resolution_hours = median(
      resolution_hours,
      na.rm = TRUE
    ),
    resolved_within_24h_pct = 100 * mean(
      outcome_resolved_24h,
      na.rm = TRUE
    ),
    resolved_within_72h_pct = 100 * mean(
      outcome_resolved_72h,
      na.rm = TRUE
    ),
    .groups = "drop"
  )

write.csv(
  poverty_summary,
  file.path(table_dir, "02_poverty_quintile_summary.csv"),
  row.names = FALSE
)

print(poverty_summary)


# ------------------------------------------------------------
# 7. Main descriptive figure
# ------------------------------------------------------------

poverty_72h_plot <- ggplot(
  poverty_summary,
  aes(
    x = poverty_quintile,
    y = resolved_within_72h_pct
  )
) +
  geom_col() +
  geom_text(
    aes(
      label = paste0(
        round(resolved_within_72h_pct, 1),
        "%"
      )
    ),
    vjust = -0.4
  ) +
  coord_cartesian(
    ylim = c(78, 88)
  ) +
  labs(
    title = "Heat and Hot-Water Complaints Resolved Within 72 Hours",
    subtitle = "Unadjusted results by ZIP-code poverty quintile",
    x = "ZIP-code poverty quintile",
    y = "Complaints resolved within 72 hours (%)",
    caption = paste(
      "NYC 311 complaints, 2023–2024;",
      "poverty measured using 2024 ACS ZCTA estimates"
    )
  ) +
  theme_minimal() +
  theme(
    axis.text.x = element_text(
      angle = 25,
      hjust = 1
    )
  )

ggsave(
  filename = file.path(
    figure_dir,
    "01_poverty_quintile_72h.png"
  ),
  plot = poverty_72h_plot,
  width = 9,
  height = 6,
  dpi = 300
)


# ------------------------------------------------------------
# 8. Examine socioeconomic correlations
#
# This checks whether poverty, income, and education can be
# interpreted cleanly in the same model.
# ------------------------------------------------------------

ses_correlations <- heat_model |>
  select(
    poverty_rate,
    median_household_income,
    bachelors_plus_rate,
    total_population
  ) |>
  cor(
    use = "complete.obs"
  )

write.csv(
  ses_correlations,
  file.path(
    table_dir,
    "03_socioeconomic_correlations.csv"
  )
)

print(ses_correlations)


# ------------------------------------------------------------
# 9. Helper functions for clustered inference
# ------------------------------------------------------------

extract_clustered_logit <- function(
    model,
    cluster,
    term,
    model_name
) {
  
  clustered_vcov <- sandwich::vcovCL(
    model,
    cluster = cluster,
    type = "HC1"
  )
  
  test <- lmtest::coeftest(
    model,
    vcov. = clustered_vcov
  )
  
  estimate <- test[term, "Estimate"]
  std_error <- test[term, "Std. Error"]
  p_value <- test[term, "Pr(>|z|)"]
  
  tibble(
    model = model_name,
    term = term,
    estimate = estimate,
    std_error = std_error,
    odds_ratio = exp(estimate),
    conf_low = exp(
      estimate - 1.96 * std_error
    ),
    conf_high = exp(
      estimate + 1.96 * std_error
    ),
    p_value = p_value
  )
}


extract_clustered_lm <- function(
    model,
    cluster,
    term,
    model_name
) {
  
  clustered_vcov <- sandwich::vcovCL(
    model,
    cluster = cluster,
    type = "HC1"
  )
  
  test <- lmtest::coeftest(
    model,
    vcov. = clustered_vcov
  )
  
  estimate <- test[term, "Estimate"]
  std_error <- test[term, "Std. Error"]
  p_value <- test[term, "Pr(>|t|)"]
  
  tibble(
    model = model_name,
    term = term,
    estimate = estimate,
    std_error = std_error,
    percent_change = 100 * (
      exp(estimate) - 1
    ),
    conf_low = 100 * (
      exp(
        estimate - 1.96 * std_error
      ) - 1
    ),
    conf_high = 100 * (
      exp(
        estimate + 1.96 * std_error
      ) - 1
    ),
    p_value = p_value
  )
}


# ------------------------------------------------------------
# 10. MODEL 1
# Unadjusted poverty association
# ------------------------------------------------------------

model_1 <- glm(
  outcome_resolved_72h ~
    poverty_10pct,
  data = heat_model,
  family = binomial()
)

model_1_result <- extract_clustered_logit(
  model = model_1,
  cluster = heat_model$incident_zip,
  term = "poverty_10pct",
  model_name = "Model 1: Unadjusted"
)

print(model_1_result)


# ------------------------------------------------------------
# 11. MODEL 2
# Operational controls
#
# This tests whether the raw poverty pattern remains after
# accounting for borough, complaint scope, and timing.
# ------------------------------------------------------------

model_2 <- glm(
  outcome_resolved_72h ~
    poverty_10pct +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model,
  family = binomial()
)

model_2_result <- extract_clustered_logit(
  model = model_2,
  cluster = heat_model$incident_zip,
  term = "poverty_10pct",
  model_name = "Model 2: Operational controls"
)

print(model_2_result)


# ------------------------------------------------------------
# 12. MODEL 3
# Add ZIP population
# ------------------------------------------------------------

model_poverty_population <- glm(
  outcome_resolved_72h ~
    poverty_10pct +
    population_10k +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model,
  family = binomial()
)

model_3_result <- extract_clustered_logit(
  model = model_poverty_population,
  cluster = heat_model$incident_zip,
  term = "poverty_10pct",
  model_name = "Model 3: + ZIP population"
)

print(model_3_result)


# ------------------------------------------------------------
# 13. Save poverty model progression
#
# ------------------------------------------------------------

poverty_model_progression <- bind_rows(
  model_1_result,
  model_2_result,
  model_3_result
)

write.csv(
  poverty_model_progression,
  file.path(
    table_dir,
    "04_poverty_model_progression.csv"
  ),
  row.names = FALSE
)

print(poverty_model_progression)


# ------------------------------------------------------------
# 14. Plot poverty model progression
# ------------------------------------------------------------

poverty_model_progression <- poverty_model_progression |>
  mutate(
    model = factor(
      model,
      levels = c(
        "Model 1: Unadjusted",
        "Model 2: Operational controls",
        "Model 3: + ZIP population"
      )
    )
  )

poverty_progression_plot <- ggplot(
  poverty_model_progression,
  aes(
    x = odds_ratio,
    y = model
  )
) +
  geom_point(
    size = 3
  ) +
  geom_errorbarh(
    aes(
      xmin = conf_low,
      xmax = conf_high
    ),
    height = 0.15
  ) +
  geom_vline(
    xintercept = 1,
    linetype = "dashed"
  ) +
  labs(
    title = "Poverty Association Across Model Specifications",
    subtitle = paste(
      "Odds ratio for 72-hour closure per",
      "10-percentage-point increase in ZIP poverty"
    ),
    x = "Odds ratio",
    y = NULL,
    caption = "95% confidence intervals use ZIP-clustered standard errors"
  ) +
  theme_minimal()

ggsave(
  filename = file.path(
    figure_dir,
    "02_poverty_model_progression.png"
  ),
  plot = poverty_progression_plot,
  width = 9,
  height = 5.5,
  dpi = 300
)


# ------------------------------------------------------------
# 15. Separate income sensitivity model
# ------------------------------------------------------------

model_income <- glm(
  outcome_resolved_72h ~
    income_10k +
    population_10k +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model,
  family = binomial()
)

income_result <- extract_clustered_logit(
  model = model_income,
  cluster = heat_model$incident_zip,
  term = "income_10k",
  model_name = "Median household income"
)


# ------------------------------------------------------------
# 16. Separate education sensitivity model
# ------------------------------------------------------------

model_education <- glm(
  outcome_resolved_72h ~
    bachelors_10pct +
    population_10k +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model,
  family = binomial()
)

education_result <- extract_clustered_logit(
  model = model_education,
  cluster = heat_model$incident_zip,
  term = "bachelors_10pct",
  model_name = "Bachelor's attainment"
)


# ------------------------------------------------------------
# 17. Save socioeconomic 72-hour model comparison
# ------------------------------------------------------------

ses_72h_results <- bind_rows(
  model_3_result |>
    mutate(
      model = "Poverty rate",
      scale = "10 percentage points"
    ),
  income_result |>
    mutate(
      model = "Median household income",
      scale = "$10,000"
    ),
  education_result |>
    mutate(
      model = "Bachelor's attainment",
      scale = "10 percentage points"
    )
) |>
  transmute(
    predictor = model,
    scale = scale,
    estimate = estimate,
    std_error = std_error,
    odds_ratio = odds_ratio,
    conf_low = conf_low,
    conf_high = conf_high,
    p_value = p_value
  )

write.csv(
  ses_72h_results,
  file.path(
    table_dir,
    "05_socioeconomic_72h_models.csv"
  ),
  row.names = FALSE
)

print(ses_72h_results)


# ------------------------------------------------------------
# 18. Plot socioeconomic 72-hour comparison
# ------------------------------------------------------------

ses_72h_plot <- ggplot(
  ses_72h_results,
  aes(
    x = odds_ratio,
    y = predictor
  )
) +
  geom_point(
    size = 3
  ) +
  geom_errorbarh(
    aes(
      xmin = conf_low,
      xmax = conf_high
    ),
    height = 0.15
  ) +
  geom_vline(
    xintercept = 1,
    linetype = "dashed"
  ) +
  labs(
    title = "Neighborhood Socioeconomic Measures and 72-Hour Closure",
    subtitle = "Separate adjusted models with ZIP-clustered standard errors",
    x = "Odds ratio",
    y = NULL,
    caption = paste(
      "Scales: poverty and education = 10 percentage points;",
      "income = $10,000"
    )
  ) +
  theme_minimal()

ggsave(
  filename = file.path(
    figure_dir,
    "03_socioeconomic_72h_comparison.png"
  ),
  plot = ses_72h_plot,
  width = 9,
  height = 5.5,
  dpi = 300
)


# ------------------------------------------------------------
# 19. Continuous resolution-time model: poverty
#
# This tests whether the poverty result depends on converting
# resolution time into a binary 72-hour outcome.
# ------------------------------------------------------------

model_time_poverty <- lm(
  log_resolution_hours ~
    poverty_10pct +
    population_10k +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model
)

time_poverty_result <- extract_clustered_lm(
  model = model_time_poverty,
  cluster = heat_model$incident_zip,
  term = "poverty_10pct",
  model_name = "Poverty rate"
)


# ------------------------------------------------------------
# 20. Continuous resolution-time model: income
# ------------------------------------------------------------

model_time_income <- lm(
  log_resolution_hours ~
    income_10k +
    population_10k +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model
)

time_income_result <- extract_clustered_lm(
  model = model_time_income,
  cluster = heat_model$incident_zip,
  term = "income_10k",
  model_name = "Median household income"
)


# ------------------------------------------------------------
# 21. Continuous resolution-time model: education
# ------------------------------------------------------------

model_time_education <- lm(
  log_resolution_hours ~
    bachelors_10pct +
    population_10k +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model
)

time_education_result <- extract_clustered_lm(
  model = model_time_education,
  cluster = heat_model$incident_zip,
  term = "bachelors_10pct",
  model_name = "Bachelor's attainment"
)


# ------------------------------------------------------------
# 22. Save continuous-time sensitivity models
# ------------------------------------------------------------

continuous_results <- bind_rows(
  time_poverty_result |>
    mutate(
      scale = "10 percentage points"
    ),
  time_income_result |>
    mutate(
      scale = "$10,000"
    ),
  time_education_result |>
    mutate(
      scale = "10 percentage points"
    )
) |>
  transmute(
    predictor = model,
    scale = scale,
    estimate = estimate,
    std_error = std_error,
    percent_change = percent_change,
    conf_low = conf_low,
    conf_high = conf_high,
    p_value = p_value
  )

write.csv(
  continuous_results,
  file.path(
    table_dir,
    "06_continuous_time_models.csv"
  ),
  row.names = FALSE
)

print(continuous_results)


# ------------------------------------------------------------
# 23. Plot continuous-time sensitivity results
# ------------------------------------------------------------

continuous_plot <- ggplot(
  continuous_results,
  aes(
    x = percent_change,
    y = predictor
  )
) +
  geom_point(
    size = 3
  ) +
  geom_errorbarh(
    aes(
      xmin = conf_low,
      xmax = conf_high
    ),
    height = 0.15
  ) +
  geom_vline(
    xintercept = 0,
    linetype = "dashed"
  ) +
  labs(
    title = "Neighborhood Socioeconomic Measures and Resolution Time",
    subtitle = "Adjusted log-resolution-time models with ZIP-clustered standard errors",
    x = "Estimated percent change in resolution time",
    y = NULL,
    caption = paste(
      "Scales: poverty and education = 10 percentage points;",
      "income = $10,000"
    )
  ) +
  theme_minimal()

ggsave(
  filename = file.path(
    figure_dir,
    "04_continuous_time_comparison.png"
  ),
  plot = continuous_plot,
  width = 9,
  height = 5.5,
  dpi = 300
)


# ------------------------------------------------------------
# 24. 24-hour sensitivity model
#
# This tests whether the estimated poverty association depends
# entirely on choosing a 72-hour operational threshold.
# ------------------------------------------------------------

model_24h <- glm(
  outcome_resolved_24h ~
    poverty_10pct +
    population_10k +
    borough +
    descriptor +
    created_year +
    created_month +
    created_day_of_week +
    created_hour,
  data = heat_model,
  family = binomial()
)

poverty_24h_result <- extract_clustered_logit(
  model = model_24h,
  cluster = heat_model$incident_zip,
  term = "poverty_10pct",
  model_name = "Resolved within 24 hours"
)

poverty_72h_result <- model_3_result |>
  mutate(
    model = "Resolved within 72 hours"
  )

threshold_sensitivity <- bind_rows(
  poverty_24h_result,
  poverty_72h_result
)

write.csv(
  threshold_sensitivity,
  file.path(
    table_dir,
    "07_threshold_sensitivity.csv"
  ),
  row.names = FALSE
)

print(threshold_sensitivity)


# ------------------------------------------------------------
# 25. Threshold sensitivity figure
# ------------------------------------------------------------

threshold_plot <- ggplot(
  threshold_sensitivity,
  aes(
    x = odds_ratio,
    y = model
  )
) +
  geom_point(
    size = 3
  ) +
  geom_errorbarh(
    aes(
      xmin = conf_low,
      xmax = conf_high
    ),
    height = 0.15
  ) +
  geom_vline(
    xintercept = 1,
    linetype = "dashed"
  ) +
  labs(
    title = "Poverty Association Across Resolution Thresholds",
    subtitle = paste(
      "Adjusted odds ratio per 10-percentage-point",
      "increase in ZIP poverty"
    ),
    x = "Odds ratio",
    y = NULL,
    caption = "95% confidence intervals use ZIP-clustered standard errors"
  ) +
  theme_minimal()

ggsave(
  filename = file.path(
    figure_dir,
    "05_threshold_sensitivity.png"
  ),
  plot = threshold_plot,
  width = 9,
  height = 5,
  dpi = 300
)


# ------------------------------------------------------------
# 26. Final summary table
# ------------------------------------------------------------

final_results_summary <- bind_rows(
  
  ses_72h_results |>
    transmute(
      outcome = "Resolved within 72 hours",
      predictor = predictor,
      scale = scale,
      effect = odds_ratio,
      conf_low = conf_low,
      conf_high = conf_high,
      p_value = p_value,
      effect_measure = "Odds ratio"
    ),
  
  continuous_results |>
    transmute(
      outcome = "Log resolution time",
      predictor = predictor,
      scale = scale,
      effect = percent_change,
      conf_low = conf_low,
      conf_high = conf_high,
      p_value = p_value,
      effect_measure = "Percent change in resolution time"
    )
)

write.csv(
  final_results_summary,
  file.path(
    table_dir,
    "08_model_results_summary.csv"
  ),
  row.names = FALSE
)

print(final_results_summary)


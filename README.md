NYC 311 Heat and Hot-Water Resolution Analysis

Quick Summary

Key finding: In raw data, higher-poverty ZIP codes appear to have faster heat/hot-water complaint closure. After adjustment for complaint context, borough, timing, and ZIP population, the relationship reverses: a 10-point increase in ZIP poverty is associated with 4.8% lower odds of closure within 72 hours. The result is similar at 24 hours and in continuous resolution-time models.

Overview

This project examines whether neighborhood socioeconomic conditions are associated with how quickly New York City heat and hot-water complaints are recorded as closed.

The analysis combines NYC 311 service-request records from 2023–2024 with 2024 American Community Survey ZIP Code Tabulation Area estimates. PostgreSQL is used for data cleaning, integration, exploratory analysis, and analytical-table construction. R is used for statistical modeling, ZIP-clustered inference, sensitivity analysis, and visualization.

The final analytical sample contains 491,108 heat and hot-water complaints across 181 ZIP codes.

Research Question

Among NYC heat and hot-water complaints filed in 2023–2024, how are neighborhood socioeconomic conditions associated with:

1. recorded complaint closure within 72 hours; and
2. total recorded resolution time?

ZIP-code poverty rate is the primary socioeconomic measure. Median household income and bachelor’s-degree attainment are examined separately as related neighborhood measures.

Why Focus on Heat and Hot Water?

The original project considered all closed NYC 311 complaints.

Exploratory SQL showed that complaint type strongly determines resolution time. Categories such as illegal parking, noise, plumbing, rodents, street conditions, and heat complaints involve fundamentally different service processes.

Pooling these categories could therefore make a neighborhood appear to receive faster or slower service simply because its mix of complaint types differs.

The analysis was consequently narrowed to HEAT/HOT WATER, a large and socially important category with meaningful resolution timing and complaints across all five boroughs.

This restriction was selected during exploratory analysis rather than specified in advance.

Data

NYC 311

Complaint-level fields include:

* creation and closure timestamps
* borough
* incident ZIP code
* complaint descriptor
* agency
* status
* latitude and longitude

American Community Survey

ZIP-level neighborhood measures include:

* poverty rate
* median household income
* bachelor’s-degree attainment
* total population

The 2024 ACS estimates are treated as cross-sectional neighborhood characteristics and are joined to both 2023 and 2024 complaints.

Analytical Sample

The final modeling sample contains:

Measure	Value
Complaints	491,108
ZIP codes	181
Closed within 24 hours	29.77%
Closed within 72 hours	85.22%
Median resolution time	37.39 hours

The unit of analysis is one individual complaint.

Database Workflow

The PostgreSQL workflow separates source, cleaned, and analytical data.

Main database objects include:

* raw.nyc_311
* raw.acs_zcta
* clean.nyc_311
* clean.acs_zcta
* analysis.request_level
* analysis.heat_hot_water
* analysis.heat_model

The final modeling table, analysis.heat_model, contains one row per complaint.

Outcomes

Primary Outcome

outcome_resolved_72h

* 1: complaint recorded as closed within 72 hours
* 0: recorded closure took longer than 72 hours

Threshold Sensitivity Outcome

outcome_resolved_24h

This tests whether the estimated relationship depends on selecting 72 hours as the definition of timely closure.

Continuous Outcome

log_resolution_hours

Defined as:

log(1 + resolution_hours)

The log transformation reduces the influence of extremely long closure times while preserving more information than a binary outcome.

Predictor Scaling

Socioeconomic variables are rescaled for interpretation:

* poverty_10pct: 10-percentage-point increase in ZIP poverty
* income_10k: $10,000 increase in median household income
* bachelors_10pct: 10-percentage-point increase in bachelor’s attainment
* population_10k: 10,000-person increase in ZIP population

Statistical Strategy

The analysis proceeds in stages so that each result informs the next modeling decision.

Model 1 — Unadjusted Poverty Association

outcome_resolved_72h ~ poverty_10pct

This establishes the raw relationship between neighborhood poverty and 72-hour closure.

Model 2 — Operationally Adjusted Poverty Model

outcome_resolved_72h ~
  poverty_10pct +
  borough +
  descriptor +
  created_year +
  created_month +
  created_day_of_week +
  created_hour

This asks whether the raw relationship remains after accounting for complaint scope, geography, and timing.

Model 3 — Poverty Plus ZIP Population

outcome_resolved_72h ~
  poverty_10pct +
  population_10k +
  borough +
  descriptor +
  created_year +
  created_month +
  created_day_of_week +
  created_hour

This additionally accounts for differences in ZIP population.

Separate adjusted models are then estimated for:

* median household income
* bachelor’s-degree attainment

Finally, continuous resolution-time models and a 24-hour threshold model are used as sensitivity analyses.

ZIP-clustered standard errors are used throughout because many complaints occur within the same ZIP and therefore share the same ACS neighborhood characteristics.

⸻

Results

1. The Raw Data Suggest Faster Closure in Higher-Poverty ZIPs

The initial descriptive comparison appears favorable to higher-poverty neighborhoods.

Poverty quintile	Complaints	ZIP codes	Median resolution hours	Closed within 72 hours
Lowest poverty	20,424	37	42.42	80.99%
Q2	39,343	36	40.13	83.22%
Q3	71,580	36	36.89	85.38%
Q4	144,559	36	37.79	84.74%
Highest poverty	215,202	36	36.42	86.25%

The highest-poverty quintile has a recorded 72-hour closure rate of 86.25%, compared with 80.99% in the lowest-poverty quintile.

This descriptive pattern motivates the next question: does the apparent advantage remain when complaints are compared on more similar operational characteristics?

⸻

2. Adjustment Reverses the Poverty Association

The model progression produces the central result of the project.

Model	Odds ratio	95% CI	p-value
Model 1: Unadjusted	1.131	1.040–1.228	0.0038
Model 2: Operational controls	0.960	0.923–0.999	0.0446
Model 3: + ZIP population	0.952	0.912–0.995	0.0288

In the unadjusted model, a 10-percentage-point increase in ZIP poverty is associated with approximately 13.1% higher odds of recorded closure within 72 hours.

After controlling for borough, complaint descriptor, year, month, weekday, and hour, the estimated relationship reverses.

With ZIP population added, a 10-percentage-point increase in ZIP poverty is associated with approximately 4.8% lower odds of recorded closure within 72 hours.

This reversal is the key analytical finding. The raw neighborhood comparison points in one direction, while the adjusted models point in the other.

The result illustrates why descriptive comparisons alone can be misleading when complaint composition, geography, and timing differ across neighborhoods.

⸻

3. Socioeconomic Measures Are Strongly Correlated

The ACS variables capture related dimensions of neighborhood socioeconomic status.

Observed correlations include:

* poverty and median household income: −0.829
* poverty and bachelor’s attainment: −0.728
* median household income and bachelor’s attainment: 0.885

Because these variables are highly correlated, their individual coefficients would be difficult to interpret if all were entered together and treated as independent effects.

The project therefore estimates poverty, income, and education in separate adjusted models.

⸻

4. The Adjusted Poverty Association Is Not Reproduced by Income or Education

Separate adjusted 72-hour models produce:

Predictor	Scale	Odds ratio	95% CI	p-value
Poverty rate	+10 percentage points	0.952	0.912–0.995	0.0288
Median household income	+$10,000	1.001	0.992–1.010	0.8786
Bachelor’s attainment	+10 percentage points	1.007	0.985–1.029	0.5347

Median household income and bachelor’s attainment are both centered near an odds ratio of 1, with confidence intervals spanning 1.

The evidence therefore does not support describing the result as a uniform socioeconomic gradient across all three measures. In these specifications, ZIP poverty shows the clearest adjusted association.

⸻

5. The Result Persists When Resolution Time Is Modeled Continuously

A binary 72-hour outcome loses information. A complaint closed in 73 hours and one closed much later are both assigned the same value.

The project therefore also models total resolution time using log(1 + resolution_hours).

Predictor	Scale	Estimated change in resolution time	95% CI	p-value
Poverty rate	+10 percentage points	+2.05%	+0.57% to +3.54%	0.0064
Median household income	+$10,000	+0.01%	−0.35% to +0.38%	0.9440
Bachelor’s attainment	+10 percentage points	−0.23%	−1.22% to +0.77%	0.6536

A 10-percentage-point increase in ZIP poverty is associated with approximately 2.05% longer recorded resolution time after adjustment.

Income and bachelor’s attainment again show estimates close to zero.

This sensitivity analysis indicates that the poverty result is not solely a consequence of converting resolution time into a 72-hour binary outcome.

⸻

6. The Poverty Association Is Nearly Identical at 24- and 72-Hour Thresholds

The project also tests whether the result depends on selecting 72 hours as the operational definition of timely closure.

Outcome	Odds ratio	95% CI	p-value
Closed within 24 hours	0.949	0.915–0.983	0.0037
Closed within 72 hours	0.952	0.912–0.995	0.0288

The estimates are strikingly similar.

A 10-percentage-point increase in ZIP poverty is associated with approximately:

* 5.1% lower odds of recorded closure within 24 hours
* 4.8% lower odds of recorded closure within 72 hours

The direction and magnitude of the adjusted poverty association therefore do not depend strongly on choosing one of these two operational thresholds.

⸻

Main Finding

The strongest conclusion from the analysis is:

Higher-poverty ZIP codes appear to have faster heat and hot-water complaint closure in the raw data, but that apparent advantage reverses after accounting for complaint scope, borough, timing, and ZIP population. In adjusted models, higher ZIP poverty is associated with modestly lower odds of timely recorded closure and modestly longer recorded resolution time.

The estimated effect is small rather than dramatic.

A 10-percentage-point increase in ZIP poverty corresponds to:

* 4.8% lower odds of closure within 72 hours
* 5.1% lower odds of closure within 24 hours
* 2.05% longer recorded resolution time

Median household income and bachelor’s attainment do not show comparable adjusted associations.

⸻

Why the Analytical Progression Matters

The project is designed to show not only a final regression result, but how exploratory findings changed the analysis.

The progression was:

1. Start with all closed NYC 311 complaints.
2. Observe that complaint categories have fundamentally different resolution processes.
3. Restrict the primary analysis to heat and hot-water complaints.
4. Observe an apparent raw advantage for higher-poverty ZIPs.
5. Add operational controls and find that the poverty association reverses.
6. Add ZIP population and observe that the adjusted relationship remains.
7. Examine socioeconomic correlations and identify strong multicollinearity.
8. Estimate poverty, income, and education separately rather than overinterpreting a highly collinear combined model.
9. Find that income and education do not reproduce the poverty result.
10. Model continuous resolution time and obtain a result in the same direction.
11. Change the operational threshold from 72 to 24 hours and obtain a nearly identical poverty estimate.

Each major result therefore informed either the next model or a robustness check.

⸻

Output Files

Tables

outputs/tables/
├── 01_sample_summary.csv
├── 02_poverty_quintile_summary.csv
├── 03_socioeconomic_correlations.csv
├── 04_poverty_model_progression.csv
├── 05_socioeconomic_72h_models.csv
├── 06_continuous_time_models.csv
├── 07_threshold_sensitivity.csv
└── 08_model_results_summary.csv

Figures

outputs/figures/
├── 01_poverty_quintile_72h.png
├── 02_poverty_model_progression.png
├── 03_socioeconomic_72h_comparison.png
├── 04_continuous_time_comparison.png
└── 05_threshold_sensitivity.png

The numbered outputs are intended to make the analytical progression visible without requiring the full pipeline to be rerun.

⸻

Repository Structure

nyc-311-resolution-analysis/
├── README.md
├── .gitignore
├── LICENSE
├── data/
│   ├── raw/
│   └── processed/
├── outputs/
│   ├── figures/
│   └── tables/
├── r/
│   ├── 00_download_311_api.R
│   ├── 00_download_acs_api.R
│   └── 01_heat_model_analysis.R
└── sql/
    ├── 00_create_schema.sql
    └── 01_clean_build_analysis_tables.sql

Raw and processed data are excluded from Git tracking because of file size. The repository instead contains scripts for retrieving the source data and reconstructing the analytical workflow.

⸻

Software

* PostgreSQL
* DBeaver
* R
* DBI
* RPostgres
* dplyr
* ggplot2
* broom
* sandwich
* lmtest

⸻

Limitations

This is an observational neighborhood-level analysis and does not establish causation.

Important limitations include:

* ACS socioeconomic characteristics are measured at the ZIP level rather than for individual complainants.
* A complaint occurring in a high-poverty ZIP does not imply that the complainant is personally low-income.
* Multiple complaints may refer to the same building or underlying heating incident.
* Recorded complaint closure does not necessarily establish that the underlying heating problem was fully remediated.
* Building age, landlord characteristics, housing-code history, inspector workload, weather severity, complaint severity, and duplicate complaints are not directly modeled.
* The same 2024 ACS neighborhood estimates are applied to complaints from both 2023 and 2024.
* Heat and hot-water complaints were selected during exploratory analysis rather than specified in advance.
* The analysis uses ZIP-level socioeconomic variation across 181 ZIPs, not 491,108 independent neighborhood observations.
* Statistical significance should not be confused with practical magnitude; the estimated poverty associations are modest.

⸻

Interpretation

The appropriate conclusion is an association statement rather than a causal claim:

After adjustment for measured complaint, geographic, temporal, and neighborhood factors, higher ZIP poverty is associated with somewhat slower recorded resolution of NYC heat and hot-water complaints.

The analysis does not establish that neighborhood poverty itself causes slower service.

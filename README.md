# Hourly Bike-Sharing Demand Analysis

An individual econometrics and data analysis project by **Yufei Sun**. The project examines how hourly rental patterns differ between working and non-working days after accounting for weather and seasonal variation.

**项目概览：** 使用Stata、Python和SQL完成数据审计、交互回归、聚类推断与时间留出评估，并提供只依赖Stata和输入CSV的单文件复现入口。

## At a glance

| Item | Scope |
|---|---|
| Input | 17,379 observed hourly records across 731 dates in 2011–2012 |
| Data audit | Unique date/hour keys; 165 absent hourly slots, not imputed as zero demand |
| Main model | Log-linear OLS with weather, month and year controls, plus hour-by-working-day interactions |
| Inference | Date-clustered standard errors; complete-day and seven-day block sensitivity checks |
| Evaluation | 15,211 training records and 2,168 held-out Q4 2012 records |
| Reproduction | One Stata do-file; built-in commands only, Stata 16+ |

## Main findings

- Working and non-working days have different hourly profiles; the interaction terms were jointly significant (F(23,730) = 310.67, p < 0.001).
- On the fixed Q4 2012 holdout, the interaction model reduced MAE from **83.27 to 49.50 rentals/hour**, a **40.6% reduction** relative to the regression without interactions. Its RMSE was 80.60 and WAPE was 22.58%.
- Rain/snow was associated with a **45.6% lower conditional geometric mean** than clear or partly cloudy weather, controlling for the specified covariates.

The holdout uses observed weather, so this is historical conditional prediction, not an operational forecast with advance weather information. The analysis establishes conditional associations, not causal effects or realized business savings. System-level rental counts do not identify station-level inventory or unmet demand.

## Selected figures

![Observed hourly demand by day type](figures/hourly-demand.png)

![Conditional working-day differences by hour](figures/working-day-differences.png)

## Run the complete Stata analysis

Place `final_project_submission.do` and `bike_regression.csv` in the same working directory. In Stata 16 or later:

```stata
do "final_project_submission.do"
```

The single file performs the data checks, descriptive statistics, M1–M4 regressions, joint tests, hourly contrasts, temporal holdout evaluation, five tables, and two figures. It writes results to `stata_submission_results/`. No Python, SQLite, Stata add-ons, or precomputed regression results are required for this workflow.

The single-file run was verified against the original analysis on 9 December 2026: 336 coefficient rows, 104 conditional contrasts, predictions, metrics, five tables, and two figure datasets matched. Evidence is retained under [verification/](verification/). The original analysis also used NumPy to independently check regression coefficients, cluster-robust standard errors and predictions.

## Optional SQL audit

```bash
python audit.py
```

This standard-library-only script loads the CSV into an in-memory SQLite database and executes [audit.sql](audit.sql), checking sample coverage, hourly profiles, duplicates, weather coverage and the temporal split. It does not modify the input CSV.

## Files

- [Research report](reports/bike-sharing-demand-report.pdf)
- [Single-file Stata reproduction](final_project_submission.do)
- [Input data](bike_regression.csv) and [variable dictionary](bike-variable-dictionary.csv)
- [Sources and data transformations](DATA_SOURCES.md)
- [Recorded numerical verification](verification/verification.json)

AI-assisted development and the validation process are described in the report. This is an individual course project, not a deployed fleet dispatch system.

## Portfolio verification

The standalone project was rerun on **11 December 2026**. [Verification record](verification/portfolio-reproduction-2026-12-11.json) contains the matched table checks and runtime details. Original inputs were not modified.

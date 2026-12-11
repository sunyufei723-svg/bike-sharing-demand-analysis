# Data Sources and Transformations

## Original dataset

Fanaee-T, H. (2013). **Bike Sharing**. UCI Machine Learning Repository. https://doi.org/10.24432/C5W894 . The dataset is distributed under **CC BY 4.0**: https://creativecommons.org/licenses/by/4.0/ . Original data describe Capital Bikeshare system rentals and weather in 2011–2012.

## Included analytical CSV

`bike_regression.csv` is the course-provided analytical version, with 17,379 observed hourly records. Source checking against the UCI archive found the record IDs, dates, hours, rentals, working-day flags, raw weather, normalized temperature and wind speed to agree. The recorded comparison is in `verification/source_verification.json`.

The course version renames variables, combines original weather categories 3 and 4, expresses humidity in percentage points, and includes derived log-rental, squared-temperature, and complete-day fields. Definitions are preserved in `bike-variable-dictionary.csv` and checked in the Stata script. Normalized temperature is not interpreted directly as Celsius.

The CSV has no blank cells, but its date/hour grid has 165 unrecorded slots. These are not filled with zero rentals. This repository includes no personal rider data or station-level records.

The source dataset's attribution and license apply to the included data. No separate blanket license is asserted for unrelated third-party material.

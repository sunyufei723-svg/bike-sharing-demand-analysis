-- name: sample_coverage
SELECT COUNT(*) AS observed_hours, COUNT(DISTINCT date_id) AS observed_days,
       24 * COUNT(DISTINCT date_id) - COUNT(*) AS absent_hour_slots,
       MIN(date) AS first_date, MAX(date) AS last_date
FROM rentals;

-- name: daily_coverage
SELECT hours_observed, COUNT(*) AS days
FROM (SELECT date_id, COUNT(*) AS hours_observed FROM rentals GROUP BY date_id)
GROUP BY hours_observed ORDER BY hours_observed;

-- name: hourly_profile
SELECT workingday, hour, COUNT(*) AS observations, AVG(rental_count) AS mean_rentals
FROM rentals GROUP BY workingday, hour ORDER BY workingday, hour;

-- name: weather_coverage
SELECT weather, COUNT(*) AS hours, COUNT(DISTINCT date_id) AS days,
       AVG(rental_count) AS mean_rentals
FROM rentals GROUP BY weather ORDER BY weather;

-- name: duplicate_keys
SELECT date_id, hour, COUNT(*) AS copies FROM rentals
GROUP BY date_id, hour HAVING COUNT(*) > 1;

-- name: temporal_split
SELECT CASE WHEN date < '2012-10-01' THEN 'train' ELSE 'test' END AS split,
       COUNT(*) AS observations, COUNT(DISTINCT date_id) AS days,
       MIN(date) AS first_date, MAX(date) AS last_date
FROM rentals GROUP BY split ORDER BY split;

-- Project 1 — SQL layer (PostgreSQL)
-- Synthetic data only: general mechanical-company warehouse, built from scratch.
-- No real PWM / Browns data. Load the CSVs from files/project-1-data/ first
-- (Dim_Part, Dim_Location, Dim_Date, Fact_InventorySnapshot, Fact_Intake,
--  Fact_Triage, Fact_KeptStock), then run the queries below.
-- Run in VS Code with PostgreSQL Explorer: Ctrl+A, Ctrl+Shift+P,
-- "PostgreSQL: Run Query". Never F5.

-- ---------- Schema ----------
CREATE TABLE IF NOT EXISTS dim_part (
    part_key    INT PRIMARY KEY,
    part_number TEXT,
    part_name   TEXT,
    category    TEXT,
    unit_cost   NUMERIC(10,2),
    unit_price  NUMERIC(10,2),
    supplier    TEXT
);

CREATE TABLE IF NOT EXISTS dim_location (
    location_key  INT PRIMARY KEY,
    location_code TEXT,
    location_type TEXT,
    zone          TEXT
);

CREATE TABLE IF NOT EXISTS dim_date (
    date_key  INT PRIMARY KEY,
    date      DATE,
    year      INT,
    month     INT,
    month_name TEXT,
    quarter   INT,
    week      INT,
    day_of_week TEXT
);

CREATE TABLE IF NOT EXISTS fact_inventory_snapshot (
    date_key     INT REFERENCES dim_date(date_key),
    part_key     INT REFERENCES dim_part(part_key),
    location_key INT REFERENCES dim_location(location_key),
    qty_on_hand  INT,
    qty_reserved INT,
    unit_cost    NUMERIC(10,2)
);

CREATE TABLE IF NOT EXISTS fact_intake (
    intake_id      TEXT PRIMARY KEY,
    date_key       INT REFERENCES dim_date(date_key),
    date_received  TEXT,  -- mixed formats on purpose: ISO + MM/DD/YYYY, clean in Power Query
    part_key       INT REFERENCES dim_part(part_key),
    source         TEXT,  -- Courier delivery / Jobsite return
    reference      TEXT,  -- PO-##### / JOB-####
    qty            INT,
    condition      TEXT,  -- New / Used / Damaged / blank
    received_by    TEXT
);

CREATE TABLE IF NOT EXISTS fact_triage (
    intake_id    TEXT PRIMARY KEY REFERENCES fact_intake(intake_id),
    date_key     INT REFERENCES dim_date(date_key),
    decision     TEXT,  -- Return to merchant / Keep in warehouse / blank = awaiting
    decided_by   TEXT,
    decided_date DATE,
    reason       TEXT
);

CREATE TABLE IF NOT EXISTS fact_kept_stock (
    intake_id    TEXT REFERENCES fact_intake(intake_id),
    part_key     INT REFERENCES dim_part(part_key),
    location_key INT REFERENCES dim_location(location_key),
    qty_kept     INT,
    date_key     INT REFERENCES dim_date(date_key),
    stored_by    TEXT
);

-- ---------- Q1. Intake by source, by month ----------
-- What is arriving, and from where?
SELECT
    d.year,
    d.month,
    i.source,
    COUNT(*) AS intakes,
    SUM(i.qty) AS total_qty
FROM fact_intake i
JOIN dim_date d
    ON d.date_key = i.date_key
GROUP BY
    d.year,
    d.month,
    i.source
ORDER BY
    d.year,
    d.month,
    i.source;

-- ---------- Q2. Awaiting triage, with wait days ----------
-- What is still awaiting a return-or-keep decision, and how long has it waited?
SELECT
    i.intake_id,
    i.date_received,
    p.part_name,
    i.source,
    i.qty,
    CURRENT_DATE - d.date AS days_waiting
FROM fact_intake i
JOIN fact_triage t
    ON t.intake_id = i.intake_id
JOIN dim_part p
    ON p.part_key = i.part_key
JOIN dim_date d
    ON d.date_key = i.date_key
WHERE t.decision IS NULL
   OR t.decision = ''
ORDER BY days_waiting DESC;

-- ---------- Q3. Unlocated kept items ----------
-- Kept parts with no location code. Target: zero.
SELECT
    k.intake_id,
    p.part_name,
    k.qty_kept,
    d.date AS date_stored,
    k.stored_by
FROM fact_kept_stock k
JOIN dim_part p
    ON p.part_key = k.part_key
JOIN dim_date d
    ON d.date_key = k.date_key
WHERE k.location_key IS NULL
ORDER BY d.date;

-- ---------- Q4. Value returned to merchant vs kept ----------
-- How much value goes back to merchants vs stays in the warehouse?
SELECT
    t.decision,
    COUNT(*) AS intakes,
    SUM(i.qty * p.unit_cost) AS total_value
FROM fact_triage t
JOIN fact_intake i
    ON i.intake_id = t.intake_id
JOIN dim_part p
    ON p.part_key = i.part_key
WHERE t.decision <> ''
GROUP BY t.decision
ORDER BY total_value DESC;

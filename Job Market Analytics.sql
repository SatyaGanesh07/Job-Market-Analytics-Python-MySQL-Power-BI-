CREATE DATABASE IF NOT EXISTS Data_Analyst_job_db;

USE Data_Analyst_job_db;

-- ============================================================
-- RAW TABLE
-- ============================================================

CREATE TABLE IF NOT EXISTS raw_jobs (
    raw_id        INT           AUTO_INCREMENT PRIMARY KEY,
    role_category VARCHAR(100),
    job_title     VARCHAR(255),
    company_name  VARCHAR(255),
    location      VARCHAR(255),
    experience    VARCHAR(100),
    salary        VARCHAR(255),
    skills_raw    TEXT,
    work_mode     VARCHAR(50),
    posted_date   VARCHAR(100),
    scraped_date  DATE,
    source_url    TEXT,
    created_at    TIMESTAMP     DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY unique_source_url (source_url(255))
);


-- ============================================================
-- STAGING TABLE
-- ============================================================

DROP TABLE IF EXISTS stg_jobs;

CREATE TABLE stg_jobs AS

SELECT
    raw_id,
    TRIM(role_category)  AS role_category,
    TRIM(job_title)      AS job_title,
    TRIM(company_name)   AS company_name,

    -- =========================================================
    -- LOCATION : full original value, no parsing
    -- Parsing happens only in CLN layer
    -- =========================================================
    TRIM(location)       AS location,

    -- =========================================================
    -- EXPERIENCE MIN
    -- [[:space:]]* handles "0 -5 yrs" and "0-2yrs" both
    -- =========================================================
    CASE
        WHEN LOWER(experience) LIKE '%fresher%'
            THEN 0
        WHEN experience REGEXP '[0-9]+[[:space:]]*-[[:space:]]*[0-9]+'
            THEN CAST(
                REGEXP_SUBSTR(experience, '[0-9]+')
                AS UNSIGNED)
        ELSE NULL
    END AS experience_min,

    -- =========================================================
    -- EXPERIENCE MAX
    -- =========================================================
    CASE
        WHEN LOWER(experience) LIKE '%fresher%'
            THEN 0
        WHEN experience REGEXP '[0-9]+[[:space:]]*-[[:space:]]*[0-9]+'
            THEN CAST(
                REGEXP_SUBSTR(experience, '[0-9]+', 1, 2)
                AS UNSIGNED)
        ELSE NULL
    END AS experience_max,

    -- =========================================================
    -- SALARY MIN
    -- REPLACE handles "50,000" → "50000"
    -- > 1000 means rupees → divide by 100000 to get LPA
    -- =========================================================
    CASE
        WHEN LOWER(salary) LIKE '%not disclosed%'
            THEN NULL
        WHEN salary REGEXP '[0-9]'
            THEN
                CASE
                    WHEN CAST(
                            REPLACE(
                                REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?'),
                                ',', ''
                            ) AS DECIMAL(10,2)
                         ) > 1000
                    THEN ROUND(
                            CAST(
                                REPLACE(
                                    REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?'),
                                    ',', ''
                                ) AS DECIMAL(10,2)
                            ) / 100000,
                         2)
                    ELSE
                        CAST(
                            REPLACE(
                                REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?'),
                                ',', ''
                            ) AS DECIMAL(10,2)
                        )
                END
        ELSE NULL
    END AS salary_min,

    -- =========================================================
    -- SALARY MAX
    -- Same logic, second number (occurrence = 2)
    -- =========================================================
    CASE
        WHEN LOWER(salary) LIKE '%not disclosed%'
            THEN NULL
        WHEN salary REGEXP '[0-9]+[^0-9]+[0-9]+'
            THEN
                CASE
                    WHEN CAST(
                            REPLACE(
                                REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?', 1, 2),
                                ',', ''
                            ) AS DECIMAL(10,2)
                         ) > 1000
                    THEN ROUND(
                            CAST(
                                REPLACE(
                                    REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?', 1, 2),
                                    ',', '') AS DECIMAL(10,2)
                            ) / 100000,2)
                    ELSE
                        CAST(REPLACE(
                                REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?', 1, 2),
                                ',', '') AS DECIMAL(10,2))END
        WHEN salary REGEXP '[0-9]'
            THEN CASE
                    WHEN CAST(REPLACE(REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?'),',', ''
                            ) AS DECIMAL(10,2)) > 1000
                    THEN ROUND(
                            CAST(
                                REPLACE(
                                    REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?'),
                                    ',', '') AS DECIMAL(10,2)) / 100000,2)
                    ELSE
                        CAST(REPLACE(REGEXP_SUBSTR(salary, '[0-9]+(\.[0-9]+)?'),',', ''
                            ) AS DECIMAL(10,2))
                END
        ELSE NULL
    END AS salary_max,
    
    -- WORK MODE
    CASE
        WHEN LOWER(work_mode) LIKE '%remote%' THEN 'Remote'
        WHEN LOWER(work_mode) LIKE '%hybrid%' THEN 'Hybrid'
        ELSE 'On-site'
    END AS work_mode,

    TRIM(skills_raw)  AS skills,
    posted_date,
    scraped_date,
    source_url

FROM raw_jobs;


-- ============================================================
-- DATA QUALITY CHECKS
-- Column names match stg_jobs exactly
-- ============================================================

-- CHECK 1 : NULL CHECKS
SELECT
    COUNT(CASE WHEN role_category  IS NULL THEN 1 END) AS role_nulls,
    COUNT(CASE WHEN job_title      IS NULL THEN 1 END) AS job_title_nulls,
    COUNT(CASE WHEN company_name   IS NULL THEN 1 END) AS company_nulls,
    COUNT(CASE WHEN location_raw       IS NULL THEN 1 END) AS location_nulls,
    COUNT(CASE WHEN experience_min IS NULL THEN 1 END) AS exp_min_nulls,
    COUNT(CASE WHEN experience_max IS NULL THEN 1 END) AS exp_max_nulls,
    COUNT(CASE WHEN salary_min_lpa    IS NULL THEN 1 END) AS salary_min_nulls,
    COUNT(CASE WHEN salary_max_lpa     IS NULL THEN 1 END) AS salary_max_nulls,
    COUNT(CASE WHEN skills         IS NULL THEN 1 END) AS skills_nulls,
    COUNT(CASE WHEN work_mode      IS NULL THEN 1 END) AS work_mode_nulls,
    COUNT(CASE WHEN source_url     IS NULL THEN 1 END) AS source_url_nulls
FROM cln_jobs;
select * from cln_jobs;

-- CHECK 2 : DUPLICATES
SELECT
    source_url,
    COUNT(*) AS duplicate_count
FROM stg_jobs
GROUP BY source_url
HAVING COUNT(*) > 1;

-- CHECK 3 : INVALID EXPERIENCE
SELECT *
FROM stg_jobs
WHERE experience_min < 0
   OR experience_max > 30;

-- CHECK 4 : INVALID SALARY
SELECT *
FROM stg_jobs
WHERE salary_min < 0
   OR salary_max > 100;

-- CHECK 5 : SALARY MIN > MAX
SELECT
    raw_id,
    job_title,
    company_name,
    salary_min,
    salary_max
FROM stg_jobs
WHERE salary_min > salary_max;

-- CHECK 6 : EXPERIENCE MIN > MAX
SELECT
    raw_id,
    job_title,
    experience_min,
    experience_max
FROM stg_jobs
WHERE experience_min > experience_max;

-- CHECK 7 : SALARY DISCLOSURE RATE
SELECT
    role_category,
    COUNT(*)                                            AS total_jobs,
    COUNT(salary_min)                                   AS salary_disclosed,
    COUNT(*) - COUNT(salary_min)                        AS not_disclosed,
    ROUND(COUNT(salary_min) * 100.0 / COUNT(*), 1)     AS pct_disclosed
FROM stg_jobs
GROUP BY role_category;

-- CHECK 8 : ROLE CATEGORY VALUES
SELECT
    role_category,
    COUNT(*) AS job_count
FROM stg_jobs
GROUP BY role_category
ORDER BY job_count DESC;

-- CHECK 9 : WORK MODE VALUES
SELECT
    work_mode,
    COUNT(*) AS job_count
FROM stg_jobs
GROUP BY work_mode
ORDER BY job_count DESC;

-- CHECK 10 : LOCATION SANITY
-- STG must preserve all 127 unique locations from raw
SELECT
    COUNT(DISTINCT location) AS unique_locations_stg
FROM stg_jobs;
-- Must = 127

-- CHECK 11 : ROW COUNT ACROSS LAYERS
SELECT 'raw_jobs' AS layer, COUNT(*) AS total FROM raw_jobs
UNION ALL
SELECT 'stg_jobs',          COUNT(*) FROM stg_jobs;


-- ============================================================
-- CLEAN TABLE
-- Location parsed HERE for the first time
-- ============================================================

DROP TABLE IF EXISTS cln_jobs;

CREATE TABLE cln_jobs AS

WITH fixed AS (

    SELECT *,
        -- SALARY SWAP FIX
        CASE
            WHEN salary_min IS NULL               THEN salary_min
            WHEN salary_max IS NULL               THEN salary_min
            WHEN salary_min > salary_max          THEN salary_max
            ELSE salary_min
        END AS salary_min_fixed,

        CASE
            WHEN salary_min IS NULL               THEN salary_max
            WHEN salary_max IS NULL               THEN salary_max
            WHEN salary_min > salary_max          THEN salary_min
            ELSE salary_max
        END AS salary_max_fixed,
        -- EXPERIENCE SWAP FIX
        CASE
            WHEN experience_min IS NULL           THEN experience_min
            WHEN experience_max IS NULL           THEN experience_max
            WHEN experience_min > experience_max  THEN experience_max
            ELSE experience_min
        END AS exp_min_fixed,

        CASE
            WHEN experience_min IS NULL           THEN experience_max
            WHEN experience_max IS NULL           THEN experience_max
            WHEN experience_min > experience_max  THEN experience_min
            ELSE experience_max
        END AS exp_max_fixed
    FROM stg_jobs
),
dedup AS (SELECT *,ROW_NUMBER() OVER (PARTITION BY COALESCE(source_url,
                CONCAT(job_title, company_name, scraped_date)
            )ORDER BY raw_id DESC) AS rn FROM fixed
)
SELECT
    raw_id,
    role_category,
    TRIM(job_title)    AS job_title,
    TRIM(company_name) AS company_name,
    -- LOCATION RAW : full original kept for reference
    location           AS location_raw,

    -- PRIMARY CITY EXTRACTION
    --
    -- STEP 1 : strip "Hybrid - " or "Remote - " prefix
    --   "Hybrid - Hyderabad, Bengaluru" → "Hyderabad, Bengaluru"
    --
    -- STEP 2 : take first segment before first comma
    --   "Hyderabad, Bengaluru"          → "Hyderabad"
    --
    -- STEP 3 : strip parenthetical area info
    --   "Noida(Sector 132)"             → "Noida"
    --   "Hyderabad(HITEC City)"         → "Hyderabad"
    --   "Mumbai (All Areas)"            → "Mumbai"
    -- =========================================================
    CASE
        WHEN TRIM(REGEXP_REPLACE(
                    SUBSTRING_INDEX(
                        REGEXP_REPLACE(
                            COALESCE(location, ''),
                            '^(Hybrid|Remote)[[:space:]]*-[[:space:]]*',''),',', 1),
                    '[[:space:]]*\\([^)]*\\)','')
             ) IN ('Nigeria', 'India', 'Canada', 'Remote', '')
            THEN 'Unknown'
        WHEN location IS NULL
            THEN 'Unknown'
        ELSE
            TRIM(REGEXP_REPLACE(
                    SUBSTRING_INDEX(
                        REGEXP_REPLACE(
                            COALESCE(location, ''),
                            '^(Hybrid|Remote)[[:space:]]*-[[:space:]]*',''),',', 1),
                    '[[:space:]]*\\([^)]*\\)','')
            )
    END AS primary_city,
    
    -- IS MULTI CITY
    CASE
        WHEN REGEXP_REPLACE(
                COALESCE(location, ''),'^(Hybrid|Remote)[[:space:]]*-[[:space:]]*',''
             ) LIKE '%,%'
        THEN 'Yes'
        ELSE 'No'
    END AS is_multi_city,
    -- EXPERIENCE
    CASE
        WHEN exp_min_fixed < 0 OR exp_min_fixed > 30 THEN NULL
        ELSE exp_min_fixed
    END AS experience_min,

    CASE
        WHEN exp_max_fixed < 0 OR exp_max_fixed > 30 THEN NULL
        ELSE exp_max_fixed
    END AS experience_max,

    -- YOUR BANDS : 0-2 Fresher, 3-6 Mid, 7+ Senior
    CASE
        WHEN exp_min_fixed IS NULL  THEN 'Not Specified'
        WHEN exp_min_fixed <= 2     THEN 'Fresher (0-2)'
        WHEN exp_min_fixed <= 6     THEN 'Mid (3-6)'
        ELSE                             'Senior (7+)'
    END AS experience_band,
    -- SALARY
    CASE
        WHEN salary_min_fixed <= 0
          OR salary_min_fixed > 100 THEN NULL
        ELSE salary_min_fixed
    END AS salary_min_lpa,

    CASE
        WHEN salary_max_fixed <= 0
          OR salary_max_fixed > 100 THEN NULL
        ELSE salary_max_fixed
    END AS salary_max_lpa,

    CASE
        WHEN salary_min_fixed IS NOT NULL
         AND salary_max_fixed IS NOT NULL
        THEN ROUND((salary_min_fixed + salary_max_fixed) / 2, 2)
        ELSE NULL
    END AS salary_avg_lpa,

    CASE
        WHEN salary_min_fixed IS NULL  THEN 'Not Disclosed'
        WHEN salary_min_fixed < 4      THEN 'Below 4 LPA'
        WHEN salary_min_fixed <= 6     THEN '4-6 LPA'
        WHEN salary_min_fixed <= 10    THEN '6-10 LPA'
        ELSE                                '10+ LPA'
    END AS salary_band,

    CASE
        WHEN salary_min_fixed IS NULL THEN 'No'
        ELSE                               'Yes'
    END AS salary_disclosed,
    
    -- SKILLS : kept as-is
    
    skills,
    work_mode,
    posted_date,
    scraped_date,
    source_url
FROM dedup
WHERE rn = 1;

select * from cln_jobs;



-- ============================================================
-- HANDLE NULLS DIRECTLY IN CLN TABLE

-- ============================================================
-- 1. COMPANY NULL → DELETE (1 row)
-- No company name = no useful information

DELETE FROM cln_jobs
WHERE company_name IS NULL
   OR TRIM(company_name) = '';
   
-- ============================================================
-- 2. LOCATION NULL → 'Unknown' (12 rows)
-- Standard categorical null handling

UPDATE cln_jobs
SET
    primary_city  = 'Unknown',
    is_multi_city = 'No'
WHERE primary_city IS NULL
   OR TRIM(primary_city) = '';


-- ============================================================
-- 3. EXPERIENCE NULL → KEEP AS NULL (17 rows)
-- experience_band already handles display as 'Not Specified'
-- Do NOT fabricate numbers
-- This is already handled in your CLN CREATE via CASE WHEN
-- Just verify it is correct
-- ============================================================

SELECT
    experience_min,
    experience_max,
    experience_band
FROM cln_jobs
WHERE experience_min IS NULL
LIMIT 5;

-- experience_band should already show 'Not Specified'
-- If not, fix it :

UPDATE cln_jobs
SET experience_band = 'Not Specified'
WHERE experience_min IS NULL
   OR experience_max IS NULL;


-- ============================================================
-- 4. SALARY NULL → KEEP AS NULL IN SQL
-- salary_disclosed = 'No' already flags these rows
-- Handle display only in Power BI (not here)
-- ============================================================

-- Just verify your flag is correct
SELECT
    COUNT(*)                                        AS total,
    SUM(CASE WHEN salary_disclosed = 'No'
             THEN 1 ELSE 0 END)                    AS not_disclosed,
    SUM(CASE WHEN salary_disclosed = 'Yes'
             THEN 1 ELSE 0 END)                    AS disclosed
FROM cln_jobs;


-- ============================================================
-- FINAL VERIFY AFTER ALL UPDATES
-- ============================================================

SELECT
    COUNT(CASE WHEN company_name   IS NULL THEN 1 END) AS company_nulls,
    COUNT(CASE WHEN primary_city   IS NULL THEN 1 END) AS city_nulls,
    COUNT(CASE WHEN experience_min IS NULL THEN 1 END) AS exp_nulls,
    COUNT(CASE WHEN salary_min_lpa IS NULL THEN 1 END) AS salary_nulls
FROM cln_jobs;

-- EXPECTED AFTER FIXES :
-- company_nulls  = 0   (deleted)
-- city_nulls     = 0   (updated to Unknown)
-- exp_nulls      = 17  (kept as NULL — honest)
-- salary_nulls   = ~507 (kept as NULL — honest)

-- ============================================================
-- VERIFY CLN
-- ============================================================

SELECT 'raw_jobs' AS layer, COUNT(*) AS total FROM raw_jobs
UNION ALL
SELECT 'stg_jobs',          COUNT(*) FROM stg_jobs
UNION ALL
SELECT 'cln_jobs',          COUNT(*) FROM cln_jobs;

-- Sample check
SELECT
    location_raw,
    primary_city,
    is_multi_city,
    work_mode
FROM cln_jobs
LIMIT 30;

-- City distribution
SELECT
    primary_city,
    COUNT(*) AS job_count
FROM cln_jobs
GROUP BY primary_city
ORDER BY job_count DESC;

-- ----------------------------------------
-- INSIGHTS 
-- ---------------------------------

-- INSIGHT 1 : WHICH ROLE HAS HIGHEST AVERAGE SALARY?
SELECT
    role_category,
    ROUND(AVG(salary_avg_lpa), 2) AS avg_salary_lpa
FROM cln_jobs
WHERE salary_avg_lpa IS NOT NULL
GROUP BY role_category
ORDER BY avg_salary_lpa DESC;

-- DA = 19.92 ,DA = 5.52 , DE = 4.54

-- INSIGHT 2 : TOP HIRING CITIES

SELECT
    primary_city,
    COUNT(*) AS total_jobs
FROM cln_jobs
GROUP BY primary_city
ORDER BY total_jobs DESC
LIMIT 10; 
-- hyd 215,bengaluru 111,pune 41,unknown 34,Gurugram 26 , chenni 23 ,mumbai 22

-- INSIGHT 3 : WHICH ROLE HIRES MOST FRESHERS?

SELECT
    role_category,
    COUNT(*) AS fresher_jobs
FROM cln_jobs
WHERE experience_band = 'Fresher (0-2)'
GROUP BY role_category
ORDER BY fresher_jobs DESC; -- DA 82 ,DE 35 , DS 28 

-- INSIGHT 4 : SALARY DISCLOSURE PERCENTAGE
SELECT
    ROUND(
        COUNT(salary_avg_lpa) * 100.0 / COUNT(*),
        2
    ) AS salary_disclosure_pct
FROM cln_jobs;

-- INSIGHT 5 : TOP HIRING COMPANIES
SELECT
    company_name,
    COUNT(*) AS total_jobs
FROM cln_jobs
GROUP BY company_name
ORDER BY total_jobs DESC
LIMIT 10; -- Accenture 70, TCS 46 , Benvymed Helthcare pvt 40 , CGI 15, IBM 14 ,Infosys 10 , s&p 7

-- INSIGHT 6 : WORK MODE DISTRIBUTION

SELECT
    work_mode,
    COUNT(*) AS total_jobs,
    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM cln_jobs),
        2
    ) AS pct
FROM cln_jobs
GROUP BY work_mode
ORDER BY total_jobs DESC; -- onsite 497 , hybrid 84 , remote 19

-- INSIGHT 7 : WHICH CITY OFFERS HIGHEST SALARY?

SELECT
    primary_city,
    ROUND(AVG(salary_avg_lpa), 2) AS avg_salary_lpa,
    COUNT(*) AS total_jobs
FROM cln_jobs
WHERE salary_avg_lpa IS NOT NULL
GROUP BY primary_city
HAVING COUNT(*) >= 5
ORDER BY avg_salary_lpa DESC; -- hyd 10 lpa- 10 jobs , bengaluru 8.43 - 5jobs


-- INSIGHT 8 : EXPERIENCE DEMAND DISTRIBUTION

SELECT
    experience_band,
    COUNT(*) AS total_jobs
FROM cln_jobs
GROUP BY experience_band
ORDER BY total_jobs DESC; -- mid 346,fresher 145 , senior 97 , not specified 16

-- INSIGHT 9 : WHICH ROLE HAS MOST HYBRID JOBS?
SELECT
    role_category,
    COUNT(*) AS hybrid_jobs
FROM cln_jobs
WHERE work_mode = 'Hybrid'
GROUP BY role_category
ORDER BY hybrid_jobs DESC; -- DS 40 ,DA 31 , DE 13 

-- INSIGHT 10 : HIGH PAYING JOBS

SELECT
    job_title,
    company_name,
    primary_city,
    salary_avg_lpa
FROM cln_jobs
WHERE salary_avg_lpa >= 20
ORDER BY salary_avg_lpa DESC; -- DS hyd 33.75 ,DS unkown , 27.50 , DS bengaluru 25

-- INSIGHT 11 : SALARY GROWTH BY EXPERIENCE

SELECT
    experience_band,
    ROUND(AVG(salary_avg_lpa), 2) AS avg_salary_lpa
FROM cln_jobs
WHERE salary_avg_lpa IS NOT NULL
GROUP BY experience_band
ORDER BY avg_salary_lpa; -- frsher 4.56 , mid 11.42 , senior 11.92


-- INSIGHT 12 : ROLE-WISE SALARY TRANSPARENCY

SELECT
    role_category,
    ROUND(
        COUNT(salary_avg_lpa) * 100.0 / COUNT(*),
        2
    ) AS salary_disclosure_pct
FROM cln_jobs
GROUP BY role_category
ORDER BY salary_disclosure_pct DESC;  


-- ============================================================
-- INSIGHT 13 : MULTI-CITY HIRING TREND
-- Business Goal:
-- Measure distributed hiring patterns
-- ============================================================

SELECT
    is_multi_city,
    COUNT(*) AS total_jobs 
FROM cln_jobs
GROUP BY is_multi_city;

SELECT
    COUNT(*) AS total_jobs 
FROM cln_jobs
GROUP BY is_multi_city;
-- ============================================================
-- INSIGHT 14 : TOP CITIES FOR FRESHERS
-- Business Goal:
-- Find best cities for entry-level opportunities
-- ============================================================

SELECT
    primary_city,
    COUNT(*) AS fresher_jobs
FROM cln_jobs
WHERE experience_band = 'Fresher (0-2)'
GROUP BY primary_city
ORDER BY fresher_jobs DESC
LIMIT 5; -- hyd 35 ,bengaluru 30 , gurugram 15 , pune 12 , mumbai 9


-- ============================================================
-- INSIGHT 15 : ROLE-WISE REMOTE WORK ADOPTION
-- Business Goal:
-- Compare remote work adoption across roles
-- ============================================================

SELECT
    role_category,
    ROUND(
        SUM(
            CASE
                WHEN work_mode = 'Remote'
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS remote_pct
FROM cln_jobs
GROUP BY role_category
ORDER BY remote_pct DESC; -- DS 5.50 ,DA 3.50 , DE 0.50

-- 3. Which role has the highest fresher opportunities?
SELECT
    role_category,
    COUNT(*) AS fresher_jobs
FROM cln_jobs
WHERE experience_band = 'Fresher (0-2)'
GROUP BY role_category
ORDER BY fresher_jobs DESC; --  DA 82 , DE 35 , DS 28



-- ============================================================
-- INSIGHT 1 (BASIC)
-- Q : How many jobs are posted per role?
-- ============================================================

SELECT
    role_category,
    COUNT(*)        AS total_jobs
FROM cln_jobs
GROUP BY role_category
ORDER BY total_jobs DESC; -- all are 200


-- ============================================================
-- INSIGHT 7 (INTERMEDIATE)
-- Q : For each city, which role has the most openings?
--     Show top 5 cities only.
-- ============================================================

WITH city_role AS (
    SELECT
        primary_city,
        role_category,
        COUNT(*)        AS job_count,
        RANK() OVER (
            PARTITION BY primary_city
            ORDER BY COUNT(*) DESC
        )               AS rnk
    FROM cln_jobs
    WHERE primary_city != 'Unknown'
    GROUP BY primary_city, role_category
),
top_cities AS (
    SELECT primary_city
    FROM cln_jobs
    WHERE primary_city != 'Unknown'
    GROUP BY primary_city
    ORDER BY COUNT(*) DESC
    LIMIT 5
)
SELECT
    cr.primary_city,
    cr.role_category    AS top_role,
    cr.job_count
FROM city_role cr
JOIN top_cities tc ON cr.primary_city = tc.primary_city
WHERE cr.rnk = 1
ORDER BY cr.job_count DESC; 

-- hyd - DE - 96, Bengaluru - DS - 39 , Pune DA 22 , Gurugram DA 14 , Chennai DS 13 


-- ============================================================
-- INSIGHT 8 (INTERMEDIATE)
-- Q : Salary band distribution — how many jobs fall
--     in each salary bucket per role?
-- ============================================================

SELECT
    role_category,
    salary_band,
    COUNT(*)            AS job_count
FROM cln_jobs
GROUP BY role_category, salary_band
ORDER BY role_category,
    CASE salary_band
        WHEN 'Not Disclosed' THEN 1
        WHEN 'Below 4 LPA'   THEN 2
        WHEN '4-6 LPA'       THEN 3
        WHEN '6-10 LPA'      THEN 4
        WHEN '10+ LPA'       THEN 5
    END; 

-- ============================================================
-- INSIGHT 9 (ADVANCED)
-- Q : What are the top 15 most in-demand skills
--     across all roles?
--     Skills column is comma-separated — needs splitting.
-- ============================================================


WITH RECURSIVE skill_split AS (
    SELECT
        raw_id,
        role_category,
        TRIM(SUBSTRING_INDEX(skills, ',', 1))       AS skill,
        IF(
            LOCATE(',', skills) > 0,
            SUBSTRING(skills, LOCATE(',', skills) + 1),
            NULL
        )                                           AS remaining
    FROM cln_jobs
    WHERE skills IS NOT NULL
      AND TRIM(skills) != ''

    UNION ALL

    -- recursive : next skill
    SELECT
        raw_id,
        role_category,
        TRIM(SUBSTRING_INDEX(remaining, ',', 1)),
        IF(
            LOCATE(',', remaining) > 0,
            SUBSTRING(remaining, LOCATE(',', remaining) + 1),
            NULL
        )
    FROM skill_split
    WHERE remaining IS NOT NULL
)

SELECT
    LOWER(skill)        AS skill_name,
    COUNT(*)            AS demand_count,
    COUNT(DISTINCT role_category)   AS roles_needing_it
FROM skill_split
WHERE TRIM(skill) != ''
GROUP BY LOWER(skill)
ORDER BY demand_count DESC
LIMIT 15;



--  Which role + city + work mode combination offers the best average salary?
--     Rank them. Only where salary is disclosed
--     and at least 2 jobs exist for that combination.


WITH combo AS (
    SELECT
        role_category,primary_city,work_mode,
        COUNT(*)                        AS job_count,
        ROUND(AVG(salary_avg_lpa), 2)  AS avg_salary,
        ROUND(MIN(salary_min_lpa), 2)  AS min_salary,
        ROUND(MAX(salary_max_lpa), 2)  AS max_salary
    FROM cln_jobs
    WHERE salary_disclosed = 'Yes'
      AND primary_city     != 'Unknown'
    GROUP BY
        role_category,
        primary_city,
        work_mode
    HAVING COUNT(*) >= 2
)
SELECT
    role_category,primary_city,work_mode,job_count,
    avg_salary,min_salary,max_salary,
    RANK() OVER (ORDER BY avg_salary DESC) AS salary_rank
FROM combo
ORDER BY salary_rank
LIMIT 10;

# Job Market Analytics (Python + MySQL + Power BI)
### End-to-End Analytics Project | Web Scraping + MySQL + Power BI

**Enterprise-style BI solution demonstrating a complete data pipeline:  
Naukri.com → Python Scraper → MySQL Data Warehouse → Power BI Dashboard**

---

#### 🔗 Live Dashboard
Explore the interactive dashboard here:  
👉 [ View ]( ADD_YOUR_POWERBI_LINK_HERE )

---

## About This Project

This project is an **end-to-end job market analytics solution** built using **Python (Selenium + BeautifulSoup) for web scraping**, **MySQL as the data warehouse**, and **Power BI for reporting and visualization**.

The objective was not only to create a dashboard, but to design an **industry-aligned analytics workflow** — starting from live web scraping on Naukri.com, applying multi-layer data transformations and quality checks in MySQL, and delivering actionable hiring insights through Power BI.

Unlike a dashboard-only project, this solution explicitly separates:

* **Data Collection (Python Scraper)**
* **Data Engineering (MySQL RAW → STG → CLN)**
* **Business Analytics & Visualization (Power BI)**

The result is a scalable, reproducible, and BI-ready analytics pipeline that mirrors how real-world data teams approach job market intelligence.

---

## Problem Statement

The Indian tech job market is highly competitive and fast-changing — especially for roles like Data Analyst, Data Engineer, and Data Scientist. Without a structured data pipeline and analytics system, it is difficult to answer critical questions such as:

- Which cities have the most hiring activity?
- Which roles offer the best salary transparency and highest pay?
- What is the realistic fresher opportunity landscape?
- Which skills are most in demand across roles?
- How does work mode (Remote / Hybrid / On-site) differ by role?

This project addresses those questions by building a complete, automated analytics pipeline — from raw scraping to clean, business-ready insights.

---

## Objectives

- **Scrape live job listings** from Naukri.com for three roles: Data Analyst, Data Engineer, Data Scientist
- **Store raw data** in MySQL with deduplication via `UNIQUE KEY` on `source_url`
- **Apply multi-layer SQL transformations** (RAW → STG → CLN) with salary parsing, experience banding, and location extraction
- **Perform 11 data quality checks** covering nulls, duplicates, invalid ranges, and row count validation
- **Derive 15+ business insights** covering salary, skills, cities, work mode, and fresher demand
- **Deliver an interactive Power BI dashboard** connected to the clean MySQL layer

---

## Architecture (End-to-End Flow)

```
Naukri.com (Live Job Listings)
        ↓
Python Scraper (Selenium + BeautifulSoup)
        ↓
MySQL — raw_jobs  (RAW Layer : raw ingestion, deduplication)
        ↓
MySQL — stg_jobs  (STAGING Layer : parsing, standardization)
        ↓
MySQL — cln_jobs  (CLEAN Layer : bands, location, swap fix, dedup)
        ↓
Power BI (Import Mode → Dashboard & KPIs)
```

---

## Scraper Design

### Tools Used
- **Selenium** — Headless Chrome browser automation to load dynamic Naukri pages
- **BeautifulSoup** — HTML parsing to extract structured job fields
- **webdriver-manager** — Automatic ChromeDriver installation
- **mysql-connector-python** — Direct MySQL insertion from Python

### What Is Scraped (Per Job Card)

| Field | Source |
|---|---|
| `role_category` | Set per URL (Data Analyst / Engineer / Scientist) |
| `job_title` | `.title` anchor tag |
| `company_name` | `.comp-name` anchor tag |
| `location` | `.locWdth` span |
| `experience` | `.expwdth` span |
| `salary` | `.sal` or `.sal-wrap` span |
| `skills_raw` | `.tag-li` list items (comma-joined) |
| `work_mode` | Full card text scan (Remote / Hybrid / On-site) |
| `posted_date` | `.job-post-day` span |
| `scraped_date` | Python `date.today()` |
| `source_url` | Job card href (also used as dedup key) |

### Scraper Config
- **Roles:** Data Analyst, Data Engineer, Data Scientist
- **Pages per role:** 10
- **Random delay:** 3–7 seconds per page (anti-ban protection)
- **Headless mode:** Enabled
- **Auto-scroll:** Triggered before parsing to load lazy content

---

## MySQL Architecture

**Database:** `Data_Analyst_job_db`

### Layer Design

| Layer | Table | Purpose |
|---|---|---|
| RAW | `raw_jobs` | Exact scraper output, no modification. Dedup via UNIQUE KEY on source_url |
| STAGING | `stg_jobs` | Salary parsed to LPA, experience split to min/max, work mode standardized |
| CLEAN | `cln_jobs` | Primary city extracted, bands applied, swap fixed, row-level dedup via ROW_NUMBER() |

### Key Transformations Applied

**Salary Parsing (STG Layer)**
- Handles both LPA (e.g., `4.5 Lacs`) and raw rupee formats (e.g., `50,000`) — divides rupee values by 100,000 to normalize to LPA
- Extracts `salary_min` and `salary_max` using `REGEXP_SUBSTR` with occurrence index
- "Not Disclosed" → NULL

**Experience Parsing (STG Layer)**
- `Fresher` → 0,0
- Range format `"2-5 Yrs"` → `experience_min = 2`, `experience_max = 5`
- Handles spaces inside ranges (`"2 - 5"`)

**Location Parsing (CLN Layer)**
- Strips `"Hybrid - "` or `"Remote - "` prefix using `REGEXP_REPLACE`
- Extracts primary city before first comma using `SUBSTRING_INDEX`
- Removes parenthetical area details: `"Hyderabad(HITEC City)"` → `"Hyderabad"`
- Country-level values (`India`, `Nigeria`, `Canada`) → `"Unknown"`

**Swap Fix (CLN Layer)**
- Corrects cases where `salary_min > salary_max` and `experience_min > experience_max`

**Row-Level Deduplication (CLN Layer)**
- `ROW_NUMBER() OVER (PARTITION BY source_url ORDER BY raw_id DESC)` — keeps latest row per URL

**Derived Columns**

| Column | Logic |
|---|---|
| `experience_band` | `Fresher (0-2)`, `Mid (3-6)`, `Senior (7+)`, `Not Specified` |
| `salary_band` | `Below 4 LPA`, `4-6 LPA`, `6-10 LPA`, `10+ LPA`, `Not Disclosed` |
| `salary_avg_lpa` | `(salary_min + salary_max) / 2` |
| `salary_disclosed` | `Yes` / `No` |
| `is_multi_city` | `Yes` if location contains comma after prefix strip |
| `primary_city` | First city extracted from location |

---

## Data Quality Checks (11 Checks)

| Check | Description |
|---|---|
| CHECK 1 | NULL counts across all key columns |
| CHECK 2 | Duplicate source_urls in STG |
| CHECK 3 | Invalid experience (< 0 or > 30) |
| CHECK 4 | Invalid salary (< 0 or > 100 LPA) |
| CHECK 5 | Salary min > max anomalies |
| CHECK 6 | Experience min > max anomalies |
| CHECK 7 | Salary disclosure rate per role |
| CHECK 8 | Role category value distribution |
| CHECK 9 | Work mode value distribution |
| CHECK 10 | Unique location count consistency (STG = RAW) |
| CHECK 11 | Row count validation across RAW → STG → CLN |

### Null Handling Strategy

| Column | Strategy |
|---|---|
| `company_name` NULL | DELETE — no usable record without company |
| `primary_city` NULL | UPDATE to `'Unknown'` — keeps record, flags location |
| `experience_min/max` NULL | KEEP as NULL — `experience_band` shows `'Not Specified'` |
| `salary_min/max` NULL | KEEP as NULL — `salary_disclosed = 'No'` flags it |

---

## Business Insights (15 Insights)

### Hiring Overview
- **Total Jobs Scraped:** ~600 (200 per role)
- **Roles:** Data Analyst, Data Engineer, Data Scientist

### Key Findings

| Insight | Finding |
|---|---|
| Top Hiring City | Hyderabad (215 jobs) |
| 2nd City | Bengaluru (111 jobs) |
| Highest Avg Salary | Data Analyst — 19.92 LPA (disclosed only) |
| Most Fresher Jobs | Data Analyst (82 fresher-band jobs) |
| Top Hiring Company | Accenture (70 jobs), TCS (46), Benvymed (40) |
| Work Mode Split | On-site 83%, Hybrid 14%, Remote 3% |
| Highest Remote Role | Data Scientist (5.50% remote) |
| Most Hybrid Role | Data Scientist (40 hybrid jobs) |
| Top Fresher Cities | Hyderabad, Bengaluru, Gurugram, Pune, Mumbai |
| Salary by Experience | Fresher 4.56 LPA → Mid 11.42 → Senior 11.92 LPA |
| High Pay Jobs (≥20 LPA) | Mostly Data Scientist roles in Hyderabad |
| Most In-Demand Skills | SQL, Python, Power BI (from recursive skill split) |

### Advanced Analysis
- **City × Role × Work Mode salary ranking** — identifies best-paying combinations (minimum 2 jobs)
- **Recursive skill split** — `WITH RECURSIVE` CTE to unnest comma-separated skills and rank top 15 across all roles
- **City-role dominance** — Hyderabad dominated by Data Engineer, Bengaluru by Data Scientist

---

## Dashboard Features

- **KPI Cards:** Total jobs, roles scraped, cities covered, salary disclosure rate, avg salary
- **Role Distribution:** Job count per role (Data Analyst / Engineer / Scientist)
- **City Heatmap:** Top hiring cities by total jobs
- **Salary Analysis:** Avg salary by role, salary band distribution, experience vs salary trend
- **Fresher Demand:** Fresher-band jobs by role and city
- **Skill Demand:** Top 15 in-demand skills across all roles
- **Work Mode Breakdown:** Remote / Hybrid / On-site split per role
- **Experience Distribution:** Band-wise job count across all roles
- **Top Companies:** Companies by total job postings

---

## Dashboard Images

<!-- Add your Power BI screenshots below -->
![Dashboard Page 1](ADD_SCREENSHOT_LINK_HERE)
![Dashboard Page 2](ADD_SCREENSHOT_LINK_HERE)

---

## Tools & Technologies

| Layer | Tool |
|---|---|
| Scraping | Python, Selenium, BeautifulSoup |
| Browser Automation | ChromeDriver (via webdriver-manager) |
| Data Warehouse | MySQL 8.0 |
| Transformation | MySQL SQL (CTEs, Window Functions, Regex) |
| Visualization | Power BI Desktop & Service |
| Data Mode | Import |
| Languages | Python, SQL, DAX |

---

## Skills Demonstrated

- End-to-end data pipeline ownership (scrape → store → transform → visualize)
- Python web scraping with Selenium (headless browser, anti-ban delays)
- Multi-layer MySQL data warehouse design (RAW → STG → CLN)
- Advanced SQL — `WITH RECURSIVE`, `ROW_NUMBER()`, `REGEXP_SUBSTR`, `REGEXP_REPLACE`, CASE logic
- Data quality framework — 11 structured checks with documented null handling strategy
- Salary and location parsing from unstructured text
- Dimensional thinking applied to a flat scraped table
- Power BI semantic modeling and DAX KPIs
- Business-focused insight storytelling

---

## Project Structure

```
Job-Market-Analytics/
│
├── scraper/
│   └── job_scraper.py          # Selenium + BS4 multi-role scraper
│
├── sql/
│   ├── 01_raw_layer.sql        # Database + raw_jobs table creation
│   ├── 02_staging_layer.sql    # STG transformations + DQ checks
│   ├── 03_clean_layer.sql      # CLN layer + null handling + verify
│   └── 04_insights.sql         # 15 business insight queries
│
├── dashboard/
│   └── Job_Market_Dashboard.pbix
│
├── screenshots/
│   └── (Power BI dashboard images)
│
└── README.md
```

---

## How to Run

### 1. MySQL Setup
```sql
CREATE DATABASE IF NOT EXISTS Data_Analyst_job_db;
USE Data_Analyst_job_db;
-- Run 01_raw_layer.sql to create raw_jobs table
```

### 2. Python Scraper
```bash
pip install selenium beautifulsoup4 mysql-connector-python webdriver-manager
python scraper/job_scraper.py
```

### 3. SQL Transformations
```
Run in order:
01_raw_layer.sql → 02_staging_layer.sql → 03_clean_layer.sql → 04_insights.sql
```

### 4. Power BI
- Open `Job_Market_Dashboard.pbix`
- Update MySQL connection string
- Refresh data

---

## Final Thoughts

This project demonstrates a real-world analytics workflow — not just a dashboard built on clean data handed to me.

Every step required deliberate engineering decisions: handling Naukri's dynamic page loading with Selenium, parsing inconsistent salary strings (LPA vs rupees), extracting primary cities from multi-city location strings, and designing a deduplication strategy that works across both the database layer (UNIQUE KEY) and the SQL layer (ROW_NUMBER).

The result is a trustworthy, reproducible dataset that drives reliable business insights — reflecting the analytics engineering mindset expected in Data Analyst and BI Analyst roles.

---

## Contact

For any questions or suggestions, please open an issue or contact me via LinkedIn:  
[Satya Ganesh LinkedIn](https://www.linkedin.com/in/satya-ganesh-5a89b2283/)

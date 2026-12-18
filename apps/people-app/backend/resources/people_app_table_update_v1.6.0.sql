-- Copyright (c) 2026 WSO2 LLC. (https://www.wso2.com).
--
-- WSO2 LLC. licenses this file to you under the Apache License,
-- Version 2.0 (the "License"); you may not use this file except
-- in compliance with the License.
-- You may obtain a copy of the License at
--
-- http://www.apache.org/licenses/LICENSE-2.0
--
-- Unless required by applicable law or agreed to in writing,
-- software distributed under the License is distributed on an
-- "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
-- KIND, either express or implied.  See the License for the
-- specific language governing permissions and limitations
-- under the License.

-- ---------------------------------------------------------------------------
-- ATS country codes for work locations
--
-- The ATS records the country of every offer as a short code (hris_offer.
-- offer_country, e.g. 'LK') and picks the offer letter by it. People App names its
-- locations instead ('Sri Lanka'), so each active location records the ATS code
-- it stands for. A new joiner's accepted offer is matched to a work location by
-- this code.
--
-- Only active locations get one. A country can still have several active rows,
-- one per company (India under WSO2- INDIA and under WSO2 - US): the code says
-- which country a row is, not which company the joiner is hired by.
--
-- Adding or reactivating a location? Set its country_code in the same
-- statement, with the code the ATS uses for that country.
-- ---------------------------------------------------------------------------

ALTER TABLE `companies_allowed_locations`
  ADD COLUMN `country_code` VARCHAR(8) NULL AFTER `allowed_location`,
  ADD KEY `idx_cal_country_code` (`country_code`);

UPDATE `companies_allowed_locations`
SET `country_code` = CASE TRIM(`allowed_location`)
    WHEN 'Sri Lanka'    THEN 'LK'
    WHEN 'US'           THEN 'US'
    WHEN 'Canada'       THEN 'CA'
    WHEN 'UK'           THEN 'UK'
    WHEN 'Brazil'       THEN 'BR'
    WHEN 'Australia'    THEN 'AU'
    WHEN 'Germany'      THEN 'DE'
    WHEN 'Argentina'    THEN 'AR'
    WHEN 'UAE'          THEN 'UAE'
    WHEN 'Singapore'    THEN 'SG'
    WHEN 'India'        THEN 'IN'
    WHEN 'Spain'        THEN 'SP'
    WHEN 'Mexico'       THEN 'MEX'
    WHEN 'Colombia'     THEN 'COL'
    WHEN 'Kenya'        THEN 'KE'
    WHEN 'Morocco'      THEN 'MA'
    WHEN 'Hong Kong'    THEN 'HK'
    WHEN 'Netherlands'  THEN 'NL'
    WHEN 'Saudi Arabia' THEN 'SAR'
    WHEN 'South Africa' THEN 'SA'
    -- Not in the ATS's country list yet, but codes its offer letter already knows.
    WHEN 'Bangladesh'   THEN 'BD'
    WHEN 'France'       THEN 'FR'
    WHEN 'Greece'       THEN 'GR'
    WHEN 'Italy'        THEN 'IT'
    WHEN 'Sweden'       THEN 'SE'
    WHEN 'Thailand'     THEN 'TH'
END
-- `id` > 0 matches every row; it is there so MySQL Workbench's safe update mode,
-- which refuses an UPDATE whose WHERE uses no key column, lets this run.
WHERE `id` > 0 AND `is_active` = 1;

-- Every country an ATS offer can be made for must reach an active location. If
-- one doesn't, this stops with "Column 'all_ats_countries_found' cannot be null";
-- the query in the note below lists the missing codes. Fix the location and run
-- this file again from the UPDATE above.
--
--   SELECT c.code FROM (SELECT 'LK' code UNION SELECT 'US' UNION ...) c
--   WHERE c.code NOT IN (SELECT country_code FROM companies_allowed_locations
--                        WHERE is_active = 1 AND country_code IS NOT NULL);
CREATE TEMPORARY TABLE `ats_country_check` (`all_ats_countries_found` TINYINT NOT NULL);
INSERT INTO `ats_country_check` (`all_ats_countries_found`) VALUES ((
    SELECT IF(COUNT(DISTINCT `country_code`) = 20, 1, NULL)
    FROM `companies_allowed_locations`
    WHERE `is_active` = 1
      AND `country_code` IN ('LK', 'US', 'CA', 'UK', 'BR', 'AU', 'DE', 'AR', 'UAE', 'SG',
                                 'IN', 'SP', 'MEX', 'COL', 'KE', 'MA', 'HK', 'NL', 'SAR', 'SA')
));
DROP TEMPORARY TABLE `ats_country_check`;

-- ---------------------------------------------------------------------------
-- Onboarding email templates
--
-- The onboarding email a new joiner gets after accepting an offer, one per country
-- and employment type: the offer's country (hris_offer.offer_country) and its job
-- requisition's employment type (hris_job_requisition.jr_employment_type) pick the
-- row. Sending it attaches every file under document_link in the onboarding
-- documents blob container, whose address and read-only SAS token are People App
-- configuration, never data.
-- ---------------------------------------------------------------------------

CREATE TABLE `onboarding_email_templates` (
  `id` INT NOT NULL AUTO_INCREMENT,
  -- The offer's country, as the ATS records it (hris_offer.offer_country), e.g. 'LK'
  `country_code` VARCHAR(8) NOT NULL,
  -- The job requisition's employment type (hris_job_requisition.jr_employment_type):
  -- 'Internship', 'Permanent' or 'Consultancy'
  `employment_type` VARCHAR(50) NOT NULL,
  -- Subject line, e.g. 'Welcome Aboard - <!-- [FIRST_NAME] --> <!-- [LAST_NAME] --> (Intern)'
  `subject` VARCHAR(255) NOT NULL,
  -- HTML body, with placeholders such as <!-- [FIRST_NAME] -->
  `template` MEDIUMTEXT NOT NULL,
  -- Folder in the blob container, e.g. 'LK/Internship/'. A path, never a URL, so no
  -- storage address or SAS token is ever kept here.
  `document_link` VARCHAR(500) NOT NULL,
  -- Addresses copied on the email, comma-separated, e.g. 'offers@choreolabs.com'
  `cc` VARCHAR(500) NULL,
  `created_by` VARCHAR(254) NOT NULL,
  `created_on` TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `updated_by` VARCHAR(254) NOT NULL,
  `updated_on` TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_oet_country_employment_type` (`country_code`, `employment_type`),
  CONSTRAINT `chk_oet_document_link`
    CHECK (`document_link` LIKE '%/' AND `document_link` NOT LIKE '/%' AND `document_link` NOT LIKE '%://%')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------------
-- Recruit: what the People App keeps about each new joiner
--
-- One row per ATS application, holding each onboarding item in its own columns; the
-- onboarding email is the first. It replaces the old recruit table, which no code
-- has ever read or written: that table is dropped only when it is empty.
-- ---------------------------------------------------------------------------

-- If the old recruit table has rows, this stops with "Column 'old_recruit_is_empty'
-- cannot be null" before anything is dropped. Look at those rows before going on.
CREATE TEMPORARY TABLE `old_recruit_check` (`old_recruit_is_empty` TINYINT NOT NULL);
INSERT INTO `old_recruit_check` (`old_recruit_is_empty`) VALUES ((
    SELECT IF(COUNT(*) = 0, 1, NULL) FROM `recruit`
));
DROP TEMPORARY TABLE `old_recruit_check`;

DROP TABLE `recruit`;

CREATE TABLE `recruit` (
  `id` INT NOT NULL AUTO_INCREMENT,
  -- The ATS application (hris_candidate_vacancy.candidate_vacancy_id), which keeps its ID when an
  -- offer is resent
  `candidate_vacancy_id` INT NOT NULL,
  -- The onboarding email: HR's draft {subject, body, cc}, or once sent, the email as it went out
  -- {candidateVacancyId, to, cc, subject, body, attachments: [{name, size}]}. NULL when nothing is saved.
  `onboarding_email` JSON NULL,
  -- 'DRAFT' or 'SENT'; NULL when nothing is saved. A sent email is never changed.
  `onboarding_email_status` VARCHAR(10) NULL,
  `onboarding_email_sent_by` VARCHAR(254) NULL,
  `onboarding_email_sent_on` TIMESTAMP(6) NULL,
  `created_by` VARCHAR(254) NOT NULL,
  `created_on` TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `updated_by` VARCHAR(254) NOT NULL,
  `updated_on` TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_recruit_candidate_vacancy` (`candidate_vacancy_id`),
  CONSTRAINT `chk_recruit_onboarding_email_status`
    CHECK (`onboarding_email_status` IN ('DRAFT', 'SENT')),
  -- A status always has its email, and an email always has its status
  CONSTRAINT `chk_recruit_onboarding_email_saved`
    CHECK ((`onboarding_email_status` IS NULL) = (`onboarding_email` IS NULL)),
  -- Who sent it and when are set together, exactly when it is sent
  CONSTRAINT `chk_recruit_onboarding_email_sent`
    CHECK ((`onboarding_email_status` <=> 'SENT') = (`onboarding_email_sent_by` IS NOT NULL)
       AND (`onboarding_email_status` <=> 'SENT') = (`onboarding_email_sent_on` IS NOT NULL))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

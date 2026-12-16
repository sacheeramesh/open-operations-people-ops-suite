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

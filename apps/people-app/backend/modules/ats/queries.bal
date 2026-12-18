// Copyright (c) 2026 WSO2 LLC. (https://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.
import ballerina/sql;

# The ATS's status for an application that ended in a hire.
const string APPLICATION_HIRED = "HIRED";
# The ATS's status for an offer the candidate accepted.
const string OFFER_ACCEPTED = "ACCEPTED";

# Candidates whose latest offer is accepted, soonest start first, optionally within a range of
# start dates.
#
# The employment type comes from the job requisition behind the vacancy, never from the offer's
# own type. The ATS asks for a requisition on every vacancy, so a plain JOIN loses no one.
#
# Each hired application counts once, through its latest offer: an older offer is left behind
# when one is resent, as the ATS's own hired list has it. The ATS's text columns are nullable,
# so they are read through COALESCE: one NULL in a non-nullable field would end the whole
# stream. The encrypted compensation columns and the sent offer letter are never selected.
#
# Each start date given adds its own condition, so a row with no start date can only appear
# when neither is given. `offer_start_date` is a DATE column, so it compares directly with a
# yyyy-MM-dd value.
#
# + startFrom - Earliest start date to include, yyyy-MM-dd, or () for no lower limit
# + startTo - Latest start date to include, yyyy-MM-dd, or () for no upper limit
# + return - Parameterized query returning the new joiners
isolated function getNewJoinersQuery(string? startFrom = (), string? startTo = ())
        returns sql:ParameterizedQuery {
    sql:ParameterizedQuery query = acceptedOffersQuery();
    if startFrom is string {
        query = sql:queryConcat(query, ` AND o.offer_start_date >= ${startFrom}`);
    }
    if startTo is string {
        query = sql:queryConcat(query, ` AND o.offer_start_date <= ${startTo}`);
    }
    return sql:queryConcat(query, ` ORDER BY o.offer_start_date`);
}

# One new joiner, found by their ATS application, read with the same columns and rules as the
# list so an onboarding email is only ever built for someone New Joiners shows.
#
# + candidateVacancyId - ATS application ID
# + return - Parameterized query returning the new joiner, or no row
isolated function getNewJoinerQuery(int candidateVacancyId) returns sql:ParameterizedQuery =>
    sql:queryConcat(acceptedOffersQuery(), ` AND cv.candidate_vacancy_id = ${candidateVacancyId}`);

# Every candidate whose latest offer is accepted, before any range or order. Shared by the list
# and the single lookup; see `getNewJoinersQuery` for the rules it applies.
#
# + return - Parameterized query ending in its WHERE conditions, ready for more
isolated function acceptedOffersQuery() returns sql:ParameterizedQuery => `
        SELECT
            o.offer_id AS offerId,
            cv.candidate_vacancy_id AS candidateVacancyId,
            COALESCE(CAST(c.candidate_firstname AS CHAR), '') AS firstName,
            COALESCE(CAST(c.candidate_lastname AS CHAR), '') AS lastName,
            COALESCE(CAST(c.candidate_personal_email AS CHAR), '') AS personalEmail,
            COALESCE(v.vacancy_title, '') AS position,
            COALESCE(o.offer_type, '') AS offerType,
            COALESCE(jr.jr_employment_type, '') AS employmentType,
            o.offer_country AS offerCountry,
            o.offer_location AS offerLocation,
            DATE_FORMAT(o.offer_start_date, '%Y-%m-%d') AS startDate,
            DATE_FORMAT(o.offer_updated_on, '%Y-%m-%d') AS acceptedOn
        FROM hris_candidate_vacancy cv
            JOIN hris_candidate c ON c.candidate_id = cv.candidate_id
            JOIN hris_vacancy v ON v.vacancy_id = cv.vacancy_id
            JOIN hris_job_requisition jr ON jr.jr_id = v.jr_id
            JOIN hris_offer o ON o.offer_id = (SELECT MAX(latest.offer_id) FROM hris_offer latest
                WHERE latest.candidate_vacancy_id = cv.candidate_vacancy_id)
        WHERE cv.candidate_vacancy_status = ${APPLICATION_HIRED}
            AND o.offer_status = ${OFFER_ACCEPTED}`;

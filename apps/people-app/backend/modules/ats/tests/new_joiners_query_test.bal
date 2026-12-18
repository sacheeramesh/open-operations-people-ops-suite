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
import ballerina/test;

# The query's SQL text with each bound value shown as `?` and runs of whitespace collapsed to
# one space, so assertions do not depend on how the query is laid out.
#
# + query - Parameterized query to render
# + return - SQL text with placeholders
isolated function sqlText(sql:ParameterizedQuery query) returns string =>
    re `\s+`.replaceAll(string:'join("?", ...query.strings), " ").trim();

# The values bound to the query's placeholders, in order.
#
# + query - Parameterized query to read
# + return - The bound values
isolated function bound(sql:ParameterizedQuery query) returns anydata[] =>
    from sql:Value value in query.insertions
    select <anydata>value;

@test:Config {}
isolated function testNewJoinersKeepOnlyHiredApplicationsAndTheirLatestOffer() {
    // A resent offer leaves the older offer behind; only the latest one says where the
    // candidate stands, as in the ATS's own hired list.
    sql:ParameterizedQuery query = getNewJoinersQuery();
    string text = sqlText(query);
    test:assertTrue(text.includes("cv.candidate_vacancy_status = ?"), text);
    test:assertTrue(bound(query).indexOf("HIRED") is int, "HIRED is not bound");
    test:assertTrue(text.includes("o.offer_id = (SELECT MAX(latest.offer_id) FROM hris_offer latest "
            + "WHERE latest.candidate_vacancy_id = cv.candidate_vacancy_id)"), text);
}

@test:Config {}
isolated function testNewJoinersKeepOnlyAcceptedOffers() {
    sql:ParameterizedQuery query = getNewJoinersQuery();
    test:assertTrue(sqlText(query).includes("o.offer_status = ?"), sqlText(query));
    test:assertTrue(bound(query).indexOf("ACCEPTED") is int, "ACCEPTED is not bound");
}

@test:Config {}
isolated function testNewJoinersNeverReadCompensationOrTheLetter() {
    // These columns hold salaries and the sent letter, encrypted by the ATS. The People App has
    // no use for them and must never hold them.
    string text = sqlText(getNewJoinersQuery());
    foreach string column in ["offer_monthly_salary", "offer_annual_salary", "offer_stock_options",
            "offer_commission_bonus", "offer_ote", "offer_salary_options", "offer_letter"] {
        test:assertFalse(text.includes(column), column);
    }
}

@test:Config {}
isolated function testNewJoinersReadMissingTextAsEmpty() {
    // These ATS columns are nullable. One NULL read into a non-nullable field would end the
    // whole result stream, so the list would fail for everyone over one bad row.
    string text = sqlText(getNewJoinersQuery());
    foreach string expected in [
        "COALESCE(CAST(c.candidate_firstname AS CHAR), '') AS firstName",
        "COALESCE(CAST(c.candidate_lastname AS CHAR), '') AS lastName",
        "COALESCE(CAST(c.candidate_personal_email AS CHAR), '') AS personalEmail",
        "COALESCE(v.vacancy_title, '') AS position",
        "COALESCE(o.offer_type, '') AS offerType"
    ] {
        test:assertTrue(text.includes(expected), expected);
    }
}

@test:Config {}
isolated function testNewJoinersReadEmploymentTypeFromTheRequisition() {
    // The onboarding email is picked by country and employment type. The ATS keeps the type on
    // the job requisition behind the vacancy, and it always wins over the offer's own type.
    // Every vacancy has a requisition, so a plain JOIN loses no one.
    string text = sqlText(getNewJoinersQuery());
    test:assertTrue(text.includes("JOIN hris_job_requisition jr ON jr.jr_id = v.jr_id"), text);
    test:assertFalse(text.includes("LEFT JOIN hris_job_requisition"), text);
    test:assertTrue(text.includes("COALESCE(jr.jr_employment_type, '') AS employmentType"), text);
}

@test:Config {}
isolated function testNewJoinersCarryTheirApplication() {
    // A resent offer gets a new offer ID while the application stays the same, so what the
    // People App keeps about a joiner hangs off the application.
    string text = sqlText(getNewJoinersQuery());
    test:assertTrue(text.includes("cv.candidate_vacancy_id AS candidateVacancyId"), text);
}

@test:Config {}
isolated function testNewJoinersSoonestStartFirst() {
    string text = sqlText(getNewJoinersQuery());
    test:assertTrue(text.endsWith("ORDER BY o.offer_start_date"), text);
}

@test:Config {}
isolated function testNewJoinersWithoutDatesHaveNoStartCondition() {
    // With no dates every listed row comes back, including one with no start date.
    string text = sqlText(getNewJoinersQuery());
    test:assertFalse(text.includes("o.offer_start_date >="), text);
    test:assertFalse(text.includes("o.offer_start_date <="), text);
}

@test:Config {}
isolated function testNewJoinersFromAStartDate() {
    sql:ParameterizedQuery query = getNewJoinersQuery("2026-11-14");
    string text = sqlText(query);
    test:assertTrue(text.includes("AND o.offer_start_date >= ?"), text);
    test:assertFalse(text.includes("o.offer_start_date <="), text);
    test:assertTrue(bound(query).indexOf("2026-11-14") is int, "startFrom is not bound");
}

@test:Config {}
isolated function testNewJoinersUpToAStartDate() {
    sql:ParameterizedQuery query = getNewJoinersQuery((), "2027-01-31");
    string text = sqlText(query);
    test:assertTrue(text.includes("AND o.offer_start_date <= ?"), text);
    test:assertFalse(text.includes("o.offer_start_date >="), text);
    test:assertTrue(bound(query).indexOf("2027-01-31") is int, "startTo is not bound");
}

@test:Config {}
isolated function testNewJoinersBetweenTwoStartDatesStillSortBySoonest() {
    string text = sqlText(getNewJoinersQuery("2026-11-14", "2027-01-31"));
    test:assertTrue(text.includes("AND o.offer_start_date >= ? AND o.offer_start_date <= ?"), text);
    test:assertTrue(text.endsWith("ORDER BY o.offer_start_date"), text);
}

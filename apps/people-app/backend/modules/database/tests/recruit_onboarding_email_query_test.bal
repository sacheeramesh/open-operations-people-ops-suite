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

# The SQL of a query on one line, with each run of whitespace as one space.
#
# + query - Parameterized query
# + return - Its text, with ? for each value
isolated function flatSql(sql:ParameterizedQuery query) returns string => re `\s+`.replaceAll(sqlText(query), " ");

@test:Config {}
isolated function testAnOnboardingEmailIsReadByItsApplication() {
    // The recruit table keeps one row per ATS application, which keeps its ID when an offer is resent.
    sql:ParameterizedQuery query = getRecruitOnboardingEmailQuery(42);
    string text = flatSql(query);
    test:assertTrue(text.includes("FROM recruit"), text);
    test:assertTrue(text.endsWith("WHERE candidate_vacancy_id = ?"), text);
    test:assertEquals(query.insertions, [42]);
}

@test:Config {}
isolated function testSendingLocksTheRowWithoutWaiting() {
    // A second Send for the same joiner, while the first is still going, must fail straight
    // away rather than wait for the first and send again.
    sql:ParameterizedQuery query = lockRecruitOnboardingEmailQuery(42);
    test:assertTrue(flatSql(query).endsWith("WHERE candidate_vacancy_id = ? FOR UPDATE NOWAIT"), flatSql(query));
    test:assertEquals(query.insertions, [42]);
}

@test:Config {}
isolated function testARowIsAddedOnlyWhenTheApplicationHasNone() {
    sql:ParameterizedQuery query = addRecruitQuery(42, "hr@example.com");
    string text = flatSql(query);
    test:assertTrue(text.startsWith("INSERT INTO recruit (candidate_vacancy_id, created_by, updated_by)"), text);
    // Changes nothing on an existing row, so its updated_on stays as it was.
    test:assertTrue(text.endsWith("ON DUPLICATE KEY UPDATE id = id"), text);
    test:assertEquals(query.insertions, [42, "hr@example.com", "hr@example.com"]);
}

@test:Config {}
isolated function testADraftIsSavedAsJson() {
    sql:ParameterizedQuery query = saveOnboardingEmailDraftQuery(42, {subject: "Hi", body: "<p>Hi</p>", cc: []},
            "hr@example.com");
    string text = flatSql(query);
    test:assertTrue(text.startsWith("INSERT INTO recruit"), text);
    test:assertTrue(text.includes("CAST(? AS JSON)"), text);
    test:assertEquals(query.insertions[0], 42);
    test:assertTrue(isBound(query, {subject: "Hi", body: "<p>Hi</p>", cc: []}.toJsonString()));
}

@test:Config {}
isolated function testADraftNeverOverwritesASentEmail() {
    // A Save that arrives after the email was sent leaves the sent email as it is. Each
    // assignment looks at the status before this save, so the status is set last.
    string text = flatSql(saveOnboardingEmailDraftQuery(42, {}, "hr@example.com"));
    string updates = text.substring(<int>text.indexOf("ON DUPLICATE KEY UPDATE"));
    int? email = updates.indexOf("onboarding_email = IF(onboarding_email_status <=> 'SENT', onboarding_email,");
    int? updatedBy = updates.indexOf("updated_by = IF(onboarding_email_status <=> 'SENT', updated_by,");
    int? status = updates.indexOf("onboarding_email_status = IF(onboarding_email_status <=> 'SENT', 'SENT', 'DRAFT')");
    test:assertTrue(email is int && updatedBy is int && status is int, updates);
    test:assertTrue(<int>status > <int>email && <int>status > <int>updatedBy, updates);
}

@test:Config {}
isolated function testResetOnlyClearsADraft() {
    sql:ParameterizedQuery query = resetOnboardingEmailDraftQuery(42, "hr@example.com");
    string text = flatSql(query);
    test:assertTrue(text.includes("SET onboarding_email = NULL, onboarding_email_status = NULL"), text);
    test:assertTrue(text.endsWith("WHERE candidate_vacancy_id = ? AND onboarding_email_status = 'DRAFT'"), text);
    test:assertEquals(query.insertions, ["hr@example.com", 42]);
}

@test:Config {}
isolated function testASentEmailIsRecordedOnce() {
    sql:ParameterizedQuery query = markOnboardingEmailSentQuery(42, {subject: "Hi"}, "hr@example.com");
    string text = flatSql(query);
    test:assertTrue(text.includes("onboarding_email = CAST(? AS JSON)"), text);
    test:assertTrue(text.includes("onboarding_email_status = 'SENT'"), text);
    test:assertTrue(text.includes("onboarding_email_sent_on = CURRENT_TIMESTAMP(6)"), text);
    test:assertTrue(text.endsWith("WHERE candidate_vacancy_id = ? AND NOT (onboarding_email_status <=> 'SENT')"), text);
    test:assertEquals(boundValue(query, "onboarding_email_sent_by"), "hr@example.com");
    test:assertEquals(boundValue(query, "candidate_vacancy_id"), 42);
}

@test:Config {}
isolated function testALockHeldByAnotherSendIsBusy() {
    // 3572: NOWAIT found the row locked. 1205: a lock wait timed out.
    test:assertTrue(isRowBusy(error sql:DatabaseError("locked", errorCode = 3572, sqlState = "HY000")));
    test:assertTrue(isRowBusy(error sql:DatabaseError("timed out", errorCode = 1205, sqlState = "HY000")));
    test:assertFalse(isRowBusy(error sql:DatabaseError("duplicate", errorCode = 1062, sqlState = "23000")));
    test:assertFalse(isRowBusy(error("not a database error")));
}

@test:Config {}
isolated function testASavedEmailIsReadAsText() {
    // Regression: the MySQL connector fails on a NULL JSON column read straight into json ("Cannot
    // invoke BString.getValue()"), and a reset leaves the column NULL. So it is read as text.
    string text = flatSql(getRecruitOnboardingEmailQuery(42));
    test:assertTrue(text.includes("CAST(onboarding_email AS CHAR) AS onboardingEmail"), text);
}

@test:Config {}
isolated function testNothingSavedReadsAsNil() returns error? {
    RecruitOnboardingEmail saved = check toRecruitOnboardingEmail(
            {onboardingEmail: (), status: (), sentBy: (), sentOn: ()});
    test:assertEquals(saved, {onboardingEmail: (), status: (), sentBy: (), sentOn: ()});
}

@test:Config {}
isolated function testASavedEmailReadsAsJson() returns error? {
    RecruitOnboardingEmail saved = check toRecruitOnboardingEmail(
            {onboardingEmail: "{\"subject\": \"Hi\", \"cc\": []}", status: "DRAFT", sentBy: (), sentOn: ()});
    test:assertEquals(saved, {onboardingEmail: {subject: "Hi", cc: []}, status: "DRAFT", sentBy: (), sentOn: ()});
}

@test:Config {}
isolated function testEveryNewJoinerOnThePageHasTheirStatusReadAtOnce() {
    // The New Joiners list comes from the ATS database, so it can't be joined with recruit: one
    // query reads the statuses of all the joiners on the page.
    sql:ParameterizedQuery query = getOnboardingEmailStatusesQuery([7, 8, 9]);
    string text = flatSql(query);
    test:assertTrue(text.includes("SELECT candidate_vacancy_id AS candidateVacancyId, onboarding_email_status AS status"),
            text);
    test:assertTrue(text.includes("FROM recruit"), text);
    test:assertTrue(re ` `.replaceAll(text, "").endsWith("candidate_vacancy_idIN(?,?,?)"), text);
    test:assertEquals(query.insertions, [7, 8, 9]);
}

@test:Config {}
isolated function testOnlyJoinersWithASavedOrSentEmailAreRead() {
    // A recruit row can exist with nothing saved, for example after a draft is reset.
    string text = flatSql(getOnboardingEmailStatusesQuery([7]));
    test:assertTrue(text.includes("WHERE onboarding_email_status IS NOT NULL AND candidate_vacancy_id IN"), text);
}

@test:Config {}
isolated function testAnEmptyPageAsksTheDatabaseNothing() returns error? {
    // MySQL refuses an empty IN (), so no joiners means no query.
    test:assertEquals(check getOnboardingEmailStatuses([]), {});
}

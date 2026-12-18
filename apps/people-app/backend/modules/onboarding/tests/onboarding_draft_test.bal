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
import ballerina/test;

final OnboardingEmail & readonly BUILT = {
    candidateVacancyId: 7,
    to: "jane@example.com",
    cc: ["offers@example.com"],
    subject: "Welcome Aboard - Jane Doe",
    body: "<p>Dear Jane,</p>",
    attachments: [{name: "New Joinee Information.xlsx", size: 1600}]
};

@test:Config {}
isolated function testADraftIsTidiedBeforeItIsSaved() returns error? {
    OnboardingEmailDraft draft = check checkDraft({
        subject: "  Welcome Aboard - Jane Doe  ",
        body: "<p>Dear Jane,</p>",
        cc: [" offers@example.com ", "", "  "]
    });
    test:assertEquals(draft, {subject: "Welcome Aboard - Jane Doe", body: "<p>Dear Jane,</p>", cc: ["offers@example.com"]});
}

@test:Config {}
isolated function testADraftNeedsASubject() {
    test:assertEquals(problem({subject: "  ", body: "<p>Hi</p>", cc: []}), "The subject can't be empty.");
}

@test:Config {}
isolated function testTheSubjectStaysOnOneLine() {
    // A line break in a subject could add mail headers, such as a Bcc.
    test:assertEquals(problem({subject: "Welcome\r\nBcc: someone@example.com", body: "<p>Hi</p>", cc: []}),
            "Keep the subject on one line.");
}

@test:Config {}
isolated function testADraftNeedsABody() {
    test:assertEquals(problem({subject: "Welcome", body: " \n ", cc: []}), "The email can't be empty.");
}

@test:Config {}
isolated function testCcHoldsOnlyEmailAddresses() {
    test:assertEquals(problem({subject: "Welcome", body: "<p>Hi</p>", cc: ["hr at example.com"]}),
            "\"hr at example.com\" isn't an email address.");
    test:assertEquals(problem({subject: "Welcome", body: "<p>Hi</p>", cc: ["hr@example.com, it@example.com"]}),
            "\"hr@example.com, it@example.com\" isn't an email address.");
    test:assertEquals(problem({subject: "Welcome", body: "<p>Hi</p>", cc: ["hr@localhost"]}),
            "\"hr@localhost\" isn't an email address.");
}

@test:Config {}
isolated function testADraftReplacesOnlyWhatHrCanEdit() {
    // To and the attachments always come from the ATS and the template's folder.
    OnboardingEmail email = withDraft(BUILT, {subject: "Hi Jane", body: "<p>Edited</p>", cc: []});
    test:assertEquals(email, {
        candidateVacancyId: 7,
        to: "jane@example.com",
        cc: [],
        subject: "Hi Jane",
        body: "<p>Edited</p>",
        attachments: [{name: "New Joinee Information.xlsx", size: 1600}]
    });
}

# Why a draft can't be saved.
#
# + draft - The draft
# + return - The error message, or "" when the draft is fine
isolated function problem(OnboardingEmailDraft draft) returns string {
    OnboardingEmailDraft|error checked = checkDraft(draft);
    return checked is error ? checked.message() : "";
}

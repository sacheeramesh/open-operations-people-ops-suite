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
import people.ats;
import people.database;
import people.storage;

import ballerina/test;

const SUBJECT = "Welcome Aboard - <!-- [FIRST_NAME] --> <!-- [LAST_NAME] -->";
const BODY = "<p>Dear <!-- [FIRST_NAME] -->,</p><!-- a note for whoever edits this --><p>© <!--[YEAR]--> Choreo Labs</p>";

isolated function joiner(string firstName = "Nimal", string lastName = "Perera") returns ats:NewJoiner => {
    offerId: 12,
    candidateVacancyId: 42,
    firstName,
    lastName,
    personalEmail: " nimal@example.com ",
    position: "Software Engineer",
    offerType: "General",
    employmentType: "Permanent",
    offerCountry: "LK",
    offerLocation: "Colombo",
    startDate: "2027-01-05",
    acceptedOn: "2026-12-10"
};

isolated function template(string subject = SUBJECT, string body = BODY, string? cc = "offers@example.com")
        returns database:OnboardingEmailTemplate => {
    id: 1,
    countryCode: "LK",
    employmentType: "Permanent",
    subject,
    template: body,
    documentLink: "LK/Permanent/",
    cc
};

final storage:StoredFile[] & readonly FILES = [
    {path: "LK/Permanent/HR profiles template.docx", name: "HR profiles template.docx", size: 979, contentType: "application/octet-stream"},
    {path: "LK/Permanent/New Joinee Information.xlsx", name: "New Joinee Information.xlsx", size: 1637, contentType: "application/octet-stream"}
];

@test:Config {}
isolated function testTheEmailIsFilledInForTheJoiner() returns error? {
    OnboardingEmail email = check composeEmail(joiner(), template(), FILES, 2026);
    test:assertEquals(email.candidateVacancyId, 42);
    test:assertEquals(email.subject, "Welcome Aboard - Nimal Perera");
    test:assertEquals(email.body,
            "<p>Dear Nimal,</p><!-- a note for whoever edits this --><p>© 2026 Choreo Labs</p>");
}

@test:Config {}
isolated function testTheEmailGoesToThePersonalEmail() returns error? {
    OnboardingEmail email = check composeEmail(joiner(), template(), FILES, 2026);
    test:assertEquals(email.to, "nimal@example.com");
}

@test:Config {}
isolated function testTheEmailAttachesTheFolderFiles() returns error? {
    OnboardingEmail email = check composeEmail(joiner(), template(), FILES, 2026);
    test:assertEquals(email.attachments, [
        {name: "HR profiles template.docx", size: 979},
        {name: "New Joinee Information.xlsx", size: 1637}
    ]);
}

@test:Config {}
isolated function testNamesCannotBreakTheBody() returns error? {
    // Names come from the candidate's own application, so they are text, never markup.
    OnboardingEmail email = check composeEmail(joiner("<b>Ann</b> & \"Co\"", "O'Brien"),
            template(SUBJECT, "<!-- [FIRST_NAME] --> <!-- [LAST_NAME] -->"), FILES, 2026);
    test:assertEquals(email.body, "&lt;b&gt;Ann&lt;/b&gt; &amp; &quot;Co&quot; O&#39;Brien");
}

@test:Config {}
isolated function testTheSubjectKeepsNamesAsTypedOnOneLine() returns error? {
    // A subject is plain text: escaping would show "&amp;", and a line break could add a header.
    OnboardingEmail email = check composeEmail(joiner("Ann & Co", "Silva\r\nBcc: someone@example.com"),
            template(), FILES, 2026);
    test:assertEquals(email.subject, "Welcome Aboard - Ann & Co Silva  Bcc: someone@example.com");
}

@test:Config {}
isolated function testAPlaceholderTheAppCannotFillIsAnError() {
    // A typo such as [FIRSTNAME] would otherwise reach the joiner as raw markup.
    OnboardingEmail|error email = composeEmail(joiner(), template(SUBJECT, "Dear <!-- [FIRSTNAME] -->"), FILES, 2026);
    test:assertTrue(email is error);
    if email is error {
        test:assertEquals(email.message(),
                "The onboarding email template has [FIRSTNAME], which the People App can't fill in");
    }
}

@test:Config {}
isolated function testCcIsSplitIntoAddresses() returns error? {
    OnboardingEmail email = check composeEmail(joiner(), template(cc = " a@example.com, b@example.com;c@example.com ,"),
            FILES, 2026);
    test:assertEquals(email.cc, ["a@example.com", "b@example.com", "c@example.com"]);
    test:assertEquals((check composeEmail(joiner(), template(cc = ()), FILES, 2026)).cc, []);
    test:assertEquals((check composeEmail(joiner(), template(cc = ""), FILES, 2026)).cc, []);
}

@test:Config {}
isolated function testAMissingTemplateIsExplained() {
    test:assertEquals(missingTemplateMessage("BR", "Internship"),
            "There's no onboarding email for BR Internship offers yet.");
    test:assertEquals(missingTemplateMessage((), "Internship"),
            "The offer has no country, so no onboarding email can be chosen.");
    test:assertEquals(missingTemplateMessage("", "Internship"),
            "The offer has no country, so no onboarding email can be chosen.");
    test:assertEquals(missingTemplateMessage("LK", ""),
            "The job requisition has no employment type, so no onboarding email can be chosen.");
}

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

final EmailPayload & readonly ONBOARDING = {
    to: ["nimali@example.com"],
    cc: ["offers@example.com", "hr@example.com"],
    'from: "people-ops@example.com",
    subject: "Welcome Aboard - Nimali Perera",
    template: "PHA+SGk8L3A+",
    attachments: [{contentName: "Form.xlsx", contentType: "application/vnd.ms-excel", attachment: [80, 75]}]
};

@test:Config {}
isolated function testWithoutDebugRecipientsAnEmailGoesAsBuilt() {
    test:assertEquals(routed(ONBOARDING, []), ONBOARDING);
}

@test:Config {}
isolated function testDebugModeSendsOnlyToTheDebugRecipients() {
    // Staging can send real emails for real ATS candidates. Debug mode keeps every one of them
    // inside the team, and the subject still says who it was meant for.
    EmailPayload sent = routed(ONBOARDING, ["qa@example.com", "dev@example.com"]);
    test:assertEquals(sent.to, ["qa@example.com", "dev@example.com"]);
    test:assertEquals(sent.cc, []);
    test:assertEquals(sent.subject,
            "[DEBUG → nimali@example.com, cc offers@example.com, hr@example.com] Welcome Aboard - Nimali Perera");
    test:assertEquals(sent.'from, ONBOARDING.'from);
    test:assertEquals(sent.template, ONBOARDING.template);
    test:assertEquals(sent.attachments, ONBOARDING.attachments);
}

@test:Config {}
isolated function testDebugModeNamesOnlyTheRecipientWhenNoOneIsCopied() {
    EmailPayload alert = {to: ["alerts@example.com"], 'from: "people-app@example.com", subject: "Alert", template: ""};
    test:assertEquals(routed(alert, ["qa@example.com"]).subject, "[DEBUG → alerts@example.com] Alert");
}

@test:Config {}
isolated function testBlankDebugRecipientsLeaveDebugModeOff() {
    // A placeholder such as [""] in a config file must not swallow real emails.
    test:assertEquals(routed(ONBOARDING, ["", "  "]), ONBOARDING);
}

@test:Config {}
isolated function testDebugRecipientsAreTrimmed() {
    test:assertEquals(routed(ONBOARDING, [" qa@example.com ", ""]).to, ["qa@example.com"]);
}

@test:Config {}
isolated function testAnEmailTravelsInTheShapeTheEmailServiceReads() {
    // The email service (digiops-infra operations/email-service, POST /send-email) binds cc and
    // attachments by these names, and each attachment's bytes as a JSON array.
    test:assertEquals(ONBOARDING.toJson(), {
        "to": ["nimali@example.com"],
        "cc": ["offers@example.com", "hr@example.com"],
        "from": "people-ops@example.com",
        "subject": "Welcome Aboard - Nimali Perera",
        "template": "PHA+SGk8L3A+",
        "attachments": [{"contentName": "Form.xlsx", "contentType": "application/vnd.ms-excel", "attachment": [80, 75]}]
    });
}

@test:Config {}
isolated function testABodyIsEncodedForTheEmailService() returns error? {
    test:assertEquals(check encodeTemplate("<p>Hi</p>"), "PHA+SGk8L3A+");
}

@test:Config {}
isolated function testDebugModeIsOnOnlyForNonBlankRecipients() {
    // The People Ops screen shows a banner naming these addresses when debug mode is on.
    test:assertEquals(activeDebugRecipients([" qa@example.com ", "", "  "]), ["qa@example.com"]);
    test:assertEquals(activeDebugRecipients([""]), []);
}

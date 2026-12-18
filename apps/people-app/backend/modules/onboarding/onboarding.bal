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
import people.storage;

import ballerina/lang.regexp;

# A placeholder in a template: an HTML comment holding a name in brackets, such as
# `<!-- [FIRST_NAME] -->`. Being a comment, an unfilled one stays hidden in the body, but not in
# the subject, so every one must be filled.
final regexp:RegExp PLACEHOLDER = re `<!--\s*\[([A-Z_]+)\]\s*-->`;

# Build a new joiner's onboarding email from their country and employment type's template.
#
# Names go into the HTML body escaped, as the candidate typed them on their application, and
# into the subject as plain text on one line. A placeholder the People App doesn't fill is an
# error, so a typo never reaches the joiner as raw markup.
#
# + joiner - The new joiner the email is for
# + template - Their country and employment type's template
# + files - The files in the template's folder, attached as they are
# + year - The current year, for the body's footer
# + return - The filled-in email, or an error naming a placeholder that can't be filled
public isolated function composeEmail(Joiner joiner, Template template, storage:StoredFile[] files, int year)
        returns OnboardingEmail|error {
    map<string> & readonly values = {
        "FIRST_NAME": joiner.firstName.trim(),
        "LAST_NAME": joiner.lastName.trim(),
        "YEAR": year.toString()
    };
    return {
        candidateVacancyId: joiner.candidateVacancyId,
        to: joiner.personalEmail.trim(),
        cc: addresses(template.cc),
        subject: check fill(template.subject, values, false),
        body: check fill(template.body, values, true),
        attachments: from storage:StoredFile file in files
            select {name: file.name, size: file.size}
    };
}

# Why a new joiner has no onboarding email, for the People Ops screen.
#
# + countryCode - The offer's country, or () when it has none
# + employmentType - The job requisition's employment type, or "" when it has none
# + return - The reason, in a sentence
public isolated function missingTemplateMessage(string? countryCode, string employmentType) returns string {
    if countryCode is () || countryCode.trim() == "" {
        return "The offer has no country, so no onboarding email can be chosen.";
    }
    if employmentType.trim() == "" {
        return "The job requisition has no employment type, so no onboarding email can be chosen.";
    }
    return string `There's no onboarding email for ${countryCode} ${employmentType} offers yet.`;
}

# Fill every placeholder in a template's text.
#
# + text - Subject or body, with placeholders
# + values - Value for each placeholder name
# + html - Whether the text is HTML, so values are escaped, rather than a one-line subject
# + return - The filled-in text, or an error naming the first placeholder with no value
isolated function fill(string text, map<string> & readonly values, boolean html) returns string|error {
    foreach regexp:Groups groups in PLACEHOLDER.findAllGroups(text) {
        string name = placeholderName(groups);
        if !values.hasKey(name) {
            return error(string `The onboarding email template has [${name}], which the People App can't fill in`);
        }
    }
    return PLACEHOLDER.replaceAll(text, isolated function(regexp:Groups groups) returns string {
        string value = values[placeholderName(groups)] ?: "";
        return html ? escapeHtml(value) : oneLine(value);
    });
}

# The name inside a matched placeholder.
#
# + groups - A placeholder match
# + return - The name between the brackets
isolated function placeholderName(regexp:Groups groups) returns string {
    regexp:Span? name = groups[1];
    return name is regexp:Span ? name.substring() : "";
}

# Text made safe to place in HTML.
#
# + value - Plain text
# + return - The text with HTML's special characters escaped
isolated function escapeHtml(string value) returns string {
    string escaped = re `&`.replaceAll(value, "&amp;");
    escaped = re `<`.replaceAll(escaped, "&lt;");
    escaped = re `>`.replaceAll(escaped, "&gt;");
    escaped = re `"`.replaceAll(escaped, "&quot;");
    return re `'`.replaceAll(escaped, "&#39;");
}

# Text kept on one line, for a subject.
#
# + value - Plain text
# + return - The text with each line break replaced by a space
isolated function oneLine(string value) returns string => re `[\r\n]`.replaceAll(value, " ");

# The addresses in a template's cc.
#
# + cc - Addresses separated by commas or semicolons, or ()
# + return - Each address, trimmed, without empty entries
isolated function addresses(string? cc) returns string[] {
    if cc is () {
        return [];
    }
    return from string part in re `[,;]`.split(cc)
        let string address = part.trim()
        where address != ""
        select address;
}

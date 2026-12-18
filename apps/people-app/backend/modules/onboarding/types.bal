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

# The new joiner an onboarding email is for.
public type Joiner record {|
    # ATS application ID
    int candidateVacancyId;
    # First name, as the ATS has it
    string firstName;
    # Last name, as the ATS has it
    string lastName;
    # Personal email, or "" when the ATS has none
    string personalEmail;
|};

# What an onboarding email is built from: one country and employment type's template.
public type Template record {|
    # Subject line, with placeholders such as <!-- [FIRST_NAME] -->
    string subject;
    # HTML body, with the same placeholders
    string body;
    # Addresses to copy, separated by commas or semicolons, or () for none
    string? cc;
|};

# A file the onboarding email attaches.
public type OnboardingAttachment record {|
    # File name, as the joiner sees it
    string name;
    # Size in bytes
    int size;
|};

# The onboarding email for one new joiner, filled in as it would be sent.
public type OnboardingEmail record {|
    # ATS application ID of the new joiner
    int candidateVacancyId;
    # The joiner's personal email, or "" when the ATS has none
    string to;
    # Addresses copied on the email
    string[] cc;
    # Subject line, plain text
    string subject;
    # HTML body
    string body;
    # The files attached, from the template's folder in onboarding storage
    OnboardingAttachment[] attachments;
|};

# What HR can change in a new joiner's onboarding email before sending it.
public type OnboardingEmailDraft record {|
    # Subject line, plain text on one line
    string subject;
    # HTML body
    string body;
    # Addresses copied on the email
    string[] cc;
|};


# Where the onboarding email shown for a new joiner comes from.
public enum OnboardingEmailStatus {
    # Built from the template; nothing is saved
    TEMPLATE,
    # HR's saved draft
    DRAFT,
    # Sent; it can't be changed
    SENT
}

# A new joiner's onboarding email as the People Ops screen shows it.
public type OnboardingEmailView record {|
    *OnboardingEmail;
    # Whether it is built from the template, HR's draft, or what was sent
    OnboardingEmailStatus status;
    # Who sent it, once sent
    string? sentBy;
    # When it was sent, "yyyy-MM-dd HH:mm:ss", once sent
    string? sentOn;
    # Debug mode: the addresses every People App email goes to instead; empty when it is off
    string[] debugRecipients;
|};

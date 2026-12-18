// Copyright (c) 2025 WSO2 LLC. (https://www.wso2.com).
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
import people.authorization;
import people.database;
import people.email;
import people.onboarding;
import people.storage;

import ballerina/http;
import ballerina/log;
import ballerina/time;

# A new joiner's onboarding email filled in from their template, with the files it attaches.
type BuiltOnboardingEmail record {|
    # The email, filled in from the template
    onboarding:OnboardingEmail email;
    # The files in the template's folder
    storage:StoredFile[] files;
|};

# Sending found the onboarding email already sent.
type AlreadySentError distinct error;

# A step of sending failed before the email went out. Its message is what HR is told.
type SendStepError distinct error;

# The onboarding email went out, but recording it as sent failed.
type NotRecordedError distinct error;

# The response to a send: the email as sent, with 200 rather than POST's usual 201.
type OnboardingEmailSent record {|
    *http:Ok;
    # The email as sent
    onboarding:OnboardingEmailView body;
|};

# The caller's email, when they may work on onboarding emails.
#
# + ctx - Request context
# + action - What they are doing, for the refusal, e.g. "view"
# + return - The caller's email, 403 when they are not a People Ops admin, or 500
isolated function onboardingAdmin(http:RequestContext ctx, string action)
        returns string|http:Forbidden|http:InternalServerError {
    authorization:CustomJwtPayload|error userInfo = ctx.getWithType(authorization:HEADER_USER_INFO);
    if userInfo is error {
        return <http:InternalServerError>{body: {message: ERROR_USER_INFORMATION_HEADER_NOT_FOUND}};
    }
    if !authorization:checkPermissions([authorization:authorizedRoles.ADMIN_ROLE], userInfo.groups) {
        log:printWarn(string `User is not authorized to ${action} onboarding emails`, invokerEmail = userInfo.email);
        return <http:Forbidden>{body: {message: string `You are not authorized to ${action} onboarding emails`}};
    }
    return userInfo.email;
}

# Build a new joiner's onboarding email from their country and employment type's template.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + return - The email and its files; 404 with the reason when the application isn't a new joiner
# or no template matches; or 500
isolated function buildOnboardingEmail(int candidateVacancyId)
        returns BuiltOnboardingEmail|http:NotFound|http:InternalServerError {
    ats:NewJoiner|error? joiner = ats:getNewJoiner(candidateVacancyId);
    if joiner is error {
        string customError = "Error getting the new joiner";
        log:printError(customError, joiner, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    if joiner is () {
        return <http:NotFound>{body: {message: "This application isn't a new joiner"}};
    }

    string? countryCode = joiner.offerCountry;
    database:OnboardingEmailTemplate|error? template = ();
    if countryCode is string && countryCode.trim() != "" && joiner.employmentType.trim() != "" {
        template = database:getOnboardingEmailTemplate(countryCode, joiner.employmentType);
    }
    if template is error {
        string customError = "Error getting the onboarding email template";
        log:printError(customError, template, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    if template is () {
        return <http:NotFound>{body: {message: onboarding:missingTemplateMessage(countryCode, joiner.employmentType)}};
    }

    storage:StoredFile[]|error files = storage:listFiles(template.documentLink);
    if files is error {
        string customError = "Error reading the onboarding email's attachments";
        log:printError(customError, files, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    onboarding:OnboardingEmail|error composed = onboarding:composeEmail(
            {
                candidateVacancyId: joiner.candidateVacancyId,
                firstName: joiner.firstName,
                lastName: joiner.lastName,
                personalEmail: joiner.personalEmail
            },
            {subject: template.subject, body: template.template, cc: template.cc},
            files,
            time:utcToCivil(time:utcNow()).year
    );
    if composed is error {
        // The only failure is a placeholder the template can't have filled, which HR can fix.
        log:printError("Error filling in the onboarding email", composed, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: composed.message()}};
    }
    return {email: composed, files};
}

# A new joiner's onboarding email as the People Ops screen shows it: what was sent once it is sent,
# otherwise HR's draft, otherwise the template.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + return - The email; 404 with the reason when it can't be built; or 500
isolated function onboardingEmailView(int candidateVacancyId)
        returns onboarding:OnboardingEmailView|http:NotFound|http:InternalServerError {
    database:RecruitOnboardingEmail|error? saved = database:getRecruitOnboardingEmail(candidateVacancyId);
    if saved is error {
        string customError = "Error getting the saved onboarding email";
        log:printError(customError, saved, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    if saved is database:RecruitOnboardingEmail && saved.status == database:ONBOARDING_EMAIL_SENT {
        // What was sent stands as it went out, whatever the template or the ATS say now.
        onboarding:OnboardingEmailView|error sent = sentView(saved);
        if sent is error {
            string customError = "Error reading the sent onboarding email";
            log:printError(customError, sent, candidateVacancyId = candidateVacancyId);
            return <http:InternalServerError>{body: {message: customError}};
        }
        return sent;
    }
    BuiltOnboardingEmail|http:NotFound|http:InternalServerError built = buildOnboardingEmail(candidateVacancyId);
    if built !is BuiltOnboardingEmail {
        return built;
    }
    return unsentViewOrError(candidateVacancyId, built.email, saved);
}

# A new joiner's unsent onboarding email after HR changed it, read back from the database.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + built - The email built from the template
# + whenSent - The refusal when the email turns out to be sent already
# + return - The email, 409 when it was sent meanwhile, or 500
isolated function changedOnboardingEmailView(int candidateVacancyId, onboarding:OnboardingEmail built, string whenSent)
        returns onboarding:OnboardingEmailView|http:Conflict|http:InternalServerError {
    database:RecruitOnboardingEmail|error? saved = database:getRecruitOnboardingEmail(candidateVacancyId);
    if saved is error {
        string customError = "Error getting the saved onboarding email";
        log:printError(customError, saved, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    if saved is database:RecruitOnboardingEmail && saved.status == database:ONBOARDING_EMAIL_SENT {
        return <http:Conflict>{body: {message: whenSent}};
    }
    return unsentViewOrError(candidateVacancyId, built, saved);
}

# Save HR's draft of a new joiner's onboarding email.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + draft - The draft as HR sent it
# + updatedBy - Who saved it
# + return - The email with the draft; 400 saying what to fix; 404 when the email can't be built;
# 409 when it is already sent; or 500
isolated function saveOnboardingEmailDraft(int candidateVacancyId, onboarding:OnboardingEmailDraft draft,
        string updatedBy) returns onboarding:OnboardingEmailView|http:BadRequest|http:NotFound|http:Conflict
        |http:InternalServerError {
    onboarding:OnboardingEmailDraft|error checked = onboarding:checkDraft(draft);
    if checked is error {
        return <http:BadRequest>{body: {message: checked.message()}};
    }
    // Only a joiner whose email can be built gets a draft, so no row is kept for any other ID.
    BuiltOnboardingEmail|http:NotFound|http:InternalServerError built = buildOnboardingEmail(candidateVacancyId);
    if built !is BuiltOnboardingEmail {
        return built;
    }
    error? saved = database:saveOnboardingEmailDraft(candidateVacancyId, checked.toJson(), updatedBy);
    if saved is error {
        string customError = "Error saving the onboarding email draft";
        log:printError(customError, saved, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    return changedOnboardingEmailView(candidateVacancyId, built.email,
            "This onboarding email has already been sent, so it can't be changed");
}

# Throw away HR's draft, so the new joiner's onboarding email is built from the template again.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + updatedBy - Who reset it
# + return - The email from the template; 404 when it can't be built; 409 when it is already sent; or 500
isolated function resetOnboardingEmailDraft(int candidateVacancyId, string updatedBy)
        returns onboarding:OnboardingEmailView|http:NotFound|http:Conflict|http:InternalServerError {
    BuiltOnboardingEmail|http:NotFound|http:InternalServerError built = buildOnboardingEmail(candidateVacancyId);
    if built !is BuiltOnboardingEmail {
        return built;
    }
    error? reset = database:resetOnboardingEmailDraft(candidateVacancyId, updatedBy);
    if reset is error {
        string customError = "Error resetting the onboarding email";
        log:printError(customError, reset, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    return changedOnboardingEmailView(candidateVacancyId, built.email,
            "This onboarding email has already been sent, so it can't be reset");
}

# Send a new joiner's onboarding email and record it as sent, once. Their row stays locked from the
# check that nothing was sent until the send is recorded, so a second Send meanwhile is refused.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + sentBy - Who is sending it
# + return - The email as sent; 400 when the joiner has no personal email; 404 when it can't be
# built; 409 when it is sent or being sent; or 500
isolated function sendOnboardingEmail(int candidateVacancyId, string sentBy)
        returns OnboardingEmailSent|http:BadRequest|http:NotFound|http:Conflict|http:InternalServerError {
    string 'from = onboarding:onboardingEmailFrom.trim();
    if 'from == "" {
        log:printError("onboardingEmailFrom isn't set, so onboarding emails can't be sent");
        return <http:InternalServerError>{body: {message: "The People App has no sender address for onboarding emails"}};
    }
    BuiltOnboardingEmail|http:NotFound|http:InternalServerError built = buildOnboardingEmail(candidateVacancyId);
    if built !is BuiltOnboardingEmail {
        return built;
    }
    if built.email.to == "" {
        return <http:BadRequest>{
            body: {message: "The ATS has no personal email for this new joiner, so the onboarding email can't be sent"}
        };
    }
    error? added = database:addRecruitIfMissing(candidateVacancyId, sentBy);
    if added is error {
        string customError = "Error sending the onboarding email";
        log:printError(customError, added, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }

    // Any failure inside rolls the transaction back, which releases the row, and on fail answers.
    transaction {
        database:RecruitOnboardingEmail saved = check database:lockRecruitOnboardingEmail(candidateVacancyId);
        if saved.status == database:ONBOARDING_EMAIL_SENT {
            fail error AlreadySentError("This onboarding email has already been sent");
        }
        onboarding:OnboardingEmailView|error outgoing = unsentView(built.email, saved);
        if outgoing is error {
            fail error SendStepError("Error reading the onboarding email draft", outgoing);
        }
        email:EmailAttachment[]|error attachments = readAttachments(built.files);
        if attachments is error {
            fail error SendStepError("Error reading the onboarding email's attachments", attachments);
        }
        error? delivered = deliver(outgoing, 'from, attachments);
        if delivered is error {
            fail error SendStepError("Couldn't send the onboarding email. Try again.", delivered);
        }
        onboarding:OnboardingEmail sent = {
            candidateVacancyId,
            to: outgoing.to,
            cc: outgoing.cc,
            subject: outgoing.subject,
            body: outgoing.body,
            attachments: outgoing.attachments
        };
        error? recorded = database:markOnboardingEmailSent(candidateVacancyId, sent.toJson(), sentBy);
        if recorded is error {
            fail error NotRecordedError("Recording the send failed", recorded);
        }
        error? committed = commit;
        if committed is error {
            fail error NotRecordedError("Committing the send failed", committed);
        }
    } on fail error failure {
        return refusedSend(candidateVacancyId, failure);
    }
    log:printInfo("Onboarding email sent", candidateVacancyId = candidateVacancyId);

    onboarding:OnboardingEmailView|http:NotFound|http:InternalServerError view = onboardingEmailView(candidateVacancyId);
    if view is onboarding:OnboardingEmailView {
        return <OnboardingEmailSent>{body: view};
    }
    return view;
}

# The view of an email that was sent: the email as it went out, with who sent it and when.
#
# + saved - What the database keeps for the joiner, with status SENT
# + return - The view, or an error when the saved email can't be read
isolated function sentView(database:RecruitOnboardingEmail saved) returns onboarding:OnboardingEmailView|error {
    onboarding:OnboardingEmail sent = check saved.onboardingEmail.cloneWithType();
    return {
        ...sent,
        status: onboarding:SENT,
        sentBy: saved.sentBy,
        sentOn: saved.sentOn,
        debugRecipients: email:debugRecipients()
    };
}

# The view of an unsent email: HR's draft in the email built from the template, or that email.
#
# + built - The email built from the template
# + saved - What the database keeps for the joiner, or () when they have no row
# + return - The view, or an error when the saved draft can't be read
isolated function unsentView(onboarding:OnboardingEmail built, database:RecruitOnboardingEmail? saved)
        returns onboarding:OnboardingEmailView|error {
    if saved is database:RecruitOnboardingEmail && saved.status == database:ONBOARDING_EMAIL_DRAFT {
        onboarding:OnboardingEmailDraft draft = check saved.onboardingEmail.cloneWithType();
        return {
            ...onboarding:withDraft(built, draft),
            status: onboarding:DRAFT,
            sentBy: (),
            sentOn: (),
            debugRecipients: email:debugRecipients()
        };
    }
    return {...built, status: onboarding:TEMPLATE, sentBy: (), sentOn: (), debugRecipients: email:debugRecipients()};
}

# `unsentView`, with a failure logged and turned into a 500.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + built - The email built from the template
# + saved - What the database keeps for the joiner, or () when they have no row
# + return - The view, or 500
isolated function unsentViewOrError(int candidateVacancyId, onboarding:OnboardingEmail built,
        database:RecruitOnboardingEmail? saved) returns onboarding:OnboardingEmailView|http:InternalServerError {
    onboarding:OnboardingEmailView|error view = unsentView(built, saved);
    if view is error {
        string customError = "Error reading the onboarding email draft";
        log:printError(customError, view, candidateVacancyId = candidateVacancyId);
        return <http:InternalServerError>{body: {message: customError}};
    }
    return view;
}

# Read every file an onboarding email attaches.
#
# + files - The files in the template's folder
# + return - The attachments, or an error when a file can't be read
isolated function readAttachments(storage:StoredFile[] files) returns email:EmailAttachment[]|error {
    email:EmailAttachment[] attachments = [];
    foreach storage:StoredFile file in files {
        attachments.push({contentName: file.name, contentType: file.contentType, attachment: check storage:readFile(file.path)});
    }
    return attachments;
}

# Hand an onboarding email to the email service.
#
# + message - The email to send
# + 'from - The sender address
# + attachments - Its files
# + return - An error when it couldn't be sent
isolated function deliver(onboarding:OnboardingEmailView message, string 'from, email:EmailAttachment[] attachments)
        returns error? {
    return email:sendEmail({
        to: [message.to],
        cc: message.cc,
        'from,
        subject: message.subject,
        template: check email:encodeTemplate(message.body),
        attachments
    });
}

# The response to a send that failed.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + failure - Why it failed
# + return - 409 when it is sent or being sent, otherwise 500 saying what went wrong
isolated function refusedSend(int candidateVacancyId, error failure) returns http:Conflict|http:InternalServerError {
    if failure is database:OnboardingEmailBusyError {
        return <http:Conflict>{body: {message: "This onboarding email is already being sent"}};
    }
    if failure is AlreadySentError {
        return <http:Conflict>{body: {message: failure.message()}};
    }
    if failure is NotRecordedError {
        return sentButNotRecorded(candidateVacancyId, failure);
    }
    string message = failure is SendStepError ? failure.message() : "Error sending the onboarding email";
    log:printError(message, failure, candidateVacancyId = candidateVacancyId);
    return <http:InternalServerError>{body: {message}};
}

# The response when the email went out but recording it failed. Sending it again would send it twice,
# so HR is told not to.
#
# + candidateVacancyId - ATS application ID of the new joiner
# + err - Why it couldn't be recorded
# + return - 500 saying so
isolated function sentButNotRecorded(int candidateVacancyId, error err) returns http:InternalServerError {
    log:printError("The onboarding email was sent but couldn't be recorded as sent", err,
            candidateVacancyId = candidateVacancyId);
    return <http:InternalServerError>{
        body: {
            message: "The onboarding email was sent, but the People App couldn't record it. "
                + "Don't send it again; ask the People App team to record it."
        }
    };
}

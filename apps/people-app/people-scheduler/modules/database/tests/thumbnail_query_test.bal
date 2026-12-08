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

@test:Config {}
function thumbnailCandidatesLeaveOutLeaversAndThePlaceholderEmail() {
    string text = string:'join("?", ...getThumbnailCandidatesQuery().strings);
    test:assertTrue(text.includes("employee_status <> 'Left'"), "leavers should not be checked");
    test:assertTrue(text.includes("LOWER(TRIM(e.work_email)) <> ?"), "the placeholder email should be left out");
    test:assertEquals(getThumbnailCandidatesQuery().insertions, [FUTURE_JOINER_EMAIL]);
}

@test:Config {}
function aThumbnailIsOnlyWrittenWhenItChanged() {
    string text = string:'join("?",
            ...updateEmployeeThumbnailQuery(7, "https://lh3.googleusercontent.com/a-/new", "system-scheduler").strings);
    test:assertTrue(text.includes("WHERE id = ?"), "the row should be found by its primary key");
    // NULL-safe, so a first photo over an empty thumbnail still counts as a change.
    test:assertTrue(text.includes("NOT (employee_thumbnail <=> ?)"),
            "an unchanged thumbnail should not be written, so no audit row is added for it");
}

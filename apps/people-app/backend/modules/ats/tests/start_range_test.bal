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

// The start-date bounds GET new-joiners accepts. A bad one gets a 400 with this message, so the
// caller learns which date was wrong instead of getting an empty list.

@test:Config {}
isolated function testStartRangeAcceptsNoDatesOrEitherDate() {
    test:assertEquals(startRangeError((), ()), ());
    test:assertEquals(startRangeError("2026-11-14", ()), ());
    test:assertEquals(startRangeError((), "2027-01-31"), ());
}

@test:Config {}
isolated function testStartRangeAllowsTheSameDayOnBothSides() {
    test:assertEquals(startRangeError("2026-12-01", "2026-12-01"), ());
}

@test:Config {}
isolated function testStartRangeRejectsWhatIsNotACalendarDate() {
    test:assertEquals(startRangeError("2026-02-30", ()), "startFrom must be a date, yyyy-MM-dd");
    test:assertEquals(startRangeError("", ()), "startFrom must be a date, yyyy-MM-dd");
    test:assertEquals(startRangeError((), "14/11/2026"), "startTo must be a date, yyyy-MM-dd");
    test:assertEquals(startRangeError((), "2026-11-14T00:00:00Z"), "startTo must be a date, yyyy-MM-dd");
}

@test:Config {}
isolated function testStartRangeRejectsFromAfterTo() {
    test:assertEquals(startRangeError("2026-12-01", "2026-11-30"), "startFrom must be on or before startTo");
}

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
import ballerina/time;

# Fetch the candidates whose latest ATS offer is accepted, optionally within a range of start
# dates. Check the dates with `startRangeError` first.
#
# + startFrom - Earliest start date to include, yyyy-MM-dd, or () for no lower limit
# + startTo - Latest start date to include, yyyy-MM-dd, or () for no upper limit
# + return - The new joiners, soonest start first, or an error
public isolated function getNewJoiners(string? startFrom = (), string? startTo = ())
        returns NewJoiner[]|error {
    stream<NewJoiner, error?> resultStream = atsDbClient->query(getNewJoinersQuery(startFrom, startTo));
    return check from NewJoiner joiner in resultStream
        select joiner;
}

# Fetch one new joiner by their ATS application.
#
# + candidateVacancyId - ATS application ID
# + return - The new joiner, () when the application isn't a new joiner, or an error
public isolated function getNewJoiner(int candidateVacancyId) returns NewJoiner|error? {
    NewJoiner|sql:Error joiner = atsDbClient->queryRow(getNewJoinerQuery(candidateVacancyId));
    if joiner is sql:NoRowsError {
        return;
    }
    return joiner;
}

# Why a pair of start-date bounds can't be used, for a 400 response.
#
# + startFrom - Earliest start date asked for, or () when there is none
# + startTo - Latest start date asked for, or () when there is none
# + return - The message naming the bad date, or () when both bounds are usable
public isolated function startRangeError(string? startFrom, string? startTo) returns string? {
    if startFrom is string && !isCalendarDate(startFrom) {
        return "startFrom must be a date, yyyy-MM-dd";
    }
    if startTo is string && !isCalendarDate(startTo) {
        return "startTo must be a date, yyyy-MM-dd";
    }
    // Both are yyyy-MM-dd by now, so they order as strings.
    if startFrom is string && startTo is string && startFrom > startTo {
        return "startFrom must be on or before startTo";
    }
    return;
}

# Whether a string is a real calendar date written as yyyy-MM-dd. The same check as
# `isValidCalendarDate` in the default module, which this module can't import.
#
# + date - The string to check
# + return - `true` for a real date in that exact form
isolated function isCalendarDate(string date) returns boolean {
    time:Civil|error civil = time:civilFromString(date + "T00:00:00Z");
    if civil is error {
        return false;
    }
    return string `${civil.year}-${civil.month.toString().padStart(2, "0")}-${civil.day.toString().padStart(2, "0")}` == date;
}

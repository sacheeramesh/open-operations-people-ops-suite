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

const string FIRST_PAGE_PATH = "/v1/people:listDirectoryPeople?sources=DIRECTORY_SOURCE_TYPE_DOMAIN_PROFILE"
    + "&readMask=emailAddresses,photos&pageSize=1000";

isolated function personWith(string email) returns Person => {emailAddresses: [{metadata: {primary: true}, value: email}]};

@test:Config {}
function theDirectoryIsListedAThousandProfilesAPage() returns error? {
    test:assertEquals(check directoryPagePath(()), FIRST_PAGE_PATH);
}

@test:Config {}
function aLaterPageIsAskedForByItsToken() returns error? {
    test:assertEquals(check directoryPagePath("a/b+c="), FIRST_PAGE_PATH + "&pageToken=a%2Fb%2Bc%3D");
}

@test:Config {}
function aDirectoryOnOnePageIsReadInOneCall() returns error? {
    Person[] people = check collectDirectory(isolated function(string? pageToken) returns DirectoryPage|error {
        if pageToken is string {
            return error("asked for a second page");
        }
        return {people: [personWith("a@wso2.com")]};
    });
    test:assertEquals(people, [personWith("a@wso2.com")]);
}

@test:Config {}
function everyPageIsReadInTurn() returns error? {
    Person[] people = check collectDirectory(isolated function(string? pageToken) returns DirectoryPage|error {
        if pageToken is () {
            return {people: [personWith("a@wso2.com")], nextPageToken: "page2"};
        }
        if pageToken == "page2" {
            return {people: [personWith("b@wso2.com")]};
        }
        return error(string `unexpected page token ${pageToken}`);
    });
    test:assertEquals(people, [personWith("a@wso2.com"), personWith("b@wso2.com")]);
}

@test:Config {}
function anEmptyTokenEndsTheListing() returns error? {
    Person[] people = check collectDirectory(isolated function(string? pageToken) returns DirectoryPage|error {
        if pageToken is string {
            return error("asked for a page after an empty token");
        }
        return {people: [personWith("a@wso2.com")], nextPageToken: ""};
    });
    test:assertEquals(people.length(), 1);
}

@test:Config {}
function aFailedPageFailsTheWholeListing() {
    Person[]|error people = collectDirectory(isolated function(string? pageToken) returns DirectoryPage|error {
        if pageToken is () {
            return {people: [personWith("a@wso2.com")], nextPageToken: "page2"};
        }
        return error("503 Service Unavailable");
    });
    test:assertTrue(people is error);
}

@test:Config {}
function aDirectoryThatNeverEndsIsAnError() {
    Person[]|error people = collectDirectory(isolated function(string? pageToken) returns DirectoryPage|error {
        return {people: [], nextPageToken: "again"};
    });
    test:assertTrue(people is error);
}

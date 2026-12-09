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

const string OLD_PHOTO = "https://lh3.googleusercontent.com/a-/old=s100";
const string NEW_PHOTO = "https://lh3.googleusercontent.com/a-/new=s100";

isolated function onRecord(string workEmail, string? thumbnail, int id = 1) returns EmployeePhoto =>
    {id, workEmail, thumbnail};

@test:Config {}
function aPhotoIsSetForAnEmployeeWithoutOne() {
    test:assertEquals(planThumbnailChanges([onRecord("jane@wso2.com", ())], {"jane@wso2.com": NEW_PHOTO}),
            {changes: [{id: 1, previous: (), thumbnail: NEW_PHOTO}], notInDirectory: 0, withoutGooglePhoto: 0});
}

@test:Config {}
function aChangedGooglePhotoReplacesTheOldOne() {
    test:assertEquals(planThumbnailChanges([onRecord("jane@wso2.com", OLD_PHOTO)], {"jane@wso2.com": NEW_PHOTO}),
            {changes: [{id: 1, previous: OLD_PHOTO, thumbnail: NEW_PHOTO}], notInDirectory: 0, withoutGooglePhoto: 0});
}

@test:Config {}
function anUnchangedPhotoIsLeftAlone() {
    test:assertEquals(planThumbnailChanges([onRecord("jane@wso2.com", OLD_PHOTO)], {"jane@wso2.com": OLD_PHOTO}),
            {changes: [], notInDirectory: 0, withoutGooglePhoto: 0});
}

@test:Config {}
function aRemovedGooglePhotoKeepsTheLastOne() {
    map<string?> noPhoto = {"jane@wso2.com": ()};
    test:assertEquals(planThumbnailChanges([onRecord("jane@wso2.com", OLD_PHOTO)], noPhoto),
            {changes: [], notInDirectory: 0, withoutGooglePhoto: 1});
}

@test:Config {}
function noPhotoOnEitherSideIsLeftAlone() {
    map<string?> noPhoto = {"jane@wso2.com": ()};
    test:assertEquals(planThumbnailChanges([onRecord("jane@wso2.com", ())], noPhoto),
            {changes: [], notInDirectory: 0, withoutGooglePhoto: 1});
}

@test:Config {}
function anEmployeeNotInTheDirectoryKeepsTheirPhoto() {
    test:assertEquals(planThumbnailChanges([onRecord("jane@wso2.com", OLD_PHOTO)], {}),
            {changes: [], notInDirectory: 1, withoutGooglePhoto: 0});
}

@test:Config {}
function theWorkEmailIsMatchedWhateverItsCase() {
    test:assertEquals(planThumbnailChanges([onRecord(" Jane@WSO2.com ", ())], {"jane@wso2.com": NEW_PHOTO}),
            {changes: [{id: 1, previous: (), thumbnail: NEW_PHOTO}], notInDirectory: 0, withoutGooglePhoto: 0});
}

@test:Config {}
function eachEmployeeGetsTheirOwnPhoto() {
    EmployeePhoto[] employees = [
        onRecord("jane@wso2.com", OLD_PHOTO, 1),
        onRecord("john@wso2.com", (), 2),
        onRecord("left.out@wso2.com", (), 3)
    ];
    map<string?> directory = {"jane@wso2.com": OLD_PHOTO, "john@wso2.com": NEW_PHOTO};
    test:assertEquals(planThumbnailChanges(employees, directory),
            {changes: [{id: 2, previous: (), thumbnail: NEW_PHOTO}], notInDirectory: 1, withoutGooglePhoto: 0});
}

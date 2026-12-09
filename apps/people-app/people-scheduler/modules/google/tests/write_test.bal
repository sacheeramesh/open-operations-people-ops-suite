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

// A database that saves every thumbnail, except that saving fails for the employees in failing,
// and the rows of those in alreadyHeld already hold the photo.
isolated function fakeDatabase(int[] & readonly failing = [], int[] & readonly alreadyHeld = [])
        returns ThumbnailWriter {
    return isolated function(int employeePkId, string thumbnail) returns boolean|error {
        if failing.indexOf(employeePkId) !is () {
            return error("Lock wait timeout exceeded");
        }
        return alreadyHeld.indexOf(employeePkId) is ();
    };
}

isolated function changeOf(int id, string? previous = "https://x/old") returns ThumbnailChange =>
    {id, previous, thumbnail: string `https://x/new${id}`};

@test:Config {}
function aFirstPhotoCountsAsSet() {
    WriteSummary written = writeThumbnails([changeOf(1, ())], fakeDatabase());
    test:assertEquals([written.set, written.changed, written.alreadyHeld, written.failures.length()], [1, 0, 0, 0]);
}

@test:Config {}
function aReplacedPhotoCountsAsChanged() {
    WriteSummary written = writeThumbnails([changeOf(1)], fakeDatabase());
    test:assertEquals([written.set, written.changed, written.alreadyHeld, written.failures.length()], [0, 1, 0, 0]);
}

@test:Config {}
function aRowThatAlreadyHeldThePhotoIsNotCountedAsWritten() {
    WriteSummary written = writeThumbnails([changeOf(1)], fakeDatabase(alreadyHeld = [1]));
    test:assertEquals([written.set, written.changed, written.alreadyHeld, written.failures.length()], [0, 0, 1, 0]);
}

@test:Config {}
function aFailedSaveIsRecordedAndTheRestAreStillSaved() {
    WriteSummary written = writeThumbnails([changeOf(1, ()), changeOf(2), changeOf(3)], fakeDatabase(failing = [2]));
    test:assertEquals([written.set, written.changed], [1, 1]);
    test:assertEquals(from WriteFailure failure in written.failures select failure.id, [2]);
    test:assertEquals(written.failures[0].cause.message(), "Lock wait timeout exceeded");
}

@test:Config {}
function eachEmployeeIsSavedWithTheirOwnPhoto() {
    ThumbnailWriter checkingDatabase = isolated function(int employeePkId, string thumbnail) returns boolean|error {
        return thumbnail == string `https://x/new${employeePkId}` ? true : error("saved someone else's photo");
    };
    WriteSummary written = writeThumbnails([changeOf(1), changeOf(2), changeOf(3)], checkingDatabase);
    test:assertEquals([written.changed, written.failures.length()], [3, 0]);
}

@test:Config {}
function everySaveFailingFailsTheSync() {
    WriteSummary written = writeThumbnails([changeOf(1), changeOf(2)], fakeDatabase(failing = [1, 2]));
    test:assertTrue(everyWriteFailed(written));
}

@test:Config {}
function oneSaveGoingThroughDoesNotFailTheSync() {
    WriteSummary written = writeThumbnails([changeOf(1), changeOf(2)], fakeDatabase(failing = [1]));
    test:assertFalse(everyWriteFailed(written));
}

@test:Config {}
function aRowAlreadyHoldingThePhotoDoesNotFailTheSync() {
    WriteSummary written = writeThumbnails([changeOf(1), changeOf(2)], fakeDatabase(failing = [1], alreadyHeld = [2]));
    test:assertFalse(everyWriteFailed(written));
}

@test:Config {}
function nothingToSaveDoesNotFailTheSync() {
    test:assertFalse(everyWriteFailed(writeThumbnails([], fakeDatabase())));
}

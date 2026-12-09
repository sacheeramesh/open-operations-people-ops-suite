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

final byte[] & readonly PICTURE_A = [1, 2, 3];
final byte[] & readonly PICTURE_B = [4, 5, 6];

// An image server serving the given pictures. A link it has no picture for answers as a dead one,
// and a link starting "slow:" times out.
isolated function fakeImageServer(map<byte[]> & readonly pictures) returns PictureFetcher {
    return isolated function(string photoUrl) returns byte[]|error {
        if photoUrl.startsWith("slow:") {
            return error("Timed out");
        }
        byte[]? picture = pictures[photoUrl];
        return picture ?: error DeadLink("404 Not Found");
    };
}

// An image server that must not be asked for anything.
isolated function noImageServer() returns PictureFetcher {
    return isolated function(string photoUrl) returns byte[]|error {
        return error("asked to download a picture");
    };
}

// Records the links an image server is asked for.
isolated class DownloadLog {
    private string[] asked = [];

    isolated function add(string photoUrl) {
        lock {
            self.asked.push(photoUrl);
        }
    }

    isolated function links() returns string[] {
        lock {
            return self.asked.clone();
        }
    }
}

// The fake image server above, noting each link it is asked for.
isolated function loggingImageServer(map<byte[]> & readonly pictures, DownloadLog downloads) returns PictureFetcher {
    final PictureFetcher serve = fakeImageServer(pictures);
    return isolated function(string photoUrl) returns byte[]|error {
        downloads.add(photoUrl);
        return serve(photoUrl);
    };
}

// The comparison.

@test:Config {}
function aNewLinkToTheSamePictureIsNotWritten() {
    test:assertEquals(isNewPicture(PICTURE_A, PICTURE_A.clone()), false);
}

@test:Config {}
function aDifferentPictureIsWritten() {
    test:assertEquals(isNewPicture(PICTURE_A, PICTURE_B), true);
}

@test:Config {}
function aDeadLinkOnRecordIsReplaced() {
    test:assertEquals(isNewPicture(error DeadLink("404 Not Found"), PICTURE_B), true);
}

@test:Config {}
function aDeadLinkOnRecordIsReplacedEvenWhenGooglesPictureDidNotDownload() {
    test:assertEquals(isNewPicture(error DeadLink("404 Not Found"), error("Timed out")), true);
}

@test:Config {}
function aPictureFromGoogleThatDidNotDownloadKeepsTheOneOnRecord() {
    test:assertTrue(isNewPicture(PICTURE_A, error("Timed out")) is error);
}

@test:Config {}
function aPictureOnRecordThatTimedOutIsNotTakenForDead() {
    test:assertTrue(isNewPicture(error("Timed out"), PICTURE_B) is error);
}

// The image server's answer.

@test:Config {}
function aPictureServedIsAccepted() {
    test:assertEquals(pictureStatus(200), ());
}

@test:Config {}
function aLinkTheServerDoesNotKnowIsDead() {
    test:assertTrue(pictureStatus(404) is DeadLink);
    test:assertTrue(pictureStatus(403) is DeadLink);
    test:assertTrue(pictureStatus(410) is DeadLink);
}

@test:Config {}
function aBusyOrFailingServerDoesNotMakeTheLinkDead() {
    error? tooMany = pictureStatus(429);
    error? unavailable = pictureStatus(503);
    test:assertTrue(tooMany is error && tooMany !is DeadLink);
    test:assertTrue(unavailable is error && unavailable !is DeadLink);
}

// The link.

@test:Config {}
function aPhotoLinkIsSplitIntoServerAndPath() returns error? {
    test:assertEquals(check splitUrl("https://lh3.googleusercontent.com/a-/ALV-Uj9=s100"),
            ["https://lh3.googleusercontent.com", "/a-/ALV-Uj9=s100"]);
}

@test:Config {}
function aLinkThatIsNotHttpsIsDead() {
    test:assertTrue(splitUrl("lh3.googleusercontent.com/a-/x") is DeadLink);
    test:assertTrue(splitUrl("") is DeadLink);
}

@test:Config {}
function anyOfGooglesPhotoServersIsAccepted() returns error? {
    test:assertEquals(check splitUrl("https://lh5.googleusercontent.com/a/x=s100"),
            ["https://lh5.googleusercontent.com", "/a/x=s100"]);
    test:assertEquals(check splitUrl("https://LH3.GoogleUserContent.com/a/x"),
            ["https://lh3.googleusercontent.com", "/a/x"]);
}

@test:Config {}
function aLinkOffGooglesPhotoServersIsNotLoaded() {
    test:assertTrue(splitUrl("https://intranet.example.com/photo.png") is DeadLink);
    test:assertTrue(splitUrl("https://localhost/photo.png") is DeadLink);
}

@test:Config {}
function aHostOnlyLookingLikeGooglesIsNotLoaded() {
    test:assertTrue(splitUrl("https://lh3.googleusercontent.com.example.com/x") is DeadLink);
    test:assertTrue(splitUrl("https://evil.example#.googleusercontent.com/x") is DeadLink);
    test:assertTrue(splitUrl("https://evil.example?.googleusercontent.com/x") is DeadLink);
    test:assertTrue(splitUrl("https://evil.example@lh3.googleusercontent.com/x") is DeadLink);
    test:assertTrue(splitUrl("https://lh3.googleusercontent.com:8443/x") is DeadLink);
    test:assertTrue(splitUrl("https://notgoogleusercontent.com/x") is DeadLink);
}

@test:Config {}
function theDownloaderRefusesALinkOffGooglesPhotoServersWithoutAsking() returns error? {
    PictureFetcher fetchPicture = check newPictureFetcher();
    test:assertTrue(fetchPicture("https://intranet.example.com/photo.png") is DeadLink);
}

// Batches.

@test:Config {}
function changesAreCheckedTenAtATime() {
    ThumbnailChange[] changes = from int id in 1 ... 25
        select {id, previous: "old", thumbnail: "new"};
    int[] sizes = from ThumbnailChange[] batch in inBatches(changes, PICTURE_DOWNLOADS_AT_ONCE)
        select batch.length();
    test:assertEquals(sizes, [10, 10, 5]);
}

@test:Config {}
function noChangesMakeNoBatches() {
    test:assertEquals(inBatches([], 10).length(), 0);
}

// The whole check.

@test:Config {}
function aFirstPhotoIsWrittenWithoutDownloadingAnything() {
    ThumbnailChange first = {id: 1, previous: (), thumbnail: "https://x/new"};
    CheckedChanges checked = checkPictures([first], noImageServer());
    test:assertEquals(checked, {changes: [first], samePicture: 0, unchecked: []});
}

@test:Config {}
function onlyChangedPicturesAreWritten() {
    PictureFetcher server = fakeImageServer({
        "https://x/old1": PICTURE_A, "https://x/new1": PICTURE_A,
        "https://x/old2": PICTURE_A, "https://x/new2": PICTURE_B
    });
    ThumbnailChange sameLook = {id: 1, previous: "https://x/old1", thumbnail: "https://x/new1"};
    ThumbnailChange newLook = {id: 2, previous: "https://x/old2", thumbnail: "https://x/new2"};
    CheckedChanges checked = checkPictures([sameLook, newLook], server);
    test:assertEquals(checked, {changes: [newLook], samePicture: 1, unchecked: []});
}

@test:Config {}
function aPhotoOnRecordThatNoLongerLoadsIsReplaced() {
    PictureFetcher server = fakeImageServer({"https://x/new": PICTURE_A});
    ThumbnailChange change = {id: 1, previous: "https://x/gone", thumbnail: "https://x/new"};
    test:assertEquals(checkPictures([change], server), {changes: [change], samePicture: 0, unchecked: []});
}

@test:Config {}
function thePhotoOnRecordIsDownloadedBeforeGooglesOne() {
    DownloadLog downloads = new;
    ThumbnailChange change = {id: 1, previous: "https://x/old", thumbnail: "https://x/new"};
    _ = checkPictures([change], loggingImageServer({"https://x/old": PICTURE_A, "https://x/new": PICTURE_A}, downloads));
    test:assertEquals(downloads.links(), ["https://x/old", "https://x/new"]);
}

@test:Config {}
function aDeadLinkOnRecordIsReplacedWithoutDownloadingGooglesPicture() {
    DownloadLog downloads = new;
    ThumbnailChange change = {id: 1, previous: "https://x/gone", thumbnail: "https://x/new"};
    CheckedChanges checked = checkPictures([change], loggingImageServer({"https://x/new": PICTURE_A}, downloads));
    test:assertEquals(checked.changes, [change]);
    test:assertEquals(downloads.links(), ["https://x/gone"]);
}

@test:Config {}
function aPictureThatCouldNotBeComparedIsLeftForTheNextRun() {
    PictureFetcher server = fakeImageServer({"https://x/old": PICTURE_A});
    ThumbnailChange change = {id: 7, previous: "https://x/old", thumbnail: "slow:https://x/new"};
    CheckedChanges checked = checkPictures([change], server);
    test:assertEquals(checked.changes, []);
    test:assertEquals(checked.samePicture, 0);
    test:assertEquals(from UncheckedChange unchecked in checked.unchecked select unchecked.id, [7]);
}

@test:Config {}
function everyChangeIsCheckedAcrossBatchesInOrder() {
    map<byte[]> pictures = {};
    ThumbnailChange[] changes = [];
    foreach int id in 1 ... 25 {
        pictures[string `https://x/old${id}`] = PICTURE_A;
        // Every third employee has a new picture; the rest only a new link.
        pictures[string `https://x/new${id}`] = id % 3 == 0 ? PICTURE_B : PICTURE_A;
        changes.push({id, previous: string `https://x/old${id}`, thumbnail: string `https://x/new${id}`});
    }
    CheckedChanges checked = checkPictures(changes, fakeImageServer(pictures.cloneReadOnly()));
    test:assertEquals(from ThumbnailChange change in checked.changes select change.id, [3, 6, 9, 12, 15, 18, 21, 24]);
    test:assertEquals(checked.samePicture, 17);
    test:assertEquals(checked.unchecked, []);
}

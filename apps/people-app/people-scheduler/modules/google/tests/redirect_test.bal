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

import ballerina/http;
import ballerina/test;

const string LH3 = "https://lh3.googleusercontent.com";
const string LH5 = "https://lh5.googleusercontent.com";

// Photo servers answering as given, noting every link they are asked for. A link with no answer
// is not found.
isolated function fakePhotoServers(map<PhotoAnswer> & readonly answers, DownloadLog asked) returns PhotoRequester {
    return isolated function(string server, string path) returns PhotoAnswer|error {
        string photoUrl = server + path;
        asked.add(photoUrl);
        PhotoAnswer? answer = answers[photoUrl];
        return answer ?: {statusCode: 404, location: (), contentType: (), contentLength: (), body: []};
    };
}

isolated function movedTo(string location) returns PhotoAnswer & readonly =>
    {statusCode: 302, location, contentType: (), contentLength: (), body: []};

isolated function served(byte[] & readonly body) returns PhotoAnswer & readonly =>
    {statusCode: 200, location: (), contentType: "image/jpeg", contentLength: body.length(), body};

@test:Config {}
function aPhotoServedStraightAwayIsReturned() returns error? {
    DownloadLog asked = new;
    byte[] picture = check followPhotoLink(LH3 + "/a", fakePhotoServers({[LH3 + "/a"]: served(PICTURE_A)}, asked));
    test:assertEquals(picture, PICTURE_A);
    test:assertEquals(asked.links(), [LH3 + "/a"]);
}

@test:Config {}
function aRedirectToAnotherGooglePhotoServerIsFollowed() returns error? {
    DownloadLog asked = new;
    byte[] picture = check followPhotoLink(LH3 + "/a", fakePhotoServers({
        [LH3 + "/a"]: movedTo(LH5 + "/b"),
        [LH5 + "/b"]: served(PICTURE_A)
    }, asked));
    test:assertEquals(picture, PICTURE_A);
    test:assertEquals(asked.links(), [LH3 + "/a", LH5 + "/b"]);
}

@test:Config {}
function aRedirectToAPathOnTheSameServerIsFollowed() returns error? {
    DownloadLog asked = new;
    byte[] picture = check followPhotoLink(LH3 + "/a", fakePhotoServers({
        [LH3 + "/a"]: movedTo("/b"),
        [LH3 + "/b"]: served(PICTURE_A)
    }, asked));
    test:assertEquals(picture, PICTURE_A);
}

@test:Config {}
function aRedirectWithoutTheSchemeIsFollowedOverHttps() returns error? {
    DownloadLog asked = new;
    byte[] picture = check followPhotoLink(LH3 + "/a", fakePhotoServers({
        [LH3 + "/a"]: movedTo("//lh5.googleusercontent.com/b"),
        [LH5 + "/b"]: served(PICTURE_A)
    }, asked));
    test:assertEquals(picture, PICTURE_A);
}

@test:Config {}
function aRedirectOffGooglesPhotoServersIsRefusedWithoutGoingThere() {
    DownloadLog asked = new;
    byte[]|error picture = followPhotoLink(LH3 + "/a",
            fakePhotoServers({[LH3 + "/a"]: movedTo("https://intranet.example.com/secret")}, asked));
    test:assertTrue(picture is DeadLink);
    test:assertEquals(asked.links(), [LH3 + "/a"]);
}

@test:Config {}
function aRedirectToPlainHttpIsRefusedWithoutGoingThere() {
    DownloadLog asked = new;
    byte[]|error picture = followPhotoLink(LH3 + "/a",
            fakePhotoServers({[LH3 + "/a"]: movedTo("http://lh3.googleusercontent.com/b")}, asked));
    test:assertTrue(picture is DeadLink);
    test:assertEquals(asked.links(), [LH3 + "/a"]);
}

@test:Config {}
function moreThanThreeRedirectsAreRefused() {
    DownloadLog asked = new;
    byte[]|error picture = followPhotoLink(LH3 + "/a", fakePhotoServers({[LH3 + "/a"]: movedTo(LH3 + "/a")}, asked));
    test:assertTrue(picture is DeadLink);
    test:assertEquals(asked.links().length(), 4, "the link itself and three redirects");
}

@test:Config {}
function threeRedirectsAreStillFollowed() returns error? {
    DownloadLog asked = new;
    byte[] picture = check followPhotoLink(LH3 + "/a", fakePhotoServers({
        [LH3 + "/a"]: movedTo(LH3 + "/b"),
        [LH3 + "/b"]: movedTo(LH3 + "/c"),
        [LH3 + "/c"]: movedTo(LH3 + "/d"),
        [LH3 + "/d"]: served(PICTURE_A)
    }, asked));
    test:assertEquals(picture, PICTURE_A);
}

@test:Config {}
function aRedirectThatDoesNotSayWhereIsRefused() {
    DownloadLog asked = new;
    byte[]|error picture = followPhotoLink(LH3 + "/a",
            fakePhotoServers({[LH3 + "/a"]: {statusCode: 302, location: (), contentType: (), contentLength: (), body: []}}, asked));
    test:assertTrue(picture is DeadLink);
}

@test:Config {}
function aPhotoTheServerDoesNotKnowIsDead() {
    DownloadLog asked = new;
    test:assertTrue(followPhotoLink(LH3 + "/gone", fakePhotoServers({}, asked)) is DeadLink);
}

// Size and type.

@test:Config {}
function aPictureUpToFiveMegabytesIsAccepted() {
    test:assertEquals(checkPicture("image/jpeg", 5049), ());
    test:assertEquals(checkPicture("Image/PNG", 10), ());
    test:assertEquals(checkPicture("image/webp", 5 * 1024 * 1024), ());
}

@test:Config {}
function aFileBiggerThanFiveMegabytesIsDead() {
    test:assertTrue(checkPicture("image/jpeg", 5 * 1024 * 1024 + 1) is DeadLink);
}

@test:Config {}
function aFileThatIsNotAnImageIsDead() {
    test:assertTrue(checkPicture("text/html; charset=utf-8", 100) is DeadLink);
    test:assertTrue(checkPicture("application/octet-stream", 100) is DeadLink);
    test:assertTrue(checkPicture((), 100) is DeadLink);
}

@test:Config {}
function aPageServedInsteadOfAPictureIsRefused() {
    DownloadLog asked = new;
    byte[]|error picture = followPhotoLink(LH3 + "/a", fakePhotoServers({
        [LH3 + "/a"]: {statusCode: 200, location: (), contentType: "text/html", contentLength: 2, body: [60, 104]}
    }, asked));
    test:assertTrue(picture is DeadLink);
}

@test:Config {}
function aPictureTooBigToDownloadIsRefusedByItsSize() {
    DownloadLog asked = new;
    // The body is not read when the server says the file is too big, so it arrives empty.
    byte[]|error picture = followPhotoLink(LH3 + "/a", fakePhotoServers({
        [LH3 + "/a"]: {statusCode: 200, location: (), contentType: "image/jpeg", contentLength: 6 * 1024 * 1024, body: []}
    }, asked));
    test:assertTrue(picture is DeadLink);
}

@test:Config {}
function aPictureThatDoesNotSayItsSizeIsRefused() {
    DownloadLog asked = new;
    byte[]|error picture = followPhotoLink(LH3 + "/a", fakePhotoServers({
        [LH3 + "/a"]: {statusCode: 200, location: (), contentType: "image/jpeg", contentLength: (), body: []}
    }, asked));
    test:assertTrue(picture is DeadLink);
}

@test:Config {}
function onlyRedirectStatusesAreFollowed() {
    test:assertEquals(from int status in [301, 302, 303, 307, 308] select isRedirect(status), [true, true, true, true, true]);
    test:assertEquals(from int status in [200, 304, 404, 500] select isRedirect(status), [false, false, false, false]);
}

// A local server that redirects, to check the image client leaves redirects to followPhotoLink.
listener http:Listener redirectingServer = new (9876);

service on redirectingServer {
    resource function get moved() returns http:Found => {headers: {"Location": "http://localhost:9876/elsewhere"}};

    resource function get elsewhere() returns string => "followed";
}

@test:Config {}
function theImageClientDoesNotFollowRedirectsByItself() returns error? {
    http:Client imageClient = check newImageClient("http://localhost:9876");
    http:Response response = check imageClient->get("/moved");
    test:assertEquals(response.statusCode, 302);
}

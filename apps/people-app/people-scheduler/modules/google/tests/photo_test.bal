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

const string PROFILE_PHOTO = "https://lh3.googleusercontent.com/a-/profile=s100";
const string OTHER_PHOTO = "https://lh3.googleusercontent.com/a-/other=s100";
const string LETTER_AVATAR = "https://lh3.googleusercontent.com/a/default-user=s100";

@test:Config {}
function thePrimaryPhotoIsShown() {
    Photo[] photos = [
        {url: OTHER_PHOTO},
        {metadata: {primary: true}, url: PROFILE_PHOTO}
    ];
    test:assertEquals(chooseThumbnail(photos), PROFILE_PHOTO);
}

@test:Config {}
function theFirstPhotoIsShownWhenNoneIsPrimary() {
    Photo[] photos = [{url: PROFILE_PHOTO}, {url: OTHER_PHOTO}];
    test:assertEquals(chooseThumbnail(photos), PROFILE_PHOTO);
}

@test:Config {}
function googlesLetterAvatarCountsAsNoPhoto() {
    Photo[] photos = [{metadata: {primary: true}, url: LETTER_AVATAR, 'default: true}];
    test:assertEquals(chooseThumbnail(photos), ());
}

@test:Config {}
function aProfileWithoutPhotosHasNoThumbnail() {
    test:assertEquals(chooseThumbnail(()), ());
    test:assertEquals(chooseThumbnail([]), ());
}

@test:Config {}
function aPhotoWithoutAUrlIsNoPhoto() {
    test:assertEquals(chooseThumbnail([{metadata: {primary: true}}]), ());
}

isolated function profileWithPhoto(string[] emails, string url, boolean isDefault = false) returns Person => {
    emailAddresses: from string email in emails select {value: email},
    photos: [{metadata: {primary: true}, url, 'default: isDefault}]
};

@test:Config {}
function aProfilePhotoIsFoundByWorkEmail() {
    test:assertEquals(photosByEmail([profileWithPhoto(["jane@wso2.com"], PROFILE_PHOTO)]),
            {"jane@wso2.com": PROFILE_PHOTO});
}

@test:Config {}
function directoryEmailsAreMatchedWhateverTheirCase() {
    test:assertEquals(photosByEmail([profileWithPhoto([" Jane.Doe@WSO2.com "], PROFILE_PHOTO)]),
            {"jane.doe@wso2.com": PROFILE_PHOTO});
}

@test:Config {}
function aProfileWithTheLetterAvatarIsInTheDirectoryWithoutAPhoto() {
    map<string?> expected = {"jane@wso2.com": ()};
    test:assertEquals(photosByEmail([profileWithPhoto(["jane@wso2.com"], LETTER_AVATAR, true)]), expected);
}

@test:Config {}
function aProfileWithoutPhotosIsInTheDirectoryWithoutAPhoto() {
    map<string?> expected = {"jane@wso2.com": ()};
    test:assertEquals(photosByEmail([{emailAddresses: [{value: "jane@wso2.com"}]}]), expected);
}

@test:Config {}
function everyAddressOnAProfileFindsIt() {
    test:assertEquals(photosByEmail([profileWithPhoto(["jane@wso2.com", "jane.doe@wso2.com"], PROFILE_PHOTO)]),
            {"jane@wso2.com": PROFILE_PHOTO, "jane.doe@wso2.com": PROFILE_PHOTO});
}

@test:Config {}
function anAddressOnTwoProfilesFindsNeither() {
    Person[] people = [
        profileWithPhoto(["jane@wso2.com", "team@wso2.com"], PROFILE_PHOTO),
        profileWithPhoto(["john@wso2.com", "team@wso2.com"], OTHER_PHOTO)
    ];
    test:assertEquals(photosByEmail(people), {"jane@wso2.com": PROFILE_PHOTO, "john@wso2.com": OTHER_PHOTO});
}

@test:Config {}
function aProfileWithoutAnEmailIsSkipped() {
    test:assertEquals(photosByEmail([{photos: [{metadata: {primary: true}, url: PROFILE_PHOTO}]}]), {});
}

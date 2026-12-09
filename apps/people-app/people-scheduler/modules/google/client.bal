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

configurable GooglePeopleConfig googlePeopleConfig = ?;

# Google People API.
const string PEOPLE_API_URL = "https://people.googleapis.com";

# Where Google exchanges the refresh token for an access token.
const string GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";

# Where Google serves profile photos.
const string PHOTO_SERVER_URL = "https://lh3.googleusercontent.com";

# Statuses worth another try: the service is up but could not answer this time.
final readonly & int[] RETRY_STATUS_CODES = [
    http:STATUS_TOO_MANY_REQUESTS,
    http:STATUS_INTERNAL_SERVER_ERROR,
    http:STATUS_BAD_GATEWAY,
    http:STATUS_SERVICE_UNAVAILABLE,
    http:STATUS_GATEWAY_TIMEOUT
];

# Google People API client, signed in as the account the directory is read as.
#
# Created by each photo sync rather than when the scheduler starts: signing in calls Google's
# token endpoint, and a failure there must fail only the photo sync, not stop the leaver,
# scheduled-change and joiner jobs from running.
public isolated client class PeopleClient {
    private final http:Client httpClient;

    # Sign in to the People API.
    #
    # + return - Error when Google does not accept the configured credentials
    public isolated function init() returns error? {
        self.httpClient = check new (PEOPLE_API_URL, {
            auth: {
                refreshUrl: GOOGLE_TOKEN_URL,
                refreshToken: googlePeopleConfig.refreshToken,
                clientId: googlePeopleConfig.clientId,
                clientSecret: googlePeopleConfig.clientSecret
            },
            timeout: 30.0,
            retryConfig: {
                count: 3,
                interval: 2.0,
                backOffFactor: 2.0,
                maxWaitInterval: 15.0,
                statusCodes: RETRY_STATUS_CODES
            }
        });
    }

    # List every profile in the organization's Google directory, with its email addresses and
    # photos. Needs the scope https://www.googleapis.com/auth/directory.readonly.
    #
    # + return - Every profile, or an error when any page could not be read
    remote isolated function listDirectoryPeople() returns Person[]|error {
        final http:Client httpClient = self.httpClient;
        return collectDirectory(isolated function(string? pageToken) returns DirectoryPage|error {
            return httpClient->get(check directoryPagePath(pageToken));
        });
    }
}

# An HTTP client for an image server. Photo links need no sign-in.
#
# It does not follow redirects itself: followPhotoLink follows them, after checking each one is
# on Google's photo servers.
#
# + serverUrl - The server, e.g. "https://lh3.googleusercontent.com"
# + return - The client, or an error when it cannot be created
isolated function newImageClient(string serverUrl) returns http:Client|error => new (serverUrl, {
    timeout: 15.0,
    followRedirects: {enabled: false},
    retryConfig: {
        count: 2,
        interval: 1.0,
        backOffFactor: 2.0,
        maxWaitInterval: 5.0,
        statusCodes: RETRY_STATUS_CODES
    }
});

# Downloads the picture behind a photo link, sharing one client for Google's main photo server.
# A link, or a redirect, that is not on one of Google's photo servers is refused before any
# request (see followPhotoLink).
#
# + return - The downloader (see PictureFetcher), or an error when the client cannot be created
public isolated function newPictureFetcher() returns PictureFetcher|error {
    final http:Client photoServer = check newImageClient(PHOTO_SERVER_URL);
    final PhotoRequester request = isolated function(string server, string path) returns PhotoAnswer|error {
        http:Client imageClient = server == PHOTO_SERVER_URL ? photoServer : check newImageClient(server);
        http:Response response = check imageClient->get(path);
        string? contentType = headerOf(response, "Content-Type");
        string? lengthHeader = headerOf(response, "Content-Length");
        int|error parsedLength = int:fromString(lengthHeader ?: "");
        int? contentLength = parsedLength is int ? parsedLength : ();
        // The body is read only for an image whose announced size is acceptable. A size limit on the
        // client itself (responseLimits.maxEntityBodySize) is not used: in Ballerina 2201.12 it makes
        // the client hang.
        boolean readBody = response.statusCode == 200 && contentLength is int
            && checkPicture(contentType, contentLength) is ();
        return {
            statusCode: response.statusCode,
            location: headerOf(response, "Location"),
            contentType,
            contentLength,
            body: readBody ? check response.getBinaryPayload() : []
        };
    };
    return isolated function(string photoUrl) returns byte[]|error {
        return followPhotoLink(photoUrl, request);
    };
}

# A response header's value.
#
# + response - HTTP response
# + name - Header name
# + return - The value, or nil when the response does not have the header
isolated function headerOf(http:Response response, string name) returns string? {
    string|http:HeaderNotFoundError value = response.getHeader(name);
    return value is string ? value : ();
}

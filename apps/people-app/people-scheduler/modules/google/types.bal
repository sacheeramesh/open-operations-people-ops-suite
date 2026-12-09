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

# [Configurable] Google OAuth client the People API is called with.
type GooglePeopleConfig record {|
    # OAuth client ID
    string clientId;
    # OAuth client secret
    string clientSecret;
    # Refresh token of the account the directory is read as. Needs the scope
    # https://www.googleapis.com/auth/directory.readonly.
    string refreshToken;
|};

# What Google records about a field on a profile.
public type FieldMetadata record {
    # Whether this is the person's primary value of the field
    boolean primary?;
};

# A photo on a Google profile.
public type Photo record {
    # What Google records about the photo
    FieldMetadata metadata?;
    # Where the photo is served
    string url?;
    # True for the letter avatar Google generates for someone who has not set a photo
    boolean 'default?;
};

# An email address on a Google profile.
public type EmailAddress record {
    # What Google records about the address
    FieldMetadata metadata?;
    # The address
    string value?;
};

# A Google directory profile, as far as its email addresses and photos go.
public type Person record {
    # Resource name, e.g. "people/104729"
    string resourceName?;
    # Email addresses on the profile
    EmailAddress[] emailAddresses?;
    # Photos on the profile
    Photo[] photos?;
};

# One page of people:listDirectoryPeople.
public type DirectoryPage record {
    # Profiles on this page; Google leaves the field out when there are none
    Person[] people = [];
    # Token for the next page; absent, or empty, on the last one
    string nextPageToken?;
};

# Reads one page of the directory: the first when the token is nil.
type DirectoryPageFetcher isolated function (string? pageToken) returns DirectoryPage|error;

# An employee and the photo on record for them.
public type EmployeePhoto record {|
    # Employee's primary key
    int id;
    # Work email, as recorded
    string workEmail;
    # Photo URL on record, or nil when there is none
    string? thumbnail;
|};

# A thumbnail to set or change.
public type ThumbnailChange record {|
    # Primary key of the employee
    int id;
    # Photo URL on record, or nil when there was none
    string? previous;
    # Photo URL to record
    string thumbnail;
|};

# What the sync will change, and why the rest stay as they are.
public type ThumbnailPlan record {|
    # Thumbnails Google has a different photo for
    ThumbnailChange[] changes;
    # Employees whose work email no directory profile carries
    int notInDirectory;
    # Employees whose directory profile has no photo, or only the letter avatar
    int withoutGooglePhoto;
|};

# A photo link the sync cannot or will not load a picture from: the server no longer knows it, or
# it is not an https link to one of Google's photo servers.
public type DeadLink distinct error;

# Downloads the picture a photo link serves: a DeadLink error when the link cannot serve one,
# any other error when the download did not succeed this time.
public type PictureFetcher isolated function (string photoUrl) returns byte[]|error;

# A change whose pictures could not be compared, so the photo on record stays until the next run.
public type UncheckedChange record {|
    # Primary key of the employee
    int id;
    # Why the pictures could not be compared
    string reason;
|};

# The changes left to write once the pictures behind the links are compared.
public type CheckedChanges record {|
    # Thumbnails to set, or to change to a different picture
    ThumbnailChange[] changes;
    # Thumbnails Google gave a new link for that serves the same picture: left as they are
    int samePicture;
    # Thumbnails whose pictures could not be compared: left as they are until the next run
    UncheckedChange[] unchecked;
|};

# Saves an employee's thumbnail: true when the row changed, false when it already held the photo.
public type ThumbnailWriter isolated function (int employeePkId, string thumbnail) returns boolean|error;

# A thumbnail that could not be saved.
public type WriteFailure record {|
    # Primary key of the employee
    int id;
    # Why the save failed
    error cause;
|};

# What saving the changes came to.
public type WriteSummary record {|
    # First photos saved
    int set;
    # Photos replaced with a different picture
    int changed;
    # Rows that already held the photo when it was saved, so nothing was written
    int alreadyHeld;
    # Saves that failed; the photo on record stays until the next run
    WriteFailure[] failures;
|};

# A photo server's answer to one request.
type PhotoAnswer record {|
    # HTTP status
    int statusCode;
    # Where a redirect points, from its Location header; nil when there is none
    string? location;
    # What the server says the body is, from its Content-Type header
    string? contentType;
    # How big the server says the body is, from its Content-Length header; nil when it does not say
    int? contentLength;
    # The picture, when the status is 200, the size is announced, and the type and size are
    # acceptable (see checkPicture); empty otherwise
    byte[] body;
|};

# Asks a photo server for one path, without following redirects.
type PhotoRequester isolated function (string server, string path) returns PhotoAnswer|error;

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

import ballerina/url;

# Where the People API lists the domain directory.
const string DIRECTORY_PATH = "/v1/people:listDirectoryPeople";

# Profiles asked for per page: the most the People API returns in one.
const int DIRECTORY_PAGE_SIZE = 1000;

# Pages read before the listing is given up on as never ending: room for 50,000 profiles.
const int MAX_DIRECTORY_PAGES = 50;

# The request for one page of the directory, with each profile's email addresses and photos.
#
# + pageToken - Token Google gave for this page, or nil for the first
# + return - Path and query of the request
isolated function directoryPagePath(string? pageToken) returns string|error {
    string path = string `${DIRECTORY_PATH}?sources=DIRECTORY_SOURCE_TYPE_DOMAIN_PROFILE`
        + string `&readMask=emailAddresses,photos&pageSize=${DIRECTORY_PAGE_SIZE}`;
    return pageToken is () ? path : string `${path}&pageToken=${check url:encode(pageToken, "UTF-8")}`;
}

# Read the whole directory, one page after another.
#
# All or nothing: a page that fails fails the listing, so the sync never works from part of the
# directory.
#
# + fetchPage - Reads one page
# + return - Every profile, or an error when a page could not be read or the pages never ended
isolated function collectDirectory(DirectoryPageFetcher fetchPage) returns Person[]|error {
    Person[] people = [];
    string? pageToken = ();
    foreach int _ in 1 ... MAX_DIRECTORY_PAGES {
        DirectoryPage page = check fetchPage(pageToken);
        people.push(...page.people);
        string? next = page?.nextPageToken;
        if next is () || next == "" {
            return people;
        }
        pageToken = next;
    }
    return error(string `The directory did not end within ${MAX_DIRECTORY_PAGES} pages`);
}

# The photo to show for a Google profile.
#
# Google's primary photo, or the first one when none is marked primary. For someone who has
# not set a photo Google returns a letter avatar it generated, flagged default; that counts
# as no photo, so the People App shows its own placeholder rather than Google's.
#
# + photos - Photos on the profile
# + return - Where the photo is served, or nil when there is none to show
public isolated function chooseThumbnail(Photo[]? photos) returns string? {
    if photos is () || photos.length() == 0 {
        return ();
    }
    Photo[] primary = from Photo photo in photos
        where photo?.metadata?.primary == true
        select photo;
    Photo chosen = primary.length() > 0 ? primary[0] : photos[0];
    if chosen?.'default == true {
        return ();
    }
    return chosen?.url;
}

# An email address in the form both sides are compared in.
#
# + email - Email address
# + return - The address trimmed and lower-cased
isolated function normalizeEmail(string email) returns string => email.trim().toLowerAscii();

# The photo each email address in the directory leads to.
#
# Every address on a profile leads to it, so a work email recorded as an alias still matches.
# An address two profiles carry leads to neither, since it cannot say whose photo is wanted.
#
# + people - Directory profiles
# + return - For each address, lower-cased, the profile's photo, or nil when the profile has none
public isolated function photosByEmail(Person[] people) returns map<string?> {
    map<string?> photos = {};
    map<boolean> shared = {};
    foreach Person person in people {
        map<boolean> addresses = {};
        foreach EmailAddress address in person?.emailAddresses ?: [] {
            string? value = address?.value;
            if value is string && normalizeEmail(value) != "" {
                addresses[normalizeEmail(value)] = true;
            }
        }
        string? thumbnail = chooseThumbnail(person?.photos);
        foreach string email in addresses.keys() {
            if shared.hasKey(email) {
                continue;
            }
            if photos.hasKey(email) {
                _ = photos.remove(email);
                shared[email] = true;
                continue;
            }
            photos[email] = thumbnail;
        }
    }
    return photos;
}

# What to change so each employee's thumbnail is their current Google photo.
#
# A photo is only ever set or replaced, never cleared. When Google shows no photo, whether
# because the person removed theirs or because Google stopped showing photos to the account
# the sync reads as, the last photo on record stays: the sync cannot tell the two apart, and
# the second would otherwise clear everyone's photo at once. An employee no directory profile
# carries the work email of keeps their photo too.
#
# + employees - Employees and the photo on record for each
# + photoByEmail - The photo each directory address leads to (see photosByEmail)
# + return - The thumbnails Google has a different photo for, and counts of those left alone
public isolated function planThumbnailChanges(EmployeePhoto[] employees, map<string?> photoByEmail)
        returns ThumbnailPlan {
    ThumbnailChange[] changes = [];
    int notInDirectory = 0;
    int withoutGooglePhoto = 0;
    foreach EmployeePhoto employee in employees {
        string email = normalizeEmail(employee.workEmail);
        if !photoByEmail.hasKey(email) {
            notInDirectory += 1;
            continue;
        }
        string? thumbnail = photoByEmail.get(email);
        if thumbnail is () {
            withoutGooglePhoto += 1;
            continue;
        }
        if thumbnail == employee.thumbnail {
            continue;
        }
        changes.push({id: employee.id, previous: employee.thumbnail, thumbnail});
    }
    return {changes, notInDirectory, withoutGooglePhoto};
}

# Pictures downloaded at the same time when comparing.
const int PICTURE_DOWNLOADS_AT_ONCE = 10;

# Every photo link starts with this.
const string HTTPS_PREFIX = "https://";

# Google serves profile photos from this domain's servers (lh3.googleusercontent.com and others).
const string GOOGLE_PHOTO_DOMAIN = "googleusercontent.com";

# Whether a change brings a different picture, judged by the pictures both links serve.
#
# For some profiles Google hands out a new link to the same picture on every call, so a changed
# link alone does not mean a changed photo.
#
# + stored - The picture the link on record serves
# + fresh - The picture Google's link serves
# + return - True when the picture is different, or the link on record is dead; false when it is
# the same picture; an error when the two could not be compared, so the photo on record stays
isolated function isNewPicture(byte[]|error stored, byte[]|error fresh) returns boolean|error {
    if stored is DeadLink {
        return true;
    }
    if fresh is error {
        return error("Could not download Google's photo", fresh);
    }
    if stored is error {
        return error("Could not download the photo on record", stored);
    }
    return stored != fresh;
}

# Whether the image server's answer carries the picture.
#
# + statusCode - HTTP status the image server answered with
# + return - Nil for a picture; a DeadLink error when the server rejects the link itself; another
# error when the server is busy or failing, which says nothing about the link
isolated function pictureStatus(int statusCode) returns error? {
    if statusCode == 200 {
        return;
    }
    // 408 Request Timeout and 429 Too Many Requests are the server's state, not the link's.
    if statusCode >= 400 && statusCode < 500 && statusCode != 408 && statusCode != 429 {
        return error DeadLink(string `The photo link answered ${statusCode}`);
    }
    return error(string `The image server answered ${statusCode}`);
}

# Split a photo link into the server it is on and the path asked for there.
#
# Only Google's photo servers are downloaded from. A thumbnail can hold any link an admin typed,
# and the sync must not send requests to other sites, internal ones included, nor read whatever
# they answer with: a link anywhere else counts as dead, so Google's photo replaces it unloaded.
#
# + photoUrl - Photo link
# + return - The server, e.g. "https://lh3.googleusercontent.com", and the path; a DeadLink error
# when it is not an https link to one of Google's photo servers
isolated function splitUrl(string photoUrl) returns [string, string]|DeadLink {
    if !photoUrl.startsWith(HTTPS_PREFIX) {
        return error DeadLink("The photo link is not an https link");
    }
    int? pathStart = photoUrl.indexOf("/", HTTPS_PREFIX.length());
    string host = photoUrl.substring(HTTPS_PREFIX.length(), pathStart ?: photoUrl.length()).toLowerAscii();
    if !isGooglePhotoHost(host) {
        return error DeadLink("The photo link is not on Google's photo servers");
    }
    return [HTTPS_PREFIX + host, pathStart is int ? photoUrl.substring(pathStart) : "/"];
}

# Whether a host is one of Google's photo servers.
#
# Only letters, digits, dots and hyphens are accepted, so a link cannot pass with a port, user
# name, query or fragment that sends the request somewhere other than the name suggests.
#
# + host - Host name, lower-cased
# + return - True for googleusercontent.com and its subdomains
isolated function isGooglePhotoHost(string host) returns boolean =>
    re `[a-z0-9.-]+`.isFullMatch(host)
        && (host == GOOGLE_PHOTO_DOMAIN || host.endsWith("." + GOOGLE_PHOTO_DOMAIN));

# Redirects followed from one photo link before it is given up on.
const int MAX_PHOTO_REDIRECTS = 3;

# The biggest file downloaded as a photo: 5 MB, far above a profile photo (about 6 KB).
const int MAX_PICTURE_BYTES = 5 * 1024 * 1024;

# Whether a download is a picture worth comparing: an image, no bigger than MAX_PICTURE_BYTES.
#
# A stored link can point at any file on Google's photo servers, and up to ten downloads run at
# once, so a large file must not be read into the scheduler's memory.
#
# + contentType - What the server says the file is, from its Content-Type header
# + size - How big it is, in bytes
# + return - Nil for an image of acceptable size; otherwise a DeadLink error, since the link does
# not serve a profile photo
isolated function checkPicture(string? contentType, int size) returns DeadLink? {
    if contentType is () || !contentType.trim().toLowerAscii().startsWith("image/") {
        return error DeadLink("The photo link does not serve an image");
    }
    if size > MAX_PICTURE_BYTES {
        return error DeadLink(string `The photo link serves a file bigger than ${MAX_PICTURE_BYTES} bytes`);
    }
    return;
}

# Whether an HTTP status is a redirect to follow.
#
# + statusCode - HTTP status
# + return - True for 301, 302, 303, 307 and 308
isolated function isRedirect(int statusCode) returns boolean =>
    statusCode == 301 || statusCode == 302 || statusCode == 303 || statusCode == 307 || statusCode == 308;

# Where a redirect points, as a full link.
#
# + server - The server that answered, e.g. "https://lh3.googleusercontent.com"
# + location - The redirect's Location header
# + return - The link to try next, which splitUrl checks before it is asked for; a DeadLink error
# when the redirect does not say where
isolated function redirectTarget(string server, string? location) returns string|DeadLink {
    string target = (location ?: "").trim();
    if target == "" {
        return error DeadLink("The photo link redirected without saying where");
    }
    if target.startsWith("//") {
        return "https:" + target;
    }
    if target.startsWith("/") {
        return server + target;
    }
    return target;
}

# Download the picture behind a photo link, following redirects only to Google's photo servers.
#
# Every link, the first and each a redirect points to, is checked by splitUrl before it is asked
# for, so a redirect cannot take the sync off Google's photo servers. At most three redirects are
# followed.
#
# + photoUrl - Photo link
# + request - Asks a photo server for one path, without following redirects
# + return - The picture; a DeadLink error when the link, or a redirect, cannot serve one; another
# error when the download did not succeed this time
isolated function followPhotoLink(string photoUrl, PhotoRequester request) returns byte[]|error {
    string current = photoUrl;
    foreach int _ in 0 ... MAX_PHOTO_REDIRECTS {
        [string, string] [server, path] = check splitUrl(current);
        PhotoAnswer answer = check request(server, path);
        if !isRedirect(answer.statusCode) {
            check pictureStatus(answer.statusCode);
            int? size = answer.contentLength;
            if size is () {
                // Without the size up front the body could only be checked after reading all of it.
                return error DeadLink("The photo link does not say how big its file is");
            }
            check checkPicture(answer.contentType, int:max(size, answer.body.length()));
            return answer.body;
        }
        current = check redirectTarget(server, answer.location);
    }
    return error DeadLink(string `The photo link redirected more than ${MAX_PHOTO_REDIRECTS} times`);
}

# Split changes into batches checked at the same time.
#
# + changes - Changes to check
# + size - Most changes in one batch
# + return - The changes in batches, in order
isolated function inBatches(ThumbnailChange[] changes, int size) returns ThumbnailChange[][] {
    ThumbnailChange[][] batches = [];
    int first = 0;
    while first < changes.length() {
        int end = int:min(first + size, changes.length());
        batches.push(changes.slice(first, end));
        first = end;
    }
    return batches;
}

# Whether one change brings a different picture.
#
# A first photo needs no download. Otherwise the picture on record is downloaded first: when its
# link is dead, Google's link replaces it without Google's picture being downloaded.
#
# + change - Change to check
# + fetchPicture - Downloads a picture
# + return - As isNewPicture
isolated function checkChange(ThumbnailChange & readonly change, PictureFetcher fetchPicture) returns boolean|error {
    string? previous = change.previous;
    if previous is () {
        return true;
    }
    byte[]|error stored = fetchPicture(previous);
    if stored is DeadLink {
        return true;
    }
    return isNewPicture(stored, fetchPicture(change.thumbnail));
}

# Keep only the changes that bring a different picture.
#
# Where a link differs from the one on record, both pictures are downloaded and compared, ten
# changes at a time. A new link to the same picture is not written, so a daily run does not
# rewrite the photos Google relinks on every call. A link on record that no longer loads is
# replaced. When the pictures cannot be compared, the photo on record stays and the next run
# tries again.
#
# + changes - Changes planned from the links (see planThumbnailChanges)
# + fetchPicture - Downloads a picture
# + return - The changes to write, and counts of those left alone
public isolated function checkPictures(ThumbnailChange[] changes, PictureFetcher fetchPicture) returns CheckedChanges {
    ThumbnailChange[] toWrite = [];
    int samePicture = 0;
    UncheckedChange[] unchecked = [];
    // Spelled out rather than PictureFetcher: Ballerina 2201.12 fails to compile a start action
    // given an argument whose type is a named function type.
    isolated function (string photoUrl) returns byte[]|error fetch = fetchPicture;
    foreach ThumbnailChange[] batch in inBatches(changes, PICTURE_DOWNLOADS_AT_ONCE) {
        future<boolean|error>[] checks = [];
        foreach ThumbnailChange change in batch {
            future<boolean|error> pending = start checkChange(change.cloneReadOnly(), fetch);
            checks.push(pending);
        }
        foreach int i in 0 ..< batch.length() {
            boolean|error newPicture = wait checks[i];
            if newPicture is error {
                error? cause = newPicture.cause();
                string reason = cause is error ? string `${newPicture.message()}: ${cause.message()}`
                    : newPicture.message();
                unchecked.push({id: batch[i].id, reason});
            } else if newPicture {
                toWrite.push(batch[i]);
            } else {
                samePicture += 1;
            }
        }
    }
    return {changes: toWrite, samePicture, unchecked};
}

# Save each change, carrying on past one that fails.
#
# + changes - Changes to save (see checkPictures)
# + save - Saves one thumbnail
# + return - How many were set, changed or already held, and the saves that failed
public isolated function writeThumbnails(ThumbnailChange[] changes, ThumbnailWriter save) returns WriteSummary {
    int set = 0;
    int changed = 0;
    int alreadyHeld = 0;
    WriteFailure[] failures = [];
    foreach ThumbnailChange change in changes {
        boolean|error written = save(change.id, change.thumbnail);
        if written is error {
            failures.push({id: change.id, cause: written});
        } else if !written {
            alreadyHeld += 1;
        } else if change.previous is () {
            set += 1;
        } else {
            changed += 1;
        }
    }
    return {set, changed, alreadyHeld, failures};
}

# Whether every save failed, so the sync should be reported as failed rather than logged and moved
# past. Nothing to save is not a failure.
#
# + written - What saving the changes came to
# + return - True when at least one save was tried and none went through
public isolated function everyWriteFailed(WriteSummary written) returns boolean =>
    written.failures.length() > 0 && written.set == 0 && written.changed == 0 && written.alreadyHeld == 0;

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

// What Azure's List Blobs returns for LK/Permanent/ with "/" as the delimiter: a zero-byte
// placeholder some upload tools leave for the folder itself, two files, and a subfolder.
const LISTING = string `<?xml version="1.0" encoding="utf-8"?>
<EnumerationResults ServiceEndpoint="https://example.blob.core.windows.net/" ContainerName="onboarding-templates">
  <Prefix>LK/Permanent/</Prefix>
  <Delimiter>/</Delimiter>
  <Blobs>
    <Blob>
      <Name>LK/Permanent/</Name>
      <Properties><Content-Length>0</Content-Length><Content-Type>application/octet-stream</Content-Type></Properties>
    </Blob>
    <Blob>
      <Name>LK/Permanent/New Joinee Information.xlsx</Name>
      <Properties><Content-Length>10240</Content-Length><Content-Type>application/vnd.openxmlformats-officedocument.spreadsheetml.sheet</Content-Type></Properties>
    </Blob>
    <Blob>
      <Name>LK/Permanent/HR profiles template.docx</Name>
      <Properties><Content-Length>20480</Content-Length><Content-Type></Content-Type></Properties>
    </Blob>
    <BlobPrefix><Name>LK/Permanent/old/</Name></BlobPrefix>
  </Blobs>
  <NextMarker />
</EnumerationResults>`;

@test:Config {}
isolated function testListingAsksForTheFolderAlone() returns error? {
    // The delimiter keeps subfolders out; the spaces are %20, as "+" would be a literal plus.
    test:assertEquals(check listPath("onboarding-templates", "LK/Permanent Staff/", "sv=1&sig=abc"),
            "/onboarding-templates?restype=container&comp=list&delimiter=%2F&prefix=LK%2FPermanent%20Staff%2F"
            + "&sv=1&sig=abc");
}

@test:Config {}
isolated function testListingCarriesOnFromWhereAzureStopped() returns error? {
    test:assertEquals(check listPath("c", "LK/Internship/", "sv=1", "2!88!MDAw"),
            "/c?restype=container&comp=list&delimiter=%2F&prefix=LK%2FInternship%2F&marker=2%2188%21MDAw&sv=1");
}

@test:Config {}
isolated function testListingKeepsTheFilesAndSkipsTheFolderAndSubfolders() returns error? {
    StoredFile[] files = check filesIn(check parseListing(LISTING), "LK/Permanent/");
    test:assertEquals(files, [
        {
            path: "LK/Permanent/HR profiles template.docx",
            name: "HR profiles template.docx",
            size: 20480,
            contentType: "application/octet-stream"
        },
        {
            path: "LK/Permanent/New Joinee Information.xlsx",
            name: "New Joinee Information.xlsx",
            size: 10240,
            contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
    ]);
}

@test:Config {}
isolated function testListingWithAByteOrderMarkIsRead() returns error? {
    // Azure starts its XML replies with a byte order mark, which an XML parser refuses.
    StoredFile[] files = check filesIn(check parseListing("\u{FEFF}" + LISTING), "LK/Permanent/");
    test:assertEquals(files.length(), 2);
}

@test:Config {}
isolated function testAnEmptyNextMarkerMeansTheListingIsComplete() returns error? {
    test:assertEquals(nextMarkerOf(check parseListing(LISTING)), ());
    string more = re `<NextMarker />`.replace(LISTING, "<NextMarker>2!88!MDAw</NextMarker>");
    test:assertEquals(nextMarkerOf(check parseListing(more)), "2!88!MDAw");
}

@test:Config {}
isolated function testFolderMustBeAPlainRelativeFolder() {
    // document_link comes from a table row; a bad row must not reach other files in the container.
    test:assertEquals(checkFolder("LK/Permanent/"), ());
    foreach string folder in ["", "/", "LK/Permanent", "/LK/Permanent/", "LK/../Permanent/", "../", "LK//",
            "LK/./Permanent/", "LK\\Permanent/"] {
        test:assertTrue(checkFolder(folder) is error, string `"${folder}" was accepted`);
    }
}

@test:Config {}
isolated function testFileMustSitInAPlainRelativeFolder() {
    test:assertEquals(checkFile("LK/Permanent/New Joinee Information.xlsx"), ());
    foreach string path in ["", "LK/Permanent/", "Information.xlsx", "/LK/Information.xlsx",
            "LK/../Information.xlsx"] {
        test:assertTrue(checkFile(path) is error, string `"${path}" was accepted`);
    }
}

@test:Config {}
isolated function testFilePathEncodesEachPartOfTheName() returns error? {
    test:assertEquals(check filePath("onboarding-templates", "LK/Permanent/HR profiles template.docx", "sv=1"),
            "/onboarding-templates/LK/Permanent/HR%20profiles%20template.docx?sv=1");
}

@test:Config {}
isolated function testErrorsNeverCarryTheSasToken() {
    string message = withoutSas("Request to /c?comp=list&sv=1&sig=SECRET failed", "sv=1&sig=SECRET");
    test:assertFalse(message.includes("SECRET"), message);
    test:assertTrue(message.includes("<sas>"), message);
}

@test:Config {}
isolated function testUnconfiguredStorageSaysSo() {
    // Deployments without storage settings still start; only the calls that need it fail.
    StoredFile[]|error files = listFiles("LK/Permanent/");
    test:assertTrue(files is error);
    if files is error {
        test:assertEquals(files.message(), "Onboarding storage is not configured");
    }
}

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

public configurable EmailServiceConfig emailServiceConfig = ?;
public configurable string appName = ?;

# The email service client, made on first use by `getEmailClient`.
isolated http:Client? cachedEmailClient = ();

# The email service client. It is made on the first send rather than when the module starts: making
# it fetches an OAuth2 token, and if the token endpoint can't be reached then, the People App
# should still start, with only the email failing.
#
# + return - The client, or an error when it can't be made
isolated function getEmailClient() returns http:Client|error {
    lock {
        http:Client? existing = cachedEmailClient;
        if existing is http:Client {
            return existing;
        }
        http:Client created = check new (emailServiceConfig.emailServiceEndpoint, {
            auth: {
                ...emailServiceConfig.oauthConfig
            },
            timeout: 15.0,
            httpVersion: http:HTTP_1_1,
            http1Settings: {
                keepAlive: http:KEEPALIVE_NEVER
            },
            retryConfig: {
                count: 3,
                interval: 3.0,
                statusCodes: [
                    http:STATUS_BAD_GATEWAY,
                    http:STATUS_SERVICE_UNAVAILABLE,
                    http:STATUS_GATEWAY_TIMEOUT
                ]
            }
        });
        cachedEmailClient = created;
        return created;
    }
}

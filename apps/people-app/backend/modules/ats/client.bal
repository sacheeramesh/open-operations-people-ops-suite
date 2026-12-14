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
import ballerina/sql;
import ballerinax/mysql;
import ballerinax/mysql.driver as _;

# ATS database client configuration.
configurable AtsDatabaseConfig atsDbConfig = ?;

# Initialize the ATS database client.
#
# See the note on `AtsDatabaseConfig` in types.bal for why mysql:Options/
# sql:ConnectionPool are built here rather than being configurable fields themselves.
#
# + return - Database client, or error
function initAtsDbClient() returns mysql:Client|error {
    final sql:ConnectionPool connPool = {
        maxOpenConnections: atsDbConfig.maxOpenConnections,
        maxConnectionLifeTime: atsDbConfig.maxConnectionLifeTime,
        minIdleConnections: atsDbConfig.minIdleConnections
    };

    mysql:SSLMode sslMode = mysql:SSL_PREFERRED;
    match atsDbConfig.sslMode {
        "DISABLED" => { sslMode = mysql:SSL_DISABLED; }
        "REQUIRED" => { sslMode = mysql:SSL_REQUIRED; }
        "VERIFY_CA" => { sslMode = mysql:SSL_VERIFY_CA; }
        "VERIFY_IDENTITY" => { sslMode = mysql:SSL_VERIFY_IDENTITY; }
        _ => { sslMode = mysql:SSL_PREFERRED; }
    }

    final mysql:Options mysqlOptions = {
        ssl: {mode: sslMode},
        connectTimeout: atsDbConfig.connectTimeout
    };
    return new (
        user = atsDbConfig.user,
        password = atsDbConfig.password,
        database = atsDbConfig.database,
        host = atsDbConfig.host,
        port = atsDbConfig.port,
        options = mysqlOptions,
        connectionPool = connPool
    );
}

# ATS database client. Read only: the People App's ATS user has SELECT on the four tables the
# new joiners query reads, and nothing else.
final mysql:Client atsDbClient = check initAtsDbClient();

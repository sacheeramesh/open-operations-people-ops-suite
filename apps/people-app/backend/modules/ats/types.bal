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

# ATS database configuration.
# Deliberately flat — see the note on `DatabaseConfig` in the database module's
# types.bal for why (keeps mysql:Options/sql:ConnectionPool's full field surface out
# of Choreo's auto-generated config UI).
public type AtsDatabaseConfig record {|
    # Database user
    string user;
    # Database password
    string password;
    # Database name
    string database;
    # Database host
    string host;
    # Port number of the MySQL server
    int port;
    # Max open connections in the pool
    int maxOpenConnections = 10;
    # Max connection lifetime (seconds)
    decimal maxConnectionLifeTime = 240;
    # Min idle connections in the pool
    int minIdleConnections = 0;
    # Connection timeout (seconds)
    decimal connectTimeout = 30;
    # SSL mode for DB connection ("DISABLED", "PREFERRED", "REQUIRED", "VERIFY_CA", "VERIFY_IDENTITY")
    string sslMode = "PREFERRED";
|};

# A candidate whose latest ATS offer is accepted.
public type NewJoiner record {|
    # ATS offer ID
    int offerId;
    # ATS application ID (`hris_candidate_vacancy`), which stays the same when an offer is resent
    int candidateVacancyId;
    # First name, or "" when the ATS has none
    string firstName;
    # Last name, or "" when the ATS has none
    string lastName;
    # Personal email, or "" when the ATS has none
    string personalEmail;
    # Title of the vacancy the offer is for, or "" when the ATS has none
    string position;
    # Offer type: General, Secondment or Consultancy
    string offerType;
    # Employment type from the vacancy's job requisition: Internship, Permanent or Consultancy,
    # or "" when the requisition has none
    string employmentType;
    # Country code the offer was made for, as the ATS stores it (for example "LK")
    string? offerCountry;
    # Location written on the offer, free text
    string? offerLocation;
    # Start date, yyyy-MM-dd
    string? startDate;
    # Date the offer was accepted, yyyy-MM-dd: the offer's last update, as the ATS never
    # changes an accepted offer
    string acceptedOn;
|};

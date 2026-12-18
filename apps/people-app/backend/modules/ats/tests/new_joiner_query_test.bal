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
import ballerina/test;

@test:Config {}
isolated function testOneNewJoinerIsFoundByTheirApplication() {
    sql:ParameterizedQuery query = getNewJoinerQuery(42);
    string text = sqlText(query);
    test:assertTrue(text.endsWith("AND cv.candidate_vacancy_id = ?"), text);
    test:assertEquals(bound(query)[bound(query).length() - 1], 42);
}

@test:Config {}
isolated function testOneNewJoinerIsReadLikeTheList() {
    // The same columns and the same rules (hired, latest offer, accepted), so an onboarding email
    // is only ever built for someone New Joiners lists.
    string one = sqlText(getNewJoinerQuery(42));
    string list = sqlText(getNewJoinersQuery());
    string listBeforeOrder = list.substring(0, <int>list.indexOf(" ORDER BY"));
    test:assertTrue(one.startsWith(listBeforeOrder), one);
}

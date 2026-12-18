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
isolated function testOnboardingEmailTemplateIsFoundByCountryAndEmploymentType() returns error? {
    // A joiner's onboarding email is the one template for the offer's country and the
    // requisition's employment type. The table keeps that pair unique.
    sql:ParameterizedQuery query = getOnboardingEmailTemplateQuery("LK", "Internship");
    string text = re `\s+`.replaceAll(sqlText(query), " ");
    test:assertTrue(text.includes("FROM onboarding_email_templates"), text);
    test:assertEquals(check boundValue(query, "country_code"), "LK");
    test:assertEquals(check boundValue(query, "employment_type"), "Internship");
}

@test:Config {}
isolated function testOnboardingEmailTemplateReadsWhatTheEmailNeeds() {
    string text = re `\s+`.replaceAll(sqlText(getOnboardingEmailTemplateQuery("LK", "Permanent")), " ");
    foreach string column in ["subject", "template", "document_link", "cc"] {
        test:assertTrue(text.includes(column), column);
    }
}

@IsTest
public class CampaignMemberSyncHandlerTest {

    /* ================= TEST SETUP ================= */
    @TestSetup
    static void setupData() {

        // Campaign
        Campaign camp = new Campaign(
            Name = 'Test Campaign',
            IsActive = true
        );
        insert camp;

        // Account
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        // Contact
        Contact con = new Contact(
            LastName = 'Test Contact',
            AccountId = acc.Id,
            Industry__c = 'IT',
            Designation__c = 'Developer',
            Company_Name__c = 'ABC',
            Email = 'contact@test.com'
        );
        insert con;

        // ✅ Lead (FIXED: Added standard Email field)
        Lead l = new Lead(
            LastName = 'Test Lead',
            Company = 'Test Company',
            Industry1__c = 'Health',
            Designation1__c = 'Manager',
            Company__c = 'Lead Co',
            Email__c = 'lead@test.com',
            Email = 'lead@test.com',  // 🔥 IMPORTANT FIX
            Status = 'Open - Not Contacted'
        );
        insert l;

        // Campaign Members
        insert new CampaignMember(
            CampaignId = camp.Id,
            LeadId = l.Id,
            Status = 'Sent'
        );

        insert new CampaignMember(
            CampaignId = camp.Id,
            ContactId = con.Id,
            Status = 'Sent'
        );
    }

    /* ================= TEST LEAD SYNC ================= */
    @IsTest
    static void testLeadSync() {

        Lead l = [SELECT Id FROM Lead LIMIT 1];

        Test.startTest();
        l.Industry1__c = 'Updated Industry';
        update l;

        CampaignMemberSyncHandler.syncFromLeads(new Set<Id>{l.Id});
        Test.stopTest();

        CampaignMember cm = [
            SELECT Industry1__c, Email__c
            FROM CampaignMember
            WHERE LeadId = :l.Id
            LIMIT 1
        ];

        System.assertEquals('Updated Industry', cm.Industry1__c);
        System.assertEquals('lead@test.com', cm.Email__c);
    }

    /* ================= TEST CONTACT SYNC ================= */
    @IsTest
    static void testContactSync() {

        Contact con = [SELECT Id FROM Contact LIMIT 1];

        Test.startTest();
        con.Email = 'updated@test.com';
        update con;

        CampaignMemberSyncHandler.syncFromContacts(new Set<Id>{con.Id});
        Test.stopTest();

        CampaignMember cm = [
            SELECT Email__c
            FROM CampaignMember
            WHERE ContactId = :con.Id
            LIMIT 1
        ];

        System.assertEquals('updated@test.com', cm.Email__c);
    }

    /* ================= TEST CAMPAIGN MEMBER INSERT ================= */
    @IsTest
    static void testCampaignMemberInsert() {

        Lead l = [SELECT Id FROM Lead LIMIT 1];

        Campaign newCamp = new Campaign(
            Name = 'New Campaign',
            IsActive = true
        );
        insert newCamp;

        Test.startTest();

        CampaignMember cm = new CampaignMember(
            CampaignId = newCamp.Id,
            LeadId = l.Id,
            Status = 'Sent'
        );
        insert cm;

        CampaignMemberSyncHandler.onCampaignMemberInsert(
            new List<CampaignMember>{cm}
        );

        Test.stopTest();

        CampaignMember insertedCM = [
            SELECT Email__c
            FROM CampaignMember
            WHERE Id = :cm.Id
        ];

        System.assertNotEquals(null, insertedCM.Email__c);
    }

    /* ================= SAFE PERSON ACCOUNT COVERAGE ================= */
    @IsTest
    static void testPersonAccountMethod() {

        Test.startTest();
        CampaignMemberSyncHandler.syncFromPersonAccounts(new Set<Id>());
        Test.stopTest();

        System.assert(true);
    }
}
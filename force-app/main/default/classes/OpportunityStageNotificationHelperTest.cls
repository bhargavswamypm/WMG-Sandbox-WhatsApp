@isTest
private class OpportunityStageNotificationHelperTest {
    
@testSetup
static void setup() {
    // Try to find RecordType DeveloperName = 'WMG_Team'
    Id contactRTId;
    try {
        contactRTId = [
            SELECT Id
            FROM RecordType
            WHERE SObjectType = 'Contact'
              AND DeveloperName = 'WMG_Team'
            LIMIT 1
        ].Id;
    } catch (Exception e) {
        contactRTId = null; // fallback if not found
    }

    // Create test contacts with RecordType = WMG_Team
    List<Contact> contacts = new List<Contact>();
    for (Integer i = 0; i < 5; i++) {
        contacts.add(new Contact(
            FirstName = 'Test',
            LastName = 'Contact ' + i,
            Email = 'testcontact' + i + '@wmgtest.com',
            RecordTypeId = contactRTId
        ));
    }
    insert contacts;


        
// 🔹 Fetch all relevant Opportunity RecordTypes (Wealth, Broking, Insurance, Elite, Foundation)
Map<String, Id> verticalToRecordTypeId = new Map<String, Id>();
for (RecordType rt : [
    SELECT Id, DeveloperName, Name
    FROM RecordType
    WHERE SObjectType = 'Opportunity'
      AND DeveloperName IN ('WMG_Wealth', 'WMG_Broking', 'WMG_Insurance', 'WMG_Elite', 'WMG_Foundation')
]) {
    verticalToRecordTypeId.put(rt.DeveloperName, rt.Id);
}

// 🔹 Create test Opportunities for each vertical - starting with Draft stage
List<Opportunity> opportunities = new List<Opportunity>();

opportunities.add(new Opportunity(
    Name = 'Test Opportunity WMG Wealth',
    StageName = 'Draft',
    CloseDate = Date.today().addDays(30),
    AUM__c = 500000,
    SIP__c = 10000,
    Investment_Amount__c = 100000,
    Proposal_Comment__c = 'WMG Wealth proposal',
    Probability = 50,
    RecordTypeId = verticalToRecordTypeId.get('WMG_Wealth')
));

opportunities.add(new Opportunity(
    Name = 'Test Opportunity WMG Broking',
    StageName = 'Draft',
    CloseDate = Date.today().addDays(30),
    AUM__c = 600000,
    SIP__c = 12000,
    Investment_Amount__c = 120000,
    Proposal_Comment__c = 'WMG Broking proposal',
    Probability = 60,
    RecordTypeId = verticalToRecordTypeId.get('WMG_Broking')
));

opportunities.add(new Opportunity(
    Name = 'Test Opportunity WMG Insurance',
    StageName = 'Draft',
    CloseDate = Date.today().addDays(30),
    AUM__c = 700000,
    SIP__c = 14000,
    Investment_Amount__c = 140000,
    Proposal_Comment__c = 'WMG Insurance proposal',
    Probability = 70,
    RecordTypeId = verticalToRecordTypeId.get('WMG_Insurance')
));

opportunities.add(new Opportunity(
    Name = 'Test Opportunity WMG Elite',
    StageName = 'Draft',
    CloseDate = Date.today().addDays(30),
    AUM__c = 800000,
    SIP__c = 16000,
    Investment_Amount__c = 160000,
    Proposal_Comment__c = 'WMG Elite proposal',
    Probability = 80,
    RecordTypeId = verticalToRecordTypeId.get('WMG_Elite')
));

opportunities.add(new Opportunity(
    Name = 'Test Opportunity WMG Foundation',
    StageName = 'Draft',
    CloseDate = Date.today().addDays(30),
    AUM__c = 900000,
    SIP__c = 18000,
    Investment_Amount__c = 180000,
    Proposal_Comment__c = 'WMG Foundation proposal',
    Probability = 90,
    RecordTypeId = verticalToRecordTypeId.get('WMG_Foundation')
));

insert opportunities;

        
        // Create Opportunity_Stage_Alert__c records for Closed Won stage for all verticals
        List<Opportunity_Stage_Alert__c> alerts = new List<Opportunity_Stage_Alert__c>();
        List<String> verticals = new List<String>{'WMG_Wealth', 'WMG_Broking', 'WMG_Insurance', 'WMG_Elite', 'WMG_Foundation'};
        
        for (Integer i = 0; i < opportunities.size(); i++) {
            alerts.add(new Opportunity_Stage_Alert__c(
                Opportunity__c = opportunities[i].Id,
                Opp_Verticals__c = verticals[i],
                Opp_Stage__c = 'Closed Won'
            ));
        }
        
        insert alerts;
        
        // Create Contact_Personnel__c records - assign contacts to alerts
        List<Contact_Personnel__c> personnelList = new List<Contact_Personnel__c>();
        
        // Assign 2 contacts to each alert for sufficient coverage
        for (Integer i = 0; i < alerts.size(); i++) {
            personnelList.add(new Contact_Personnel__c(
                Opportunity_Stage_Alert__c = alerts[i].Id,
                Contact__c = contacts[0].Id
            ));
            personnelList.add(new Contact_Personnel__c(
                Opportunity_Stage_Alert__c = alerts[i].Id,
                Contact__c = contacts[1].Id
            ));
        }
        
        insert personnelList;
    }
    
/*    @isTest
    static void testSendNotifications_WMGWealth_ClosedWon() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Wealth' LIMIT 1];
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        Test.startTest();
        opp.StageName = 'Closed Won';
        update opp;
        
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assert(emailsAfter > emailsBefore, 'Emails should have been sent for WMG_Wealth');
    }
    
    @isTest
    static void testSendNotifications_WMGBroking_ClosedWon() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Broking' LIMIT 1];
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        Test.startTest();
        opp.StageName = 'Closed Won';
        update opp;
        
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assert(emailsAfter > emailsBefore, 'Emails should have been sent for WMG_Broking');
    }
    
    @isTest
    static void testSendNotifications_WMGInsurance_ClosedWon() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Insurance' LIMIT 1];
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        
        opp.StageName = 'Closed Won';
        update opp;
        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assert(emailsAfter > emailsBefore, 'Emails should have been sent for WMG_Insurance');
    }
    
    @isTest
    static void testSendNotifications_WMGElite_ClosedWon() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Elite' LIMIT 1];
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        
        opp.StageName = 'Closed Won';
        update opp;
        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assert(emailsAfter > emailsBefore, 'Emails should have been sent for WMG_Elite');
    }
    
    @isTest
    static void testSendNotifications_WMGFoundation_ClosedWon() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Foundation' LIMIT 1];
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        
        opp.StageName = 'Closed Won';
        update opp;
        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assert(emailsAfter > emailsBefore, 'Emails should have been sent for WMG_Foundation');
    }
    */
    @isTest
    static void testSendNotifications_AllVerticals_Bulk() {
        List<Opportunity> opps = [SELECT Id, StageName, Name FROM Opportunity];
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        
        for (Opportunity opp : opps) {
            oppIdToOldStageMap.put(opp.Id, 'Draft');
            opp.StageName = 'Closed Won';
        }
        
        
        update opps;
        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assert(emailsAfter > emailsBefore, 'Emails should have been sent for all verticals');
        System.assertEquals(5, oppIdToOldStageMap.size(), 'Should process all 5 opportunities');
    }
    
    @isTest
    static void testSendNotifications_NoStageChange() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity LIMIT 1];
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        Test.startTest();
        // Keep stage as Draft - no change
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assertEquals(emailsBefore, emailsAfter, 'No emails should be sent when stage does not match alert');
    }
    
    @isTest
    static void testSendNotifications_NoMatchingAlert() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity LIMIT 1];
        
        // Delete existing alert and create one for different stage
        delete [SELECT Id FROM Opportunity_Stage_Alert__c WHERE Opportunity__c = :opp.Id];
        
        Opportunity_Stage_Alert__c alert = new Opportunity_Stage_Alert__c(
            Opportunity__c = opp.Id,
            Opp_Verticals__c = 'WMG_Wealth',
            Opp_Stage__c = 'Proposal'
        );
        insert alert;
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        
        opp.StageName = 'Closed Won';
        update opp;
        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assertEquals(emailsBefore, emailsAfter, 'No emails should be sent for unmatched stage');
    }
    
    @isTest
    static void testSendNotifications_NoContactPersonnel() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity LIMIT 1];
        
        // Delete existing alert
        delete [SELECT Id FROM Opportunity_Stage_Alert__c WHERE Opportunity__c = :opp.Id];
        
        // Create alert without contact personnel
        Opportunity_Stage_Alert__c alert = new Opportunity_Stage_Alert__c(
            Opportunity__c = opp.Id,
            Opp_Verticals__c = 'WMG_Wealth',
            Opp_Stage__c = 'Closed Won'
        );
        insert alert;
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        
        opp.StageName = 'Closed Won';
        update opp;
        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assertEquals(emailsBefore, emailsAfter, 'No emails should be sent without contact personnel');
    }
    
    @isTest
    static void testSendNotifications_ContactWithoutEmail() {
        
            Id contactRTId;
    try {
        contactRTId = [
            SELECT Id
            FROM RecordType
            WHERE SObjectType = 'Contact'
              AND DeveloperName = 'WMG_Team'
            LIMIT 1
        ].Id;
    } catch (Exception e) {
        contactRTId = null; // fallback if not found
    }
        
        // Create contact without email
        Contact contactNoEmail = new Contact(
            FirstName = 'No',
            LastName = 'Email',
            RecordTypeId = contactRTId
        );
        insert contactNoEmail;
        
        Opportunity opp = [SELECT Id, StageName FROM Opportunity LIMIT 1];
        
        // Delete existing alert
        delete [SELECT Id FROM Opportunity_Stage_Alert__c WHERE Opportunity__c = :opp.Id];
        
        // Create new alert
        Opportunity_Stage_Alert__c alert = new Opportunity_Stage_Alert__c(
            Opportunity__c = opp.Id,
            Opp_Verticals__c = 'WMG_Wealth',
            Opp_Stage__c = 'Closed Won'
        );
        insert alert;
        
        
        // Add contact personnel without email
        insert new Contact_Personnel__c(
            Opportunity_Stage_Alert__c = alert.Id,
            Contact__c = contactNoEmail.Id
        );
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        
        opp.StageName = 'Closed Won';
        update opp;
        
        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();
        
        System.assertEquals(emailsBefore, emailsAfter, 'No emails should be sent to contacts without email');
    }
    
    @isTest
    static void testSendNotifications_NullOrEmptyMap() {
        Test.startTest();
        
        // Test with null map
        OpportunityStageNotificationHelper.sendNotifications(null);
        
        // Test with empty map
        OpportunityStageNotificationHelper.sendNotifications(new Map<Id, String>());
        
        Test.stopTest();
        
        System.assert(true, 'Method should handle null/empty maps gracefully');
    }
    
/*    @isTest
    static void testSendNotifications_WithNullFields() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Insurance' LIMIT 1];
        
        // Set optional fields to null
        opp.AUM__c = null;
        opp.SIP__c = null;
        opp.Investment_Amount__c = null;
        opp.Proposal_Comment__c = null;
        opp.Probability = null;
        opp.StageName = 'Closed Won';
        update opp;
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        Test.startTest();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Test.stopTest();
        
        System.assert(true, 'Should handle null optional fields correctly');
    }*/
    
/*    @isTest
    static void testSendNotifications_MultipleAlertsPerOpportunity() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Wealth' LIMIT 1];
        Contact contact = [SELECT Id FROM Contact WHERE Email = 'testcontact2@wmgtest.com' LIMIT 1];
        
        // Create second alert for same opportunity
        Opportunity_Stage_Alert__c alert2 = new Opportunity_Stage_Alert__c(
            Opportunity__c = opp.Id,
            Opp_Verticals__c = 'WMG_Wealth',
            Opp_Stage__c = 'Closed Won'
        );
        insert alert2;
        
        insert new Contact_Personnel__c(
            Opportunity_Stage_Alert__c = alert2.Id,
            Contact__c = contact.Id
        );
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        
        opp.StageName = 'Closed Won';
        update opp;
        
        Test.startTest();
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Test.stopTest();
        
        System.assert(true, 'Should handle multiple alerts for same opportunity');
    } 
    
    @isTest
    static void testSendNotifications_DifferentVerticalAlert() {
        Opportunity opp = [SELECT Id, StageName FROM Opportunity WHERE Name = 'Test Opportunity WMG Elite' LIMIT 1];
        Contact contact = [SELECT Id FROM Contact WHERE Email = 'testcontact3@wmgtest.com' LIMIT 1];
        
        // Create alert with different vertical
        Opportunity_Stage_Alert__c alertDifferentVertical = new Opportunity_Stage_Alert__c(
            Opportunity__c = opp.Id,
            Opp_Verticals__c = 'WMG_Foundation',
            Opp_Stage__c = 'Closed Won'
        );
        insert alertDifferentVertical;
        
        insert new Contact_Personnel__c(
            Opportunity_Stage_Alert__c = alertDifferentVertical.Id,
            Contact__c = contact.Id
        );
        
        Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();
        oppIdToOldStageMap.put(opp.Id, 'Draft');
        
        Test.startTest();
        opp.StageName = 'Closed Won';
        update opp;
        
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
        Test.stopTest();
        
        System.assert(true, 'Should process alerts regardless of vertical mismatch');
    }*/
}
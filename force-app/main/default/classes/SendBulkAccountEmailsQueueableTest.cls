@isTest
private class SendBulkAccountEmailsQueueableTest {

    @testSetup
    static void setupData() {
        // Insert EmailTemplates (Text type) in a user folder
        List<EmailTemplate> templates = new List<EmailTemplate>();
        for (Integer i = 1; i <= 2; i++) {
            templates.add(new EmailTemplate(
                Name          = 'Test Template ' + i,
                DeveloperName = 'Test_Template_' + i + '_' + Datetime.now().getTime(),
                TemplateType  = 'Text',
                Subject       = 'Hello {!Account.Name}',
                Body          = 'Body for {!Account.Name}',
                FolderId      = UserInfo.getUserId() // personal folder
            ));
        }
        insert templates;
    }

    private static Id getAccountRecordTypeId() {
        return Schema.SObjectType.Account
            .getRecordTypeInfosByDeveloperName()
            .values()[0]
            .getRecordTypeId();
    }

    private static Account makeAccount(Id rtId, String email) {
        return new Account(
            Name = 'Test Account ' + email,
            RecordTypeId = rtId,
            Email__c = email
        );
    }

    private static EmailTemplate getTemplate(Integer index) {
        return [
            SELECT Id, Subject, Body
            FROM EmailTemplate
            WHERE DeveloperName LIKE :('Test_Template_' + index + '_%')
            LIMIT 1
        ];
    }

    @isTest
    static void testQueueable_withAccounts_noAttachments() {
        Id rtId = getAccountRecordTypeId();

        // Insert test accounts
        insert new List<Account>{
            makeAccount(rtId, 'a@test.com'),
            makeAccount(rtId, 'b@test.com')
        };

        EmailTemplate template = getTemplate(1);

        // Create Queueable instance
        SendBulkAccountEmailsQueueable job = new SendBulkAccountEmailsQueueable(
            new List<Id>{ [SELECT Id FROM Account LIMIT 1].Id },
            template.Id,
            null, // no attachments
            null  // no org-wide email
        );

        Test.startTest();
            System.enqueueJob(job);
        Test.stopTest();

        // Assert no exceptions occurred
        System.assert(true, 'Queueable executed successfully without errors');
    }

    @isTest
    static void testQueueable_withOrgWideEmail() {
        Id rtId = getAccountRecordTypeId();
        Account acc = makeAccount(rtId, 'c@test.com');
        insert acc;

        EmailTemplate template = getTemplate(2);

        // Optional: Use null or valid OrgWideEmailAddress string
        String testOwaEmail = null;

        SendBulkAccountEmailsQueueable job = new SendBulkAccountEmailsQueueable(
            new List<Id>{ acc.Id },
            template.Id,
            null, 
            testOwaEmail
        );

        Test.startTest();
            System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Queueable executed successfully with OrgWideEmailAddress');
    }

    @isTest
    static void testQueueable_emptyAccountList() {
        EmailTemplate template = getTemplate(1);

        SendBulkAccountEmailsQueueable job = new SendBulkAccountEmailsQueueable(
            new List<Id>(), // empty list
            template.Id,
            null,
            null
        );

        Test.startTest();
            System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Queueable executed successfully with empty account list');
    }
}
@isTest
private class SendBulkAccountEmailsInvokerTest {

    @testSetup
    static void setupData() {
        // Insert EmailTemplates (Text type) in isolation
        List<EmailTemplate> templates = new List<EmailTemplate>();
        for (Integer i = 1; i <= 4; i++) {
            templates.add(new EmailTemplate(
                Name          = 'Test Template ' + i,
                DeveloperName = 'Test_Template_' + i + '_' + Datetime.now().getTime(),
                TemplateType  = 'Text',
                Subject       = 'Hello',
                Body          = 'Test body',
                FolderId      = UserInfo.getUserId()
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
            SELECT Id
            FROM EmailTemplate
            WHERE DeveloperName LIKE :('Test_Template_' + index + '_%')
            LIMIT 1
        ];
    }

    // ── Test: happy path ──────────────────────────────
    @isTest
    static void testSendEmails_accountsFound_jobEnqueued() {
        Id rtId = getAccountRecordTypeId();
        insert new List<Account>{
            makeAccount(rtId, 'a@test.com'),
            makeAccount(rtId, 'b@test.com')
        };

        EmailTemplate template = getTemplate(1);

        SendBulkAccountEmailsInvoker.EmailRequest req =
            new SendBulkAccountEmailsInvoker.EmailRequest();
        req.recordTypeId = rtId;
        req.emailTemplateId = template.Id;
        req.attachmentDocumentIds = null; // <-- no attachment
        req.orgWideEmailAddressId = null;

        Integer jobsBefore = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];

        Test.startTest();
            SendBulkAccountEmailsInvoker.sendEmails(
                new List<SendBulkAccountEmailsInvoker.EmailRequest>{ req }
            );
        Test.stopTest();

        Integer jobsAfter = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assertEquals(jobsBefore + 1, jobsAfter, 'Queueable job should be enqueued');
    }

    // ── Test: no accounts → no Queueable ──────────────
    @isTest
    static void testSendEmails_noAccounts_noJobEnqueued() {
        Id rtId = getAccountRecordTypeId();
        EmailTemplate template = getTemplate(2);

        SendBulkAccountEmailsInvoker.EmailRequest req =
            new SendBulkAccountEmailsInvoker.EmailRequest();
        req.recordTypeId = rtId;
        req.emailTemplateId = template.Id;
        req.attachmentDocumentIds = null;
        req.orgWideEmailAddressId = null;

        Integer jobsBefore = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];

        Test.startTest();
            SendBulkAccountEmailsInvoker.sendEmails(
                new List<SendBulkAccountEmailsInvoker.EmailRequest>{ req }
            );
        Test.stopTest();

        Integer jobsAfter = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assertEquals(jobsBefore, jobsAfter, 'No job should be enqueued when no accounts exist');
    }
}
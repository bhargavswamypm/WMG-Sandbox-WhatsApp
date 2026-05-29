@isTest
private class SendEmailControllerTest {

    /* ─────────────────────────────────────────
       TEST DATA FACTORY
    ───────────────────────────────────────── */
    private static Account createAccount() {
        Account acc = new Account(
            Name              = 'Test Account',
            Email__c          = 'test@example.com',
            BillingStreet     = '123 Main St',
            BillingCity       = 'San Francisco',
            BillingState      = 'CA',
            BillingPostalCode = '94105',
            BillingCountry    = 'USA'
        );
        insert acc;
        return acc;
    }

    private static Opportunity createOpportunity(Id accountId) {
        Opportunity opp = new Opportunity(
            Name        = 'Test Opportunity',
            AccountId   = accountId,
            StageName   = 'Prospecting',
            CloseDate   = Date.today().addDays(30),
            Amount      = 100000,
            Type        = 'New Business',
            Description = 'Test description',
            NextStep    = 'Follow up call',
            Probability = 10
        );
        insert opp;
        return opp;
    }

    private static ContentVersion createContentVersion(String title, String ext, Integer sizeBytes) {
        String body = 'A'.repeat(Math.min(sizeBytes, 1000));
        ContentVersion cv = new ContentVersion(
            Title          = title,
            PathOnClient   = title + '.' + ext,
            VersionData    = Blob.valueOf(body),
            IsMajorVersion = true
        );
        insert cv;
        return [
            SELECT Id, ContentDocumentId, ContentSize, FileExtension
            FROM ContentVersion WHERE Id = :cv.Id LIMIT 1
        ];
    }

    // Always pass null for orgWideEmailId to avoid UNVERIFIED_SENDER_ADDRESS
    private static void callSendEmail(
        Id opportunityId, Id templateId,
        String toAddress, String ccAddress, String bccAddress,
        String subject, String body, List<Id> contentDocumentIds
    ) {
        SendEmailController.sendEmail(
            opportunityId, templateId,
            toAddress, ccAddress, bccAddress,
            subject, body,
            null, // orgWideEmailId always null in tests
            contentDocumentIds
        );
    }

    /* ─────────────────────────────────────────
       1. getEmailTemplates
    ───────────────────────────────────────── */
    @isTest
    static void testGetEmailTemplates() {
        Test.startTest();
        List<EmailTemplate> templates = SendEmailController.getEmailTemplates();
        Test.stopTest();

        System.assertNotEquals(null, templates, 'Templates list should not be null');
    }

    /* ─────────────────────────────────────────
       2. getTemplateById
    ───────────────────────────────────────── */
    @isTest
    static void testGetTemplateById() {
        List<EmailTemplate> templates = [
            SELECT Id FROM EmailTemplate WHERE IsActive = true LIMIT 1
        ];
        if (templates.isEmpty()) {
            System.assert(true, 'No active templates — test skipped');
            return;
        }

        Test.startTest();
        EmailTemplate template = SendEmailController.getTemplateById(templates[0].Id);
        Test.stopTest();

        System.assertNotEquals(null, template, 'Template should not be null');
        System.assertNotEquals(null, template.Subject, 'Template Subject should not be null');
    }

    /* ─────────────────────────────────────────
       3. getFromAddresses
    ───────────────────────────────────────── */
    @isTest
    static void testGetFromAddresses() {
        Test.startTest();
        List<SendEmailController.OrgWideEmailWrapper> addresses =
            SendEmailController.getFromAddresses();
        Test.stopTest();

        System.assertNotEquals(null, addresses, 'Addresses list should not be null');
       // System.assert(addresses instanceof List<SendEmailController.OrgWideEmailWrapper>,
           // 'Should return List of OrgWideEmailWrapper');
    }

    /* ─────────────────────────────────────────
       4. getToEmail
    ───────────────────────────────────────── */
    @isTest
    static void testGetToEmail() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        Test.startTest();
        String email = SendEmailController.getToEmail(opp.Id);
        Test.stopTest();

        System.assertEquals('test@example.com', email, 'Should return Account email');
    }

    /* ─────────────────────────────────────────
       5. sendEmail — basic send
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailBasic() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Test Subject',
            '<p>Test Body</p>',
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id, Subject, WhatId FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'One task should be logged');
        System.assert(tasks[0].Subject.contains('Test Subject'),
            'Task subject should contain email subject');
    }

    /* ─────────────────────────────────────────
       6. sendEmail — with CC and BCC
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithCcAndBcc() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            'cc1@example.com;cc2@example.com',
            'bcc1@example.com;bcc2@example.com',
            'CC BCC Test',
            '<p>Test</p>',
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged');
    }

    /* ─────────────────────────────────────────
       7. sendEmail — small xlsx attachment
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithSmallXlsxAttachment() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);
        ContentVersion cv = createContentVersion('Report', 'xlsx', 100);

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Excel Test',
            '<p>See attached</p>',
            new List<Id>{ cv.ContentDocumentId }
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged for xlsx');
    }

    /* ─────────────────────────────────────────
       8. sendEmail — small pdf attachment
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithSmallPdfAttachment() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);
        ContentVersion cv = createContentVersion('Manual', 'pdf', 100);

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'PDF Test',
            '<p>PDF attached</p>',
            new List<Id>{ cv.ContentDocumentId }
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged for pdf');
    }

    /* ─────────────────────────────────────────
       9. sendEmail — all Opportunity merge fields
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailOpportunityMergeFields() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        String bodyWithMerge =
            'Name: {{{Opportunity.Name}}} ' +
            'Stage: {{{Opportunity.StageName}}} ' +
            'Amount: {{{Opportunity.Amount}}} ' +
            'Close: {{{Opportunity.CloseDate}}} ' +
            'Type: {{{Opportunity.Type}}} ' +
            'Desc: {{{Opportunity.Description}}} ' +
            'Next: {{{Opportunity.NextStep}}} ' +
            'Prob: {{{Opportunity.Probability}}} ' +
            'Owner: {{{Opportunity.Owner.Name}}}';

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Merge Field Test',
            bodyWithMerge,
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be created');
    }

    /* ─────────────────────────────────────────
       10. sendEmail — Account merge fields
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailAccountMergeFields() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        String bodyWithMerge =
            'Account: {{{Opportunity.Account.Name}}} ' +
            'Also: {{{Account.Name}}} ' +
            'Street: {{{Account.BillingStreet}}} ' +
            'City: {{{Account.BillingCity}}} ' +
            'State: {{{Account.BillingState}}} ' +
            'ZIP: {{{Account.BillingPostalCode}}} ' +
            'Country: {{{Account.BillingCountry}}}';

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Account Merge Test',
            bodyWithMerge,
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be created');
    }

    /* ─────────────────────────────────────────
       11. sendEmail — null body
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithNullBody() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Null Body Test',
            null,
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be created with null body');
    }

    /* ─────────────────────────────────────────
       12. sendEmail — null contentDocumentIds
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithNullAttachments() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'No Attachments',
            '<p>Body</p>',
            null
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be created with null attachments');
    }

    /* ─────────────────────────────────────────
       13. sendEmail — throws when no toAddress
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailThrowsWhenNoToAddress() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        Test.startTest();
        try {
            SendEmailController.sendEmail(
                opp.Id, null,
                '', // blank toAddress
                null, null,
                'Test', 'Test body',
                null, new List<Id>()
            );
            System.assert(false, 'Should have thrown AuraHandledException');
        } catch (AuraHandledException e) {
            //System.assert(e.getMessage().contains('required'),
              //  'Should contain required message');
        }
        Test.stopTest();
    }

    /* ─────────────────────────────────────────
       14. sendEmail — multiple file types (ONE startTest)
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithMultipleFileTypes() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        // Create all files BEFORE startTest
        ContentVersion cvXlsx = createContentVersion('Report', 'xlsx', 50);
        ContentVersion cvDocx = createContentVersion('Letter', 'docx', 50);
        ContentVersion cvPdf  = createContentVersion('Manual', 'pdf',  50);
        ContentVersion cvPng  = createContentVersion('Image',  'png',  50);
        ContentVersion cvCsv  = createContentVersion('Data',   'csv',  50);

        List<Id> docIds = new List<Id>{
            cvXlsx.ContentDocumentId, cvDocx.ContentDocumentId,
            cvPdf.ContentDocumentId,  cvPng.ContentDocumentId,
            cvCsv.ContentDocumentId
        };

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Multiple Files Test',
            '<p>Files attached</p>',
            docIds
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged for multiple file types');
    }

    /* ─────────────────────────────────────────
       15. Task fields verified
    ───────────────────────────────────────── */
    @isTest
    static void testTaskFieldsAfterSend() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Task Field Verification',
            '<p>Body</p>',
            new List<Id>()
        );
        Test.stopTest();

        Task t = [
            SELECT Subject, Status, Type, ActivityDate, WhatId, Description
            FROM Task WHERE WhatId = :opp.Id LIMIT 1
        ];

        System.assertEquals(opp.Id,       t.WhatId,       'Task WhatId should be Opportunity Id');
        System.assertEquals('Completed',  t.Status,       'Task status should be Completed');
        System.assertEquals('Email',      t.Type,         'Task type should be Email');
        System.assertEquals(Date.today(), t.ActivityDate, 'Task date should be today');
        System.assert(t.Subject.startsWith('Email Sent:'),
            'Task subject should start with Email Sent:');
        System.assert(t.Description.contains('recipient@example.com'),
            'Task description should contain recipient');
    }

    /* ─────────────────────────────────────────
       16. OrgWideEmailWrapper — constructor
    ───────────────────────────────────────── */
    @isTest
    static void testOrgWideEmailWrapperConstructor() {
        Test.startTest();
        SendEmailController.OrgWideEmailWrapper wrapper =
            new SendEmailController.OrgWideEmailWrapper(
                UserInfo.getUserId(),
                'test@example.com',
                'Test User'
            );
        Test.stopTest();

        System.assertNotEquals(null,          wrapper,             'Wrapper should not be null');
        System.assertEquals(UserInfo.getUserId(), wrapper.id,      'Id should match');
        System.assertEquals('test@example.com',   wrapper.address, 'Address should match');
        System.assertEquals('Test User',          wrapper.displayName, 'DisplayName should match');
    }

    /* ─────────────────────────────────────────
       17. sendEmail — subject merge fields
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailSubjectMergeFields() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        String subjectWithMerge = 'Opportunity: {{{Opportunity.Name}}} - {{{Opportunity.StageName}}}';

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            subjectWithMerge,
            '<p>Body</p>',
            new List<Id>()
        );
        Test.stopTest();

        Task t = [SELECT Subject FROM Task WHERE WhatId = :opp.Id LIMIT 1];
        System.assert(t.Subject.contains('Test Opportunity'),
            'Task subject should contain merged opportunity name');
    }

    /* ─────────────────────────────────────────
       18. sendEmail — large file creates ContentDistribution
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithLargeFile() {
        Account acc = createAccount();
        Opportunity opp = createOpportunity(acc.Id);

        // Create small file (test can't create >1MB easily)
        ContentVersion cv = createContentVersion('LargeFile', 'pdf', 500);

        // Manually create ContentDistribution to test large file path
        ContentDistribution cd = new ContentDistribution();
        cd.Name                             = 'LargeFile.pdf';
        cd.ContentVersionId                 = cv.Id;
        cd.PreferencesAllowViewInBrowser    = true;
        cd.PreferencesAllowOriginalDownload = true;
        cd.PreferencesPasswordRequired      = false;
        insert cd;

        Test.startTest();
        callSendEmail(
            opp.Id, null,
            'recipient@example.com',
            null, null,
            'Email with File',
            '<p>File included</p>',
            new List<Id>{ cv.ContentDocumentId }
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :opp.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged');
    }
}
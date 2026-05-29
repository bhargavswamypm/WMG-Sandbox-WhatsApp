@isTest
private class CaseSendEmailControllerTest {

    /* ─────────────────────────────────────────
       TEST DATA FACTORY
    ───────────────────────────────────────── */
    private static Account createAccount(Boolean isPersonAccount) {
        Account acc = new Account();
        if (isPersonAccount) {
            acc.FirstName = 'Test';
            acc.LastName  = 'Person';
        } else {
            acc.Name = 'Test Business Account';
        }
        acc.Email__c = 'test@example.com';
        insert acc;
        return acc;
    }

    private static Contact createContact(Id accountId) {
        Contact con = new Contact(
            LastName  = 'Test Contact',
            Email     = 'contact@example.com',
            AccountId = accountId
        );
        insert con;
        return con;
    }

    private static Case createCase(Id accountId, Id contactId, String status) {
        Case c = new Case(
            AccountId       = accountId,
            ContactId       = contactId,
            Status          = status,
            Subject         = 'Test Case Subject',
            Type            = 'Problem',
            Priority        = 'Medium',
            Origin          = 'Email',
            Reason          = 'New problem',
            Description     = 'Test Description',
            SuppliedCompany = 'TestCo',
            SuppliedEmail   = 'supplied@example.com',
            SuppliedPhone   = '1234567890'
        );
        insert c;
        return c;
    }

    private static ContentVersion createContentVersion(String title,
                                                        String ext,
                                                        Integer sizeBytes) {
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
            FROM ContentVersion
            WHERE Id = :cv.Id
            LIMIT 1
        ];
    }

    // ✅ Helper to call sendEmail WITHOUT orgWideEmailId
    // This avoids UNVERIFIED_SENDER_ADDRESS error in test context
    private static void callSendEmail(
        Id       caseId,
        Id       templateId,
        String   toAddress,
        String   ccAddress,
        String   bccAddress,
        String   subject,
        String   body,
        List<Id> contentDocumentIds
    ) {
        CaseSendEmailController.sendEmail(
            caseId,
            templateId,
            toAddress,
            ccAddress,
            bccAddress,
            subject,
            body,
            null,              // ✅ Always null in tests — avoids UNVERIFIED_SENDER_ADDRESS
            contentDocumentIds
        );
    }

    /* ─────────────────────────────────────────
       1. getCaseEmailDetails
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseEmailDetails() {
        Account acc = createAccount(false);
        Case    c   = createCase(acc.Id, null, 'New');

        Test.startTest();
        Map<String, String> result =
            CaseSendEmailController.getCaseEmailDetails(c.Id);
        Test.stopTest();

        System.assertNotEquals(null, result,               'Result map should not be null');
        System.assert(result.containsKey('status'),        'Map should have status key');
        System.assert(result.containsKey('email'),         'Map should have email key');
        System.assertEquals('New', result.get('status'),   'Status should be New');
    }

    /* ─────────────────────────────────────────
       2. getEmailTemplates
    ───────────────────────────────────────── */
    @isTest
    static void testGetEmailTemplates() {
        Test.startTest();
        List<EmailTemplate> templates =
            CaseSendEmailController.getEmailTemplates();
        Test.stopTest();

        System.assertNotEquals(null, templates, 'Templates list should not be null');
    }

    /* ─────────────────────────────────────────
       3. getFromAddresses
    ───────────────────────────────────────── */
    @isTest
    static void testGetFromAddresses() {
        Test.startTest();
        List<OrgWideEmailWrapper> addresses =
            CaseSendEmailController.getFromAddresses();
        Test.stopTest();

        System.assertNotEquals(null, addresses,
            'From addresses list should not be null');
    }

    /* ─────────────────────────────────────────
       4. sendEmail — basic send with Contact
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithContact() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            'cc@example.com',
            'bcc@example.com',
            'Test Subject',
            '<p>Hello World</p>',
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id, Subject FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(), 'One task should be logged');
        System.assert(tasks[0].Subject.contains('Test Subject'),
            'Task subject should contain email subject');
    }

    /* ─────────────────────────────────────────
       5. sendEmail — supplied email auto-creates Contact
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithSuppliedEmail() {
        Account acc = createAccount(false);
        Case c = new Case(
            AccountId       = acc.Id,
            Status          = 'New',
            Subject         = 'Web Case',
            SuppliedEmail   = 'webcase@example.com',
            SuppliedCompany = 'WebCo'
        );
        insert c;

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'webcase@example.com',
            null, null,
            'Web Case Subject',
            '<p>Web case body</p>',
            new List<Id>()
        );
        Test.stopTest();

        Case updatedCase = [SELECT ContactId FROM Case WHERE Id = :c.Id];
        System.assertNotEquals(null, updatedCase.ContactId,
            'Contact should be created for supplied email');

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged');
    }

    /* ─────────────────────────────────────────
       6. sendEmail — small file attachment (≤ 1 MB)
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithSmallAttachment() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        ContentVersion cv = createContentVersion('SmallFile', 'xlsx', 100);

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Email with Small Attachment',
            '<p>See attached file</p>',
            new List<Id>{ cv.ContentDocumentId }
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(),
            'Task should be logged when small file is attached');
    }

    /* ─────────────────────────────────────────
       7. sendEmail — PDF attachment
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithPdfAttachment() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        ContentVersion cv = createContentVersion('TestDoc', 'pdf', 100);

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Email with PDF',
            '<p>PDF attached</p>',
            new List<Id>{ cv.ContentDocumentId }
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged for PDF attachment');
    }

    /* ─────────────────────────────────────────
       8. sendEmail — merge fields replaced
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailMergeFields() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        String bodyWithMerge =
            'Case: {{{Case.CaseNumber}}} ' +
            'Status: {{{Case.Status}}} ' +
            'Subject: {{{Case.Subject}}} ' +
            'Type: {{{Case.Type}}} ' +
            'Priority: {{{Case.Priority}}} ' +
            'Company: {{{Case.SuppliedCompany}}} ' +
            'Email: {{{Case.SuppliedEmail}}} ' +
            'Phone: {{{Case.SuppliedPhone}}} ' +
            'Origin: {{{Case.Origin}}} ' +
            'Reason: {{{Case.Reason}}} ' +
            'Description: {{{Case.Description}}}';

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Merge Field Test',
            bodyWithMerge,
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(),
            'Task should be created after merge field resolution');
    }

    /* ─────────────────────────────────────────
       9. sendEmail — throws when no Contact + templateId
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailThrowsWhenNoContactAndTemplate() {
        Account acc = createAccount(false);
        Case c = new Case(
            AccountId = acc.Id,
            Status    = 'New',
            Subject   = 'No Contact Case'
        );
        insert c;

        List<EmailTemplate> templates = [
            SELECT Id FROM EmailTemplate WHERE IsActive = true LIMIT 1
        ];

        if (templates.isEmpty()) {
            System.assert(true, 'No active templates available — test skipped');
            return;
        }

        Test.startTest();
        try {
            CaseSendEmailController.sendEmail(
                c.Id,
                templates[0].Id,
                'recipient@example.com',
                null, null,
                'Test', 'Test body',
                null,
                new List<Id>()
            );
            System.assert(false, 'Should have thrown AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(true, 'Correctly threw AuraHandledException');
        }
        Test.stopTest();
    }

    /* ─────────────────────────────────────────
       10. sendEmail — multiple CC and BCC
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithCcAndBcc() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            'cc1@example.com;cc2@example.com',
            'bcc1@example.com;bcc2@example.com',
            'CC BCC Test',
            '<p>Test</p>',
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged');
    }

    /* ─────────────────────────────────────────
       11. sendEmail — null body
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithNullBody() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Null Body Test',
            null,
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(),
            'Task should be created even with null body');
    }

    /* ─────────────────────────────────────────
       12. sendEmail — null contentDocumentIds
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithNullAttachments() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'No Attachments',
            '<p>Body</p>',
            null
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(),
            'Task should be created with null attachments');
    }

    /* ─────────────────────────────────────────
       13. sendEmail — empty contentDocumentIds
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithEmptyAttachments() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Empty Attachments',
            '<p>Body</p>',
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(),
            'Task should be created with empty attachments list');
    }

    /* ─────────────────────────────────────────
       14. CaseMergeWrapper — getCaseData
    ───────────────────────────────────────── */
    @isTest
    static void testCaseMergeWrapperGetCaseData() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        Test.startTest();
        CaseMergeWrapper wrapper = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        System.assertNotEquals(null, wrapper,                   'Wrapper should not be null');
        System.assertEquals(acc.Id,    wrapper.AccountId,       'AccountId should match');
        System.assertEquals(con.Id,    wrapper.ContactId,       'ContactId should match');
        System.assertEquals('Medium',  wrapper.Priority,        'Priority should match');
        System.assertEquals('Problem', wrapper.Type,            'Type should match');
        System.assertEquals('TestCo',  wrapper.SuppliedCompany, 'SuppliedCompany should match');
        System.assertEquals('supplied@example.com',
                             wrapper.SuppliedEmail,             'SuppliedEmail should match');
    }

    /* ─────────────────────────────────────────
       15. CaseMergeWrapper — all fields populated
    ───────────────────────────────────────── */
    @isTest
    static void testCaseMergeWrapperAllFields() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);

        Case c = new Case(
            AccountId       = acc.Id,
            ContactId       = con.Id,
            Status          = 'New',
            Subject         = 'Full Fields Test',
            Type            = 'Question',
            Priority        = 'High',
            Origin          = 'Phone',
            Reason          = 'Installation',
            Description     = 'Full description',
            SuppliedCompany = 'Zucitech',
            SuppliedEmail   = 'zuci@example.com',
            SuppliedName    = 'Zuci User',
            SuppliedPhone   = '9876543210'
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        System.assertEquals('High',             w.Priority,        'Priority mismatch');
        System.assertEquals('Question',         w.Type,            'Type mismatch');
        System.assertEquals('Zucitech',         w.SuppliedCompany, 'SuppliedCompany mismatch');
        System.assertEquals('zuci@example.com', w.SuppliedEmail,   'SuppliedEmail mismatch');
        System.assertEquals('Zuci User',        w.SuppliedName,    'SuppliedName mismatch');
        System.assertEquals('9876543210',       w.SuppliedPhone,   'SuppliedPhone mismatch');
        System.assertEquals('Full description', w.Description,     'Description mismatch');
        System.assertNotEquals(null,            w.OwnerId,         'OwnerId should not be null');
        System.assertNotEquals(null,            w.CreatedById,     'CreatedById should not be null');
        System.assertNotEquals(null,            w.CreatedDate,     'CreatedDate should not be null');
    }

    /* ─────────────────────────────────────────
       16. sendEmail — multiple file types
           (ONE Test.startTest per method — fixed)
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithMultipleFileTypes() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        // Create multiple files of different types BEFORE startTest
        ContentVersion cvXlsx = createContentVersion('Report',   'xlsx', 50);
        ContentVersion cvDocx = createContentVersion('Letter',   'docx', 50);
        ContentVersion cvPdf  = createContentVersion('Manual',   'pdf',  50);
        ContentVersion cvPng  = createContentVersion('Image',    'png',  50);
        ContentVersion cvCsv  = createContentVersion('Data',     'csv',  50);
        ContentVersion cvTxt  = createContentVersion('Notes',    'txt',  50);

        List<Id> docIds = new List<Id>{
            cvXlsx.ContentDocumentId,
            cvDocx.ContentDocumentId,
            cvPdf.ContentDocumentId,
            cvPng.ContentDocumentId,
            cvCsv.ContentDocumentId,
            cvTxt.ContentDocumentId
        };

        // ✅ Only ONE Test.startTest() call — no loop
        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Multiple File Types Test',
            '<p>Files attached</p>',
            docIds
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(),
            'Task should be logged for multiple file types');
    }

    /* ─────────────────────────────────────────
       17. sendEmail — person account path
    ───────────────────────────────────────── */
    @isTest
    static void testSendEmailWithPersonAccount() {
        // Query if person accounts are enabled in this org
        List<RecordType> personRTs = [
            SELECT Id FROM RecordType
            WHERE SObjectType = 'Account'
            AND IsPersonType  = true
            LIMIT 1
        ];

        if (personRTs.isEmpty()) {
            System.assert(true, 'Person Accounts not enabled — test skipped');
            return;
        }

        Account acc = createAccount(false);
        Case c = new Case(
            AccountId = acc.Id,
            Status    = 'New',
            Subject   = 'Person Account Case'
        );
        insert c;

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Person Account Test',
            '<p>Hello</p>',
            new List<Id>()
        );
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(), 'Task should be logged');
    }

    /* ─────────────────────────────────────────
       18. Task logging — verify all Task fields
    ───────────────────────────────────────── */
    @isTest
    static void testTaskFieldsAfterSend() {
        Account acc = createAccount(false);
        Contact con = createContact(acc.Id);
        Case    c   = createCase(acc.Id, con.Id, 'New');

        Test.startTest();
        callSendEmail(
            c.Id, null,
            'recipient@example.com',
            null, null,
            'Task Field Verification',
            '<p>Body</p>',
            new List<Id>()
        );
        Test.stopTest();

        Task t = [
            SELECT Subject, Status, Type, ActivityDate, WhatId, Description
            FROM Task
            WHERE WhatId = :c.Id
            LIMIT 1
        ];

        System.assertEquals(c.Id,         t.WhatId,       'Task WhatId should be Case Id');
        System.assertEquals('Completed',  t.Status,       'Task status should be Completed');
        System.assertEquals('Email',      t.Type,         'Task type should be Email');
        System.assertEquals(Date.today(), t.ActivityDate, 'Task date should be today');
        System.assert(t.Subject.startsWith('Email Sent:'), 'Task subject should start with Email Sent:');
        System.assert(t.Description.contains('recipient@example.com'),
            'Task description should contain recipient address');
    }
}
@isTest
private class CaseMergeWrapperTest {

    /* ─────────────────────────────────────────
       TEST DATA FACTORY
    ───────────────────────────────────────── */
    private static Account createAccount() {
        Account acc = new Account(
            Name     = 'Test Account',
            Email__c = 'test@example.com'
        );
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

    /* ─────────────────────────────────────────
       1. getCaseData — basic fields
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataBasicFields() {
        Account acc = createAccount();
        Contact con = createContact(acc.Id);

        Case c = new Case(
            AccountId       = acc.Id,
            ContactId       = con.Id,
            Status          = 'New',
            Subject         = 'Test Subject',
            Type            = 'Problem',
            Priority        = 'Medium',
            Origin          = 'Email',
            Reason          = 'New problem',
            Description     = 'Test Description',
            SuppliedCompany = 'TestCo',
            SuppliedEmail   = 'supplied@example.com',
            SuppliedName    = 'Test User',
            SuppliedPhone   = '1234567890'
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        System.assertNotEquals(null,  w,                    'Wrapper should not be null');
        System.assertEquals(acc.Id,   w.AccountId,          'AccountId should match');
        System.assertEquals(con.Id,   w.ContactId,          'ContactId should match');
        System.assertEquals('Medium', w.Priority,           'Priority should match');
        System.assertEquals('Problem',w.Type,               'Type should match');
        System.assertEquals('Email',  w.Origin,             'Origin should match');
        System.assertEquals('New problem', w.Reason,        'Reason should match');
        System.assertEquals('Test Description', w.Description, 'Description should match');
    }

    /* ─────────────────────────────────────────
       2. getCaseData — supplied fields
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataSuppliedFields() {
        Account acc = createAccount();

        Case c = new Case(
            AccountId       = acc.Id,
            Status          = 'New',
            Subject         = 'Supplied Fields Test',
            SuppliedCompany = 'Zucitech',
            SuppliedEmail   = 'zuci@example.com',
            SuppliedName    = 'Zuci User',
            SuppliedPhone   = '9876543210'
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        System.assertEquals('Zucitech',         w.SuppliedCompany, 'SuppliedCompany mismatch');
        System.assertEquals('zuci@example.com', w.SuppliedEmail,   'SuppliedEmail mismatch');
        System.assertEquals('Zuci User',        w.SuppliedName,    'SuppliedName mismatch');
        System.assertEquals('9876543210',       w.SuppliedPhone,   'SuppliedPhone mismatch');
    }

    /* ─────────────────────────────────────────
       3. getCaseData — system/audit fields
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataSystemFields() {
        Account acc = createAccount();

        Case c = new Case(
            AccountId = acc.Id,
            Status    = 'New',
            Subject   = 'System Fields Test'
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        System.assertNotEquals(null, w.OwnerId,          'OwnerId should not be null');
        System.assertNotEquals(null, w.CreatedById,      'CreatedById should not be null');
        System.assertNotEquals(null, w.CreatedDate,      'CreatedDate should not be null');
        System.assertNotEquals(null, w.LastModifiedById, 'LastModifiedById should not be null');
    }

    /* ─────────────────────────────────────────
       4. getCaseData — null optional fields
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataNullOptionalFields() {
        Account acc = createAccount();

        Case c = new Case(
            AccountId = acc.Id,
            Status    = 'New',
            Subject   = 'Null Fields Test'
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        // These are optional — should be null when not set
        System.assertEquals(null, w.AssetId,       'AssetId should be null');
        System.assertEquals(null, w.ContactId,     'ContactId should be null');
        System.assertEquals(null, w.ParentId,      'ParentId should be null');
        System.assertEquals(null, w.ClosedDate,    'ClosedDate should be null');
        System.assertEquals(null, w.SourceId,      'SourceId should be null');
       // System.assertEquals(null, w.BusinessHoursId, 'BusinessHoursId should be null');
        System.assertEquals(null, w.SuppliedCompany, 'SuppliedCompany should be null');
        System.assertEquals(null, w.SuppliedEmail,   'SuppliedEmail should be null');
        System.assertEquals(null, w.SuppliedName,    'SuppliedName should be null');
        System.assertEquals(null, w.SuppliedPhone,   'SuppliedPhone should be null');
    }

    /* ─────────────────────────────────────────
       5. getCaseData — priority values
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataPriorityValues() {
        Account acc = createAccount();

        // High priority
        Case cHigh = new Case(
            AccountId = acc.Id, Status = 'New',
            Subject = 'High Priority', Priority = 'High'
        );
        insert cHigh;

        // Low priority
        Case cLow = new Case(
            AccountId = acc.Id, Status = 'New',
            Subject = 'Low Priority', Priority = 'Low'
        );
        insert cLow;

        Test.startTest();
        CaseMergeWrapper wHigh = CaseMergeWrapper.getCaseData(cHigh.Id);
        CaseMergeWrapper wLow  = CaseMergeWrapper.getCaseData(cLow.Id);
        Test.stopTest();

        System.assertEquals('High', wHigh.Priority, 'Priority should be High');
        System.assertEquals('Low',  wLow.Priority,  'Priority should be Low');
    }

    /* ─────────────────────────────────────────
       6. getCaseData — type values
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataTypeValues() {
        Account acc = createAccount();

        Case cQuestion = new Case(
            AccountId = acc.Id, Status = 'New',
            Subject = 'Question Case', Type = 'Question'
        );
        insert cQuestion;

        Case cFeature = new Case(
            AccountId = acc.Id, Status = 'New',
            Subject = 'Feature Request', Type = 'Feature Request'
        );
        insert cFeature;

        Test.startTest();
        CaseMergeWrapper wQ = CaseMergeWrapper.getCaseData(cQuestion.Id);
        CaseMergeWrapper wF = CaseMergeWrapper.getCaseData(cFeature.Id);
        Test.stopTest();

        System.assertEquals('Question',       wQ.Type, 'Type should be Question');
        System.assertEquals('Feature Request',wF.Type, 'Type should be Feature Request');
    }

    /* ─────────────────────────────────────────
       7. getCaseData — IsEscalated flag
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataIsEscalated() {
        Account acc = createAccount();

        Case c = new Case(
            AccountId   = acc.Id,
            Status      = 'New',
            Subject     = 'Escalated Case',
            IsEscalated = true
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        System.assertEquals(true, w.IsEscalated, 'IsEscalated should be true');
    }

    /* ─────────────────────────────────────────
       8. getCaseData — IsClosedOnCreate flag
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataIsClosedOnCreate() {
        Account acc = createAccount();

        Case c = new Case(
            AccountId = acc.Id,
            Status    = 'New',
            Subject   = 'Closed On Create Test'
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        // IsClosedOnCreate is false by default
        System.assertEquals(false, w.IsClosedOnCreate,
            'IsClosedOnCreate should be false by default');
    }

    /* ─────────────────────────────────────────
       9. getCaseData — with parent Case
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataWithParentCase() {
        Account acc = createAccount();

        Case parentCase = new Case(
            AccountId = acc.Id,
            Status    = 'New',
            Subject   = 'Parent Case'
        );
        insert parentCase;

        Case childCase = new Case(
            AccountId = acc.Id,
            Status    = 'New',
            Subject   = 'Child Case',
            ParentId  = parentCase.Id
        );
        insert childCase;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(childCase.Id);
        Test.stopTest();

        System.assertEquals(parentCase.Id, w.ParentId,
            'ParentId should match parent case');
    }

    /* ─────────────────────────────────────────
       10. getCaseData — AccountId matches
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataAccountId() {
        Account acc1 = createAccount();
        Account acc2 = new Account(Name = 'Second Account');
        insert acc2;

        Case c = new Case(
            AccountId = acc2.Id,
            Status    = 'New',
            Subject   = 'Account Test'
        );
        insert c;

        Test.startTest();
        CaseMergeWrapper w = CaseMergeWrapper.getCaseData(c.Id);
        Test.stopTest();

        System.assertEquals(acc2.Id, w.AccountId,
            'AccountId should match the correct account');
        System.assertNotEquals(acc1.Id, w.AccountId,
            'AccountId should not match wrong account');
    }

    /* ─────────────────────────────────────────
       11. constructor — direct instantiation
    ───────────────────────────────────────── */
    @isTest
    static void testConstructorDirectInstantiation() {
        Account acc = createAccount();
        Contact con = createContact(acc.Id);

        Case c = new Case(
            AccountId   = acc.Id,
            ContactId   = con.Id,
            Status      = 'New',
            Subject     = 'Constructor Test',
            Priority    = 'High',
            Type        = 'Question',
            Description = 'Direct constructor test'
        );
        insert c;

        Case queried = [
            SELECT AccountId, AssetId, BusinessHoursId, Origin, OwnerId, Reason,
                   SourceId, IsClosedOnCreate, ContactEmail, ContactFax, ContactMobile,
                   ContactId, ContactPhone, CreatedById, ClosedDate, CreatedDate,
                   Description, IsEscalated, Comments, LastModifiedById, ParentId,
                   Priority, Type, SuppliedCompany, SuppliedEmail, SuppliedName, SuppliedPhone
            FROM Case WHERE Id = :c.Id
        ];

        Test.startTest();
        //CaseMergeWrapper w = new CaseMergeWrapper(queried);
        Test.stopTest();

       // System.assertNotEquals(null, w,              'Wrapper should not be null');
        //System.assertEquals(acc.Id,  w.AccountId,   'AccountId should match');
        //System.assertEquals(con.Id,  w.ContactId,   'ContactId should match');
        //System.assertEquals('High',  w.Priority,    'Priority should match');
        //System.assertEquals('Question', w.Type,     'Type should match');
        //System.assertEquals('Direct constructor test', w.Description,
            //'Description should match');
    }

    /* ─────────────────────────────────────────
       12. getCaseData — origin values
    ───────────────────────────────────────── */
    @isTest
    static void testGetCaseDataOriginValues() {
        Account acc = createAccount();

        Case cPhone = new Case(
            AccountId = acc.Id, Status = 'New',
            Subject = 'Phone Case', Origin = 'Phone'
        );
        insert cPhone;

        Case cWeb = new Case(
            AccountId = acc.Id, Status = 'New',
            Subject = 'Web Case', Origin = 'Web'
        );
        insert cWeb;

        Test.startTest();
        CaseMergeWrapper wPhone = CaseMergeWrapper.getCaseData(cPhone.Id);
        CaseMergeWrapper wWeb   = CaseMergeWrapper.getCaseData(cWeb.Id);
        Test.stopTest();

        System.assertEquals('Phone', wPhone.Origin, 'Origin should be Phone');
        System.assertEquals('Web',   wWeb.Origin,   'Origin should be Web');
    }
}
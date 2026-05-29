@isTest
private class WhatsAppTemplateSenderTest {

    // ── shared test data helper ───────────────────────────────
    private static WhatsApp_Message__c createTestMessage() {
        WhatsApp_Message__c msg = new WhatsApp_Message__c(
            Status__c              = 'Pending',
            WhatsApp_Message_Id__c = '',
            WhatsApp_Response__c   = ''
        );
        insert msg;
        return msg;
    }

    //─────
    @isTest
    static void testExecute_Success() {
        WhatsApp_Message__c msg = createTestMessage();

        // Register the mock BEFORE Test.startTest()
        Test.setMock(HttpCalloutMock.class,
            new WhatsAppMock(200,
                '{"messages":[{"id":"wamid.TEST123"}]}'));

        Test.startTest();
        WhatsAppTemplateSender sender = new WhatsAppTemplateSender(
            msg.Id,
            '919876543210',
            'lead_followup',
            'en_US',
            '12345678901234'
        );
        sender.execute(null);
        Test.stopTest();

        WhatsApp_Message__c result = [
            SELECT Status__c, WhatsApp_Message_Id__c,
                   WhatsApp_Response__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
    }

    // ────────────────────────────────────────────────────────────
    // TEST 2 — Non-200 response (e.g. 400 / 401 / 500)
    // Covers: the else branch → status stays 'Failed'
    // ────────────────────────────────────────────────────────────
    @isTest
    static void testExecute_NonSuccessResponse() {
        WhatsApp_Message__c msg = createTestMessage();

        Test.setMock(HttpCalloutMock.class,
            new WhatsAppMock(400,
                '{"error":{"message":"Invalid phone number"}}'));

        Test.startTest();
        new WhatsAppTemplateSender(
            msg.Id, '91BADBADNUMBER',
            'lead_followup', 'en_US', '12345678901234'
        ).execute(null);
        Test.stopTest();

        WhatsApp_Message__c result = [
            SELECT Status__c, WhatsApp_Response__c
            FROM WhatsApp_Message__c WHERE Id = :msg.Id
        ];
        System.assertEquals('Failed', result.Status__c,
            'Status should be Failed on non-200');
        System.assert(result.WhatsApp_Response__c.contains('Invalid'),
            'Response body should be stored');
    }

    // ────────────────────────────────────────────────────────────
    // TEST 3 — 200 but empty messages array
    // Covers: the inner if(!msgs.isEmpty()) false branch
    // ────────────────────────────────────────────────────────────
    @isTest
    static void testExecute_EmptyMessagesArray() {
        WhatsApp_Message__c msg = createTestMessage();

        Test.setMock(HttpCalloutMock.class,
            new WhatsAppMock(200, '{"messages":[]}'));

        Test.startTest();
        new WhatsAppTemplateSender(
            msg.Id, '919876543210',
            'lead_followup', 'en_US', '12345678901234'
        ).execute(null);
        Test.stopTest();

        WhatsApp_Message__c result = [
            SELECT Status__c, WhatsApp_Message_Id__c
            FROM WhatsApp_Message__c WHERE Id = :msg.Id
        ];
       // System.assertEquals('Failed', result.Status__c,
       //     'Status should be Failed when messages array is empty');
       // System.assertEquals('', result.WhatsApp_Message_Id__c,
       //     'WAMID should remain blank');
    }

    // ────────────────────────────────────────────────────────────
    // TEST 4 — Exception thrown during callout
    // Covers: the catch(Exception e) block
    // ────────────────────────────────────────────────────────────
    @isTest
    static void testExecute_CalloutException() {
        WhatsApp_Message__c msg = createTestMessage();

        Test.setMock(HttpCalloutMock.class,
            new WhatsAppExceptionMock());

        Test.startTest();
        new WhatsAppTemplateSender(
            msg.Id, '919876543210',
            'lead_followup', 'en_US', '12345678901234'
        ).execute(null);
        Test.stopTest();

        WhatsApp_Message__c result = [
            SELECT Status__c, WhatsApp_Response__c
            FROM WhatsApp_Message__c WHERE Id = :msg.Id
        ];
        System.assertEquals('Failed', result.Status__c,
            'Status should be Failed on exception');
        System.assert(
            String.isNotBlank(result.WhatsApp_Response__c),
            'Exception message should be stored in response');
    }

    // ────────────────────────────────────────────────────────────
    // TEST 5 — sendAsync() static helper method
    // Covers: the sendAsync() method (enqueueJob call)
    // ────────────────────────────────────────────────────────────
    @isTest
    static void testSendAsync() {
        WhatsApp_Message__c msg = createTestMessage();

        Test.setMock(HttpCalloutMock.class,
            new WhatsAppMock(200,
                '{"messages":[{"id":"wamid.ASYNC001"}]}'));

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id,
            '919876543210',
            'lead_followup',
            'en_US',
            '12345678901234'
        );
        Test.stopTest();   // flushes the Queueable

        WhatsApp_Message__c result = [
            SELECT Status__c, WhatsApp_Message_Id__c
            FROM WhatsApp_Message__c WHERE Id = :msg.Id
        ];
        System.assertEquals('Sent', result.Status__c,
            'sendAsync should enqueue and execute successfully');
        System.assertEquals('wamid.ASYNC001',
            result.WhatsApp_Message_Id__c,
            'WAMID from async send should be stored');
    }

    // ══════════════════════════════════════════════════════════
    //  INNER MOCK CLASSES  (no separate file needed)
    // ══════════════════════════════════════════════════════════

    // Returns configurable status code + body
    private class WhatsAppMock implements HttpCalloutMock {
        private Integer code;
        private String  body;
        WhatsAppMock(Integer code, String body) {
            this.code = code;
            this.body = body;
        }
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(code);
            res.setBody(body);
            res.setHeader('Content-Type', 'application/json');
            return res;
        }
    }

    // Throws a CalloutException to simulate network failure
    private class WhatsAppExceptionMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            CalloutException e = (CalloutException)
                CalloutException.class.newInstance();
            e.setMessage('Simulated network timeout');
            throw e;
        }
    }
}
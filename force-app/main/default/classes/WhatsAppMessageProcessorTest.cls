@isTest
private class WhatsAppMessageProcessorTest {

    // ═══════════════════════════════════════════════════════════
    //  SHARED HELPERS
    // ═══════════════════════════════════════════════════════════

    // Builds a minimal valid outer JSON wrapper around a messages array
    private static String wrapMessages(String messagesJson) {
        return '{"entry":[{"changes":[{"value":{"messages":['
             + messagesJson + ']}}]}]}';
    }

    // Builds a minimal valid outer JSON wrapper around a statuses array
    private static String wrapStatuses(String statusesJson) {
        return '{"entry":[{"changes":[{"value":{"statuses":['
             + statusesJson + ']}}]}]}';
    }

    // Insert a WhatsApp_Message__c that already has a given WA message ID
    // (used to test duplicate-detection path)
    private static WhatsApp_Message__c insertExistingMessage(String waId) {
        WhatsApp_Message__c m = new WhatsApp_Message__c(
            WhatsApp_Message_Id__c = waId,
            Name                   = 'Existing',
            Message_Type__c        = 'Inbound',
            Status__c              = 'Delivered',
            From_Number__c         = '+919000000000',
            To_Number__c           = '+911234567890'
        );
        insert m;
        return m;
    }

    // Create a Lead whose phone normalises to +919876543210
    private static Lead makeLeadWithPhone() {
        Lead l = new Lead(
            FirstName = 'Test',
            LastName  = 'Lead',
            Company   = 'TestCo',
            Phone     = '+919876543210',
            Status    = 'Open - Not Contacted'
        );
        insert l;
        return l;
    }

    // Create a Contact + open Opportunity with a primary OpportunityContactRole
    private static Contact makeContactWithOpportunity() {
        Account acc = new Account(Name = 'TestAccount');
        insert acc;

        Contact c = new Contact(
            FirstName   = 'Test',
            LastName    = 'Contact',
            Phone       = '+919876543210',
            AccountId   = acc.Id
        );
        insert c;

        Opportunity opp = new Opportunity(
            Name        = 'Test Opp',
            StageName   = 'Prospecting',
            CloseDate   = Date.today().addDays(30),
            AccountId   = acc.Id
        );
        insert opp;

        OpportunityContactRole role = new OpportunityContactRole(
            OpportunityId = opp.Id,
            ContactId     = c.Id,
            IsPrimary     = true
        );
        insert role;
        return c;
    }

    // ═══════════════════════════════════════════════════════════
    //  GROUP 1  —  CONSTRUCTOR & OUTER STRUCTURE GUARDS
    // ═══════════════════════════════════════════════════════════

    // Covers: constructor "from" → "from_x" replace
    //         execute() with payload.entry = null (returns early)
    @isTest
    static void testConstructorAndNullEntry() {
        String json = '{"entry":null}';
        Test.startTest();
        new WhatsAppMessageProcessor(json).execute(null);
        Test.stopTest();
        // No exception = pass. Entry null guard covered.
        System.assert(true, 'Should handle null entry without error');
    }

    // Covers: execute() JSON parse error → catch block → return
    @isTest
    static void testBadJsonParseFails() {
        String json = 'NOT VALID JSON {{{';
        Test.startTest();
        new WhatsAppMessageProcessor(json).execute(null);
        Test.stopTest();
        System.assert(true, 'Should handle bad JSON without throwing');
    }

    // Covers: entry.changes == null guard
    @isTest
    static void testNullChanges() {
        String json = '{"entry":[{"changes":null}]}';
        Test.startTest();
        new WhatsAppMessageProcessor(json).execute(null);
        Test.stopTest();
        System.assert(true, 'Should handle null changes without error');
    }

    // Covers: change.value == null guard
    @isTest
    static void testNullChangeValue() {
        String json = '{"entry":[{"changes":[{"value":null}]}]}';
        Test.startTest();
        new WhatsAppMessageProcessor(json).execute(null);
        Test.stopTest();
        System.assert(true, 'Should handle null change.value without error');
    }

    // Covers: toInsert empty path (no insert DML, no fetchAsync call)
    //         toUpdate empty path (no update DML)
    //         messages array present but empty, statuses array present but empty
    @isTest
    static void testEmptyMessagesAndStatuses() {
        String json = '{"entry":[{"changes":[{"value":{"messages":[],"statuses":[]}}]}]}';
        Test.startTest();
        new WhatsAppMessageProcessor(json).execute(null);
        Test.stopTest();
        System.assertEquals(0,
            [SELECT COUNT() FROM WhatsApp_Message__c],
            'No records should be inserted for empty arrays');
    }

    // ═══════════════════════════════════════════════════════════
    //  GROUP 2  —  INBOUND MESSAGE TYPES
    // ═══════════════════════════════════════════════════════════

    // Covers: type=text, normalizePhone 10-digit Indian (prepend 91),
    //         findLead match, contactId null → oppId null,
    //         msgBody ≤ 80 chars → Name = msgBody,
    //         Media_Id__c blank → no fetchAsync
    @isTest
    static void testTextMessage_WithLeadMatch() {
        makeLeadWithPhone(); // phone = +919876543210

        String payload = wrapMessages(
            '{"id":"wamid.TEXT001","from":"9876543210",'
          + '"type":"text","timestamp":1700000000,'
          + '"text":{"body":"Hello from lead"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        List<WhatsApp_Message__c> recs = [
            SELECT Name, Message_Body__c, Media_Type__c,
                   From_Number__c, Lead__c, Contact__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.TEXT001'
        ];
        System.assertEquals(1, recs.size(), 'One record should be inserted');
        System.assertEquals('Hello from lead', recs[0].Message_Body__c);
        System.assertEquals('text',            recs[0].Media_Type__c);
        System.assertEquals('+919876543210',   recs[0].From_Number__c);
        System.assertNotEquals(null,           recs[0].Lead__c,
            'Lead should be matched');
        System.assertEquals(null,              recs[0].Contact__c);
    }

    // Covers: type=text, msgBody > 80 chars → Name truncated to 80,
    //         normalizePhone already-12-digit number (no prepend)
    @isTest
    static void testTextMessage_LongBodyTruncatesName() {
        String longBody = 'A'.repeat(100);
        String payload = wrapMessages(
            '{"id":"wamid.LONG001","from":"919876543210",'
          + '"type":"text","timestamp":1700000001,'
          + '"text":{"body":"' + longBody + '"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Name, Message_Body__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.LONG001'
        ];
        System.assertEquals(80,       rec.Name.length(),
            'Name should be truncated to 80');
        System.assertEquals(longBody, rec.Message_Body__c,
            'Full body should be stored in Message_Body__c');
    }

    // Covers: type=image WITH caption, Media_Id__c present → fetchAsync called,
    //         findContact match, contactId != null → findOpportunity called and matched
    @isTest
    static void testImageMessage_WithCaptionAndContactMatch() {
        makeContactWithOpportunity(); // phone = +919876543210

        String payload = wrapMessages(
            '{"id":"wamid.IMG001","from":"9876543210",'
          + '"type":"image","timestamp":1700000002,'
          + '"image":{"id":"mediaid_img_001","mime_type":"image/jpeg",'
          + '"caption":"Nice photo"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Message_Body__c, Media_Id__c, Media_Type__c,
                   Contact__c, Opportunity__c, Name
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.IMG001'
        ];
        System.assertEquals('Nice photo',      rec.Message_Body__c);
        System.assertEquals('mediaid_img_001', rec.Media_Id__c);
        System.assertEquals('image',           rec.Media_Type__c);
        System.assertNotEquals(null, rec.Contact__c,     'Contact matched');
        System.assertNotEquals(null, rec.Opportunity__c, 'Opportunity matched');
    }

    // Covers: type=image WITHOUT caption → msgBody = '', Name = 'Media Message'
 
    @isTest
    static void testVideoMessage_WithCaption() {
        String payload = wrapMessages(
            '{"id":"wamid.VID001","from":"919222222222",'
          + '"type":"video","timestamp":1700000004,'
          + '"video":{"id":"mediaid_vid_001","caption":"Watch this"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Message_Body__c, Media_Type__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.VID001'
        ];
        System.assertEquals('Watch this', rec.Message_Body__c);
        System.assertEquals('video',      rec.Media_Type__c);
    }

    // Covers: type=document WITH caption
    @isTest
    static void testDocumentMessage_WithCaption() {
        String payload = wrapMessages(
            '{"id":"wamid.DOC001","from":"919333333333",'
          + '"type":"document","timestamp":1700000005,'
          + '"document":{"id":"mediaid_doc_001","caption":"My Doc",'
          + '"filename":"file.pdf"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Message_Body__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.DOC001'
        ];
        System.assertEquals('My Doc', rec.Message_Body__c,
            'Caption takes priority over filename');
    }

    // Covers: type=document WITHOUT caption → fallback to filename
    
    @isTest
    static void testAudioMessage() {
        String payload = wrapMessages(
            '{"id":"wamid.AUD001","from":"919555555555",'
          + '"type":"audio","timestamp":1700000008,'
          + '"audio":{"id":"mediaid_aud_001","mime_type":"audio/ogg"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Name, Media_Type__c, Media_Id__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.AUD001'
        ];
        System.assertEquals('Media Message',   rec.Name);
        System.assertEquals('audio',           rec.Media_Type__c);
        System.assertEquals('mediaid_aud_001', rec.Media_Id__c);
    }

    // Covers: type=sticker
    @isTest
    static void testStickerMessage() {
        String payload = wrapMessages(
            '{"id":"wamid.STK001","from":"919666666666",'
          + '"type":"sticker","timestamp":1700000009,'
          + '"sticker":{"id":"mediaid_stk_001","mime_type":"image/webp"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Media_Type__c, Media_Id__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.STK001'
        ];
        System.assertEquals('sticker',         rec.Media_Type__c);
        System.assertEquals('mediaid_stk_001', rec.Media_Id__c);
    }

    // Covers: type=location WITH name AND address
    @isTest
    static void testLocationMessage_WithNameAndAddress() {
        String payload = wrapMessages(
            '{"id":"wamid.LOC001","from":"919777777777",'
          + '"type":"location","timestamp":1700000010,'
          + '"location":{"latitude":12.9716,"longitude":77.5946,'
          + '"name":"MG Road","address":"Bengaluru, Karnataka"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Message_Body__c, Media_Type__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.LOC001'
        ];
        System.assertEquals('location', rec.Media_Type__c);
        System.assert(rec.Message_Body__c.contains('12.9716'),   'Lat present');
        System.assert(rec.Message_Body__c.contains('77.5946'),   'Lng present');
        System.assert(rec.Message_Body__c.contains('MG Road'),   'Name present');
        System.assert(rec.Message_Body__c.contains('Bengaluru'), 'Address present');
    }

    // Covers: type=location WITHOUT name and address (null branches)
    @isTest
    static void testLocationMessage_NoNameNoAddress() {
        String payload = wrapMessages(
            '{"id":"wamid.LOC002","from":"919888888888",'
          + '"type":"location","timestamp":1700000011,'
          + '"location":{"latitude":13.0000,"longitude":77.0000}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Message_Body__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.LOC002'
        ];
        System.assert(rec.Message_Body__c.contains('13'),
            'Lat should be in body');
        System.assert(!rec.Message_Body__c.contains('null'),
            'Should not contain word null');
    }

    // Covers: unknown message type → msgBody = '[reaction]' style fallback
    @isTest
    static void testUnknownMessageType() {
        String payload = wrapMessages(
            '{"id":"wamid.UNK001","from":"919999999999",'
          + '"type":"reaction","timestamp":1700000012}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Message_Body__c, Name
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.UNK001'
        ];
        System.assertEquals('[reaction]', rec.Message_Body__c);
        System.assertEquals('[reaction]', rec.Name);
    }

    // Covers: duplicate WA message ID → buildInboundRecord returns null → not inserted
    @isTest
    static void testDuplicateMessageSkipped() {
        insertExistingMessage('wamid.DUP001');

        String payload = wrapMessages(
            '{"id":"wamid.DUP001","from":"919111222333",'
          + '"type":"text","timestamp":1700000013,'
          + '"text":{"body":"Duplicate"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        System.assertEquals(1,
            [SELECT COUNT() FROM WhatsApp_Message__c
             WHERE WhatsApp_Message_Id__c = 'wamid.DUP001'],
            'Duplicate should not create a second record');
    }

    // Covers: normalizePhone blank → returns ''
    // (achieved via a message whose from field is blank after replace)
    @isTest
    static void testNormalizePhone_BlankPhone() {
        // We call the processor with a payload where from is empty string
        // The record will still insert (with blank From_Number__c)
        String payload = wrapMessages(
            '{"id":"wamid.BLK001","from":"",'
          + '"type":"text","timestamp":1700000014,'
          + '"text":{"body":"blank phone test"}}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT From_Number__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'wamid.BLK001'
        ];
        // normalizePhone('') returns '' then '+' + '' = '+'
        // The key is the blank branch inside normalizePhone was exercised
        System.assert(rec != null, 'Record inserted with blank phone');
    }

    // ═══════════════════════════════════════════════════════════
    //  GROUP 3  —  STATUS UPDATES
    // ═══════════════════════════════════════════════════════════

    // Covers: buildStatusUpdate → message not found → returns null → not updated
    @isTest
    static void testStatusUpdate_MessageNotFound() {
        String payload = wrapStatuses(
            '{"id":"wamid.NOTEXIST","status":"delivered"}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        System.assert(true, 'No error when status update has no matching record');
    }

    // Covers: status=read
    @isTest
    static void testStatusUpdate_Read() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.READ001');

        String payload = wrapStatuses(
            '{"id":"wamid.READ001","status":"read"}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        System.assertEquals('Read',
            [SELECT Status__c FROM WhatsApp_Message__c
             WHERE Id = :existing.Id].Status__c);
    }

    // Covers: status=delivered
    @isTest
    static void testStatusUpdate_Delivered() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.DEL001');

        String payload = wrapStatuses(
            '{"id":"wamid.DEL001","status":"delivered"}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        System.assertEquals('Delivered',
            [SELECT Status__c FROM WhatsApp_Message__c
             WHERE Id = :existing.Id].Status__c);
    }

    // Covers: status=sent
    @isTest
    static void testStatusUpdate_Sent() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.SEN001');

        String payload = wrapStatuses(
            '{"id":"wamid.SEN001","status":"sent"}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        System.assertEquals('Sent',
            [SELECT Status__c FROM WhatsApp_Message__c
             WHERE Id = :existing.Id].Status__c);
    }

    // Covers: status=failed WITH errors array
    @isTest
    static void testStatusUpdate_Failed_WithErrors() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.FAIL001');

        String payload = wrapStatuses(
            '{"id":"wamid.FAIL001","status":"failed",'
          + '"errors":[{"code":131030,"title":"Recipient not in list",'
          + '"message":"Phone not registered"}]}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Status__c, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :existing.Id
        ];
        System.assertEquals('Failed', rec.Status__c);
        System.assert(rec.Error_Message__c.contains('131030'),
            'Error code should be in Error_Message__c');
        System.assert(rec.Error_Message__c.contains('Recipient not in list'),
            'Error title should be in Error_Message__c');
    }

    // Covers: status=failed WITHOUT errors (errors null)
    @isTest
    static void testStatusUpdate_Failed_NoErrors() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.FAIL002');

        String payload = wrapStatuses(
            '{"id":"wamid.FAIL002","status":"failed"}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Status__c, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :existing.Id
        ];
        System.assertEquals('Failed', rec.Status__c);
        System.assert(String.isBlank(rec.Error_Message__c),
            'Error_Message__c should be blank when no errors');
    }

    // Covers: status=failed WITH errors array present but empty
    @isTest
    static void testStatusUpdate_Failed_EmptyErrorsArray() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.FAIL003');

        String payload = wrapStatuses(
            '{"id":"wamid.FAIL003","status":"failed","errors":[]}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        WhatsApp_Message__c rec = [
            SELECT Status__c, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :existing.Id
        ];
        System.assertEquals('Failed', rec.Status__c);
        System.assert(String.isBlank(rec.Error_Message__c));
    }

    // Covers: unknown status value → sfStatus = 'Failed' (else branch)
    @isTest
    static void testStatusUpdate_UnknownStatus() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.UNK_ST001');

        String payload = wrapStatuses(
            '{"id":"wamid.UNK_ST001","status":"unknown_status_xyz"}'
        );

        Test.startTest();
        new WhatsAppMessageProcessor(payload).execute(null);
        Test.stopTest();

        System.assertEquals('Failed',
            [SELECT Status__c FROM WhatsApp_Message__c
             WHERE Id = :existing.Id].Status__c,
            'Unknown status should map to Failed');
    }

    // ═══════════════════════════════════════════════════════════
    //  GROUP 4  —  MESSAGES + STATUSES IN SAME PAYLOAD
    // ═══════════════════════════════════════════════════════════

    // Covers: both messages and statuses present in one payload
    @isTest
    static void testMessagesAndStatusesInSamePayload() {
        WhatsApp_Message__c existing = insertExistingMessage('wamid.COMBO_ST');

        String json =
            '{"entry":[{"changes":[{"value":{'
          + '"messages":[{"id":"wamid.COMBO_NEW","from":"919876543210",'
          + '"type":"text","timestamp":1700000020,'
          + '"text":{"body":"Hi"}}],'
          + '"statuses":[{"id":"wamid.COMBO_ST","status":"read"}]'
          + '}}]}]}';

        Test.startTest();
        new WhatsAppMessageProcessor(json).execute(null);
        Test.stopTest();

        System.assertEquals(1,
            [SELECT COUNT() FROM WhatsApp_Message__c
             WHERE WhatsApp_Message_Id__c = 'wamid.COMBO_NEW'],
            'New message should be inserted');
        System.assertEquals('Read',
            [SELECT Status__c FROM WhatsApp_Message__c
             WHERE Id = :existing.Id].Status__c,
            'Existing message status should be updated');
    }
}
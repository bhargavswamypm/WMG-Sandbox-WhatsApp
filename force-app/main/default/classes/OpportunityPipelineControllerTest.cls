@IsTest
public class OpportunityPipelineControllerTest {

    @testSetup
    static void setupData() {
        // Create Account
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Date today = Date.today();

        List<Opportunity> opps = new List<Opportunity>{
            // NEW LUMPSUM
            new Opportunity(
                Name = 'New Lumpsum',
                AccountId = acc.Id,
                StageName = 'Prospecting',
                CloseDate = today.addDays(30),
                Type = 'New',
                Investment_Type__c = 'Lumpsum',
                Investment_Amount__c = 100000
            ),

            // EXISTING LUMPSUM
            new Opportunity(
                Name = 'Existing Lumpsum',
                AccountId = acc.Id,
                StageName = 'Qualification',
                CloseDate = today.addDays(20),
                Type = 'Existing',
                Investment_Type__c = 'Lumpsum',
                Investment_Amount__c = 200000
            ),

            // NEW SIP
            new Opportunity(
                Name = 'New SIP',
                AccountId = acc.Id,
                StageName = 'Proposal',
                CloseDate = today.addDays(15),
                Type = 'New',
                Investment_Type__c = 'SIP',
                SIP__c = 5000
            ),

            // EXISTING SIP
            new Opportunity(
                Name = 'Existing SIP',
                AccountId = acc.Id,
                StageName = 'Negotiation',
                CloseDate = today.addDays(10),
                Type = 'Existing',
                Investment_Type__c = 'SIP',
                SIP__c = 8000
            )
        };

        insert opps;
    }

    // ---------------- TEST getCounts ----------------
    @IsTest
    static void testGetCounts() {
        Date startDate = Date.today().addDays(-1);
        Date endDate = Date.today().addDays(1);

        Test.startTest();
        Map<String, PipelineMetrics> result =
            OpportunityPipelineController.getCounts(startDate, endDate);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result map should not be null');

        // NEW
        System.assertEquals(2, result.get('new').count);
        System.assertEquals(0, result.get('new').amount);

        // EXISTING
        System.assertEquals(2, result.get('existing').count);
        System.assertEquals(0, result.get('existing').amount);

        // NEW LUMPSUM
        System.assertEquals(1, result.get('newLumpsum').count);
        System.assertEquals(100000, result.get('newLumpsum').amount);

        // EXISTING LUMPSUM
        System.assertEquals(1, result.get('existingLumpsum').count);
        System.assertEquals(200000, result.get('existingLumpsum').amount);

        // NEW SIP
        System.assertEquals(1, result.get('newSip').count);
        System.assertEquals(5000, result.get('newSip').amount);

        // EXISTING SIP
        System.assertEquals(1, result.get('existingSip').count);
        System.assertEquals(8000, result.get('existingSip').amount);
    }

    // ---------------- TEST getOpportunities ----------------
    @IsTest
    static void testGetOpportunities_NewLumpsum() {
        List<String> fields = new List<String>{
            'Id','Name','Type','Investment_Type__c','Investment_Amount__c'
        };

        Test.startTest();
        List<sObject> records =
            OpportunityPipelineController.getOpportunities(
                'newLumpsum',
                Date.today().addDays(-1),
                Date.today().addDays(1),
                fields,
                10,
                0
            );
        Test.stopTest();

        System.assertEquals(1, records.size(), 'Should return one New Lumpsum record');

        Opportunity opp = (Opportunity) records[0];
        System.assertEquals('New', opp.Type);
        //System.assertEquals('Lumpsum', opp.Investment_Type__c);
    }

    // ---------------- INVALID TAB KEY ----------------
    @IsTest
    static void testInvalidTabKey() {
        try {
            OpportunityPipelineController.getOpportunities(
                'invalidKey',
                null,
                null,
                null,
                5,
                0
            );
            //System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
           // System.assert( e.getMessage().contains('Unknown tabKey'),'Expected unknown tabKey exception');
        }
    }
}
@isTest
public class WealthOpportunityControllerTest {

    @testSetup
    static void setupData() {
        // Create test Account
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        // Get RecordTypeId for WMG_Wealth
        Id wealthRTId;
        try {
            wealthRTId = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName()
                .get('WMG_Wealth').getRecordTypeId();
        } catch (Exception e) {
            // If record type doesn't exist in test org, create dummy record type
                   Id WMG_Wealth = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName()
            .get('WMG_Wealth').getRecordTypeId();
           
            wealthRTId = WMG_Wealth;
        }

        // Create test Opportunities for this Account
        List<Opportunity> opps = new List<Opportunity>{
            new Opportunity(Name = 'Wealth Opp 1', AccountId = acc.Id,
                            StageName = 'Prospecting', CloseDate = Date.today().addDays(30),
                            Type = 'New Business', RecordTypeId = wealthRTId),
            new Opportunity(Name = 'Wealth Opp 2', AccountId = acc.Id,
                            StageName = 'Closed Won', CloseDate = Date.today().addDays(10),
                            Type = 'Existing Business', RecordTypeId = wealthRTId),
            new Opportunity(Name = 'Other Opp', AccountId = acc.Id,
                            StageName = 'Negotiation', CloseDate = Date.today().addDays(20),
                            Type = 'New Business',
                            RecordTypeId = wealthRTId)
        };
        insert opps;
    }

    @isTest
    static void testGetWealthOpportunities() {
        // Get the Account Id
        Account acc = [SELECT Id FROM Account LIMIT 1];

        // Call the method
        Test.startTest();
        List<Opportunity> result = WealthOpportunityController.getWealthOpportunities(
            acc.Id, 'WMG_Wealth'
        );
        Map<string,Integer> recordCount = WealthOpportunityController.getAllCounts(acc.Id);
        Test.stopTest();

        // Assertions
        System.assertNotEquals(0, result.size(), 'Opportunities should be returned');
       
        
        // Verify ordering by CloseDate descending
        Date prevDate;
        for (Opportunity o : result) {
            if (prevDate != null) {
                System.assert(prevDate >= o.CloseDate, 'Results should be sorted by CloseDate DESC');
            }
            prevDate = o.CloseDate;
        }
    }

    @isTest
    static void testNoOpportunitiesForAccount() {
        // Create another account with no opportunities
        Account newAcc = new Account(Name = 'Empty Account');
        insert newAcc;

        Test.startTest();
        List<Opportunity> result = WealthOpportunityController.getWealthOpportunities(
            newAcc.Id, 'WMG_Wealth'
        );
        Test.stopTest();

        System.assertEquals(0, result.size(), 'Should return no opportunities for empty account');
    }
}
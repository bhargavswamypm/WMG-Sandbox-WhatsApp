public class WealthOpportunityController {
    @AuraEnabled(cacheable=true)
    public static List<Opportunity> getWealthOpportunities(Id accountId,String typeName) {
       
        Id WMG_Wealth = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName()
            .get(typeName).getRecordTypeId();
            system.debug('recordtype Id'+WMG_Wealth);
List<Opportunity> opList =[SELECT Id, Name, StageName,Probability, CloseDate
            FROM Opportunity
            WHERE AccountId = :accountId
            AND RecordTypeId = :WMG_Wealth
            ORDER BY CloseDate DESC];
                system.debug('Opps' +opList);
            return opList;
       
    }
     @AuraEnabled(cacheable=true)
    public static Map<String, Integer> getAllCounts(Id accountId) {
        Map<String, Integer> result = new Map<String, Integer>();

        result.put('Wealth', [
            SELECT COUNT()
            FROM Opportunity
            WHERE AccountId = :accountId
            AND RecordType.DeveloperName = 'WMG_Wealth'
        ]);

        result.put('Broking', [
            SELECT COUNT()
            FROM Opportunity
            WHERE AccountId = :accountId
            AND RecordType.DeveloperName = 'WMG_Broking'
        ]);

        result.put('Insurance', [
            SELECT COUNT()
            FROM Opportunity
            WHERE AccountId = :accountId
            AND RecordType.DeveloperName = 'WMG_Insurance'
        ]);

        result.put('Elite', [
            SELECT COUNT()
            FROM Opportunity
            WHERE AccountId = :accountId
            AND RecordType.DeveloperName = 'WMG_Elite'
        ]);

        result.put('Foundation', [
            SELECT COUNT()
            FROM Opportunity
            WHERE AccountId = :accountId
            AND RecordType.DeveloperName = 'WMG_Foundation'
        ]);

        return result;
    }
}
public with sharing class WMGGroupCountController {

    @AuraEnabled(cacheable=true)
    public static Map<String, Integer> getGroupCounts() {

        Map<String, Integer> groupCounts = new Map<String, Integer>{
            'Wealth' => 0,
            'Broking' => 0,
            'Insurance' => 0,
            'Elite' => 0,
            'Foundation' => 0
        };

        List<Account> accList = [
            SELECT WMG_Group__c
            FROM Account
            WHERE WMG_Group__c != NULL
        ];

        for (Account acc : accList) {
            List<String> values = acc.WMG_Group__c.split(';');
            for (String val : values) {
                val = val.trim();
                if (groupCounts.containsKey(val)) {
                    groupCounts.put(val, groupCounts.get(val) + 1);
                }
            }
        }
        return groupCounts;
    }
}
public class MultiSelectPicklistCountHandler {
 
    public static void updateCount(
        List<Account> newList,
        Map<Id, Account> oldMap
    ) {
        for (Account rec : newList) {
 
            // Skip if field not changed (on update)
            if (oldMap != null) {
                Account oldRec = oldMap.get(rec.Id);
                if (oldRec != null &&
                    rec.WMG_Group__c == oldRec.WMG_Group__c) {
                    continue;
                }
            }

            // Count logic
            if (String.isBlank(rec.WMG_Group__c)) {
                rec.WMG_Group_Count__c = 0;
            } else {
                rec.WMG_Group_Count__c =
                    rec.WMG_Group__c.split(';').size();
            }
        }
    }
}
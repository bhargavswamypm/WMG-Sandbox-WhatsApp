public without sharing class CountsSummarySync {
    public static void upsertFromSObjects(List<SObject> records, SObjectType sType) {
        if (records == null || records.isEmpty()) return;

        String label;
        if (sType == Account.SObjectType)      label = 'Account';
        else if (sType == Contact.SObjectType) label = 'Contact';
        else if (sType == Lead.SObjectType)    label = 'Lead';
        else return;

        List<Counts_Summary__c> rows = new List<Counts_Summary__c>();
        for (SObject s : records) {
            Id rid = (Id)s.get('Id');
            String nameVal = (String)s.get('Name');
            rows.add(new Counts_Summary__c(
                Source_Record_Id__c = String.valueOf(rid),
                Count_Label__c      = label,
                Count_Value__c      = 1,
                Source_Object__c    = label,
                Source_Name__c      = nameVal
            ));
        }
        if (!rows.isEmpty()) upsert rows Source_Record_Id__c;
    }

    public static void deleteBySourceIds(Set<Id> ids) {
        if (ids == null || ids.isEmpty()) return;
        Set<String> keys = new Set<String>();
        for (Id i : ids) keys.add(String.valueOf(i));
        List<Counts_Summary__c> toDelete = [
            SELECT Id FROM Counts_Summary__c WHERE Source_Record_Id__c IN :keys
        ];
        if (!toDelete.isEmpty()) delete toDelete;
    }
}
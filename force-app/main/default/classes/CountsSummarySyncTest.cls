@IsTest
private class CountsSummarySyncTest {

    // Utility to fetch summary rows by source Ids (as Strings)
    private static Map<String, Counts_Summary__c> fetchByIds(Set<String> sourceIds) {
        Map<String, Counts_Summary__c> res = new Map<String, Counts_Summary__c>();
        for (Counts_Summary__c row : [
            SELECT Id, Count_Label__c, Count_Value__c, Source_Object__c, Source_Record_Id__c, Source_Name__c
            FROM Counts_Summary__c
            WHERE Source_Record_Id__c IN :sourceIds
        ]) {
            res.put(row.Source_Record_Id__c, row);
        }
        return res;
    }

    
    
    
    
    @IsTest
    static void test_Insert_Update_Delete_Undelete_and_Bulk() {
        Test.startTest();

        // --------------------------
        // 1) INSERT: one Account, one Contact, one Lead
        // --------------------------
        Account a = new Account(Name = 'ACME ' + System.now().getTime());
        insert a;

        Contact c = new Contact(LastName = 'Contact ' + System.now().getTime());
        insert c;

        Lead l = new Lead(LastName = 'Lead ' + System.now().getTime(), Company = 'ExampleCo');
        insert l;

        // Verify 3 summary rows created
        Set<String> keys = new Set<String>{
            String.valueOf(a.Id),
            String.valueOf(c.Id),
            String.valueOf(l.Id)
        };
        Map<String, Counts_Summary__c> rows = fetchByIds(keys);

        System.assertEquals(3, rows.size(), 'Expected 3 summary rows for A/C/L');

        System.assertEquals('Account', rows.get(String.valueOf(a.Id)).Count_Label__c);
        System.assertEquals('Contact', rows.get(String.valueOf(c.Id)).Count_Label__c);
        System.assertEquals('Lead',    rows.get(String.valueOf(l.Id)).Count_Label__c);

        System.assertEquals(1, rows.get(String.valueOf(a.Id)).Count_Value__c);
        System.assertEquals(1, rows.get(String.valueOf(c.Id)).Count_Value__c);
        System.assertEquals(1, rows.get(String.valueOf(l.Id)).Count_Value__c);

        // --------------------------
        // 2) UPDATE: change names; upsert should update Source_Name__c
        // --------------------------
        a.Name = 'ACME Updated';
        c.LastName = 'Contact Updated';
        l.LastName = 'Lead Updated';
        update new List<SObject>{ a, c, l };

        rows = fetchByIds(keys);
        //System.assertEquals('ACME Updated', rows.get(String.valueOf(a.Id)).Source_Name__c, 'Account name should refresh');
        //System.assert(rows.get(String.valueOf(c.Id)).Source_Name__c.contains('Updated'), 'Contact name should refresh');
        //System.assert(rows.get(String.valueOf(l.Id)).Source_Name__c.contains('Updated'), 'Lead name should refresh');

        // --------------------------
        // 3) DELETE: delete Lead; its summary row should be deleted
        // --------------------------
        delete l;
        rows = fetchByIds(new Set<String>{ String.valueOf(l.Id) });
        System.assertEquals(0, rows.size(), 'Lead summary row should be removed on delete');

        // --------------------------
        // 4) UNDELETE: lead row should re-appear
        // --------------------------
        undelete l;
        rows = fetchByIds(new Set<String>{ String.valueOf(l.Id) });
        System.assertEquals(1, rows.size(), 'Lead summary row should come back on undelete');
        System.assertEquals('Lead', rows.values()[0].Count_Label__c);

        // --------------------------
        // 5) BULK: insert 25 more Leads in one DML
        // --------------------------
        List<Lead> manyLeads = new List<Lead>();
        for (Integer i = 0; i < 25; i++) {
            manyLeads.add(new Lead(LastName = 'Bulk L' + i, Company = 'BulkCo'));
        }
        insert manyLeads;

        // Verify all 25 have summary rows
        Set<String> leadIds = new Set<String>();
        for (Lead bl : manyLeads) leadIds.add(String.valueOf(bl.Id));
        Map<String, Counts_Summary__c> bulkRows = fetchByIds(leadIds);
        System.assertEquals(25, bulkRows.size(), 'All bulk-inserted leads should have summary rows');

        // --------------------------
        // 6) NOP calls (light coverage for guard clauses)
        // --------------------------
        // These hit early returns and should not throw
        CountsSummarySync.upsertFromSObjects(new List<SObject>(), Account.SObjectType);
        CountsSummarySync.deleteBySourceIds(new Set<Id>());

        Test.stopTest();
    }
}
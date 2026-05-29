trigger LeadCountsSummary on Lead (after insert, after update, after delete, after undelete) {
    if (Trigger.isAfter) {
        if (Trigger.isInsert || Trigger.isUpdate || Trigger.isUndelete) {
            CountsSummarySync.upsertFromSObjects(Trigger.new, Lead.SObjectType);
        }
        if (Trigger.isDelete) {
            CountsSummarySync.deleteBySourceIds(new Map<Id, Lead>(Trigger.old).keySet());
        }
    }
}
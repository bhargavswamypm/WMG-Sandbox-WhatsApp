trigger ContactCountsSummary on Contact (after insert, after update, after delete, after undelete) {
    if (Trigger.isAfter) {
        if (Trigger.isInsert || Trigger.isUpdate || Trigger.isUndelete) {
            CountsSummarySync.upsertFromSObjects(Trigger.new, Contact.SObjectType);
        }
        if (Trigger.isDelete) {
            CountsSummarySync.deleteBySourceIds(new Map<Id, Contact>(Trigger.old).keySet());
        }
    }
}
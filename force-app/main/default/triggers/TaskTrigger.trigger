trigger TaskTrigger on Task (after insert, after update, after delete, after undelete) {
    if (Trigger.isAfter && (Trigger.isInsert || Trigger.isUpdate || Trigger.isUndelete)) {
        TaskListViewHandler.updateOppLatestTask(Trigger.new);
    }

    if (Trigger.isAfter && Trigger.isDelete) {
        Set<Id> oppIds = new Set<Id>();
        for (Task t : Trigger.old) {
            if (t.WhatId != null && t.WhatId.getSObjectType() == Opportunity.SObjectType) {
                oppIds.add(t.WhatId);
            }
        }
        if (!oppIds.isEmpty()) {
            TaskListViewHandler.recalcForOpportunities(oppIds);
        }
    }
}
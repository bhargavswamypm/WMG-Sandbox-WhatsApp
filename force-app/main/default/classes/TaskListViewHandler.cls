public with sharing class TaskListViewHandler {

    // Called from trigger (after insert, update, undelete)
    public static void updateOppLatestTask(List<Task> newTasks) {
        if (newTasks == null || newTasks.isEmpty()) {
            return;
        }

        Set<Id> oppIds = new Set<Id>();

        // Collect Opportunity Ids from Tasks (WhatId that points to Opportunity)
        for (Task t : newTasks) {
            if (t.WhatId != null && t.WhatId.getSObjectType() == Opportunity.SObjectType) {
                oppIds.add(t.WhatId);
            }
        }

        if (oppIds.isEmpty()) {
            return;
        }

        recalcForOpportunities(oppIds);
    }

    // Used for insert/update/undelete + after delete
    public static void recalcForOpportunities(Set<Id> oppIds) {
        if (oppIds == null || oppIds.isEmpty()) {
            return;
        }

        // Get all Tasks for these Opps, newest first
        List<Task> taskRows = [
            SELECT Id, Subject, WhatId, CreatedDate
            FROM Task
            WHERE WhatId IN :oppIds
            ORDER BY WhatId, CreatedDate DESC
        ];

        // Map: OppId → List of up to 3 latest Tasks
        Map<Id, List<Task>> oppIdToTop3Tasks = new Map<Id, List<Task>>();

        for (Task t : taskRows) {
            Id oppId = t.WhatId;
            if (!oppIdToTop3Tasks.containsKey(oppId)) {
                oppIdToTop3Tasks.put(oppId, new List<Task>());
            }

            List<Task> listForOpp = oppIdToTop3Tasks.get(oppId);

            // Only keep up to 3 tasks per opp
            if (listForOpp.size() < 3) {
                listForOpp.add(t);
            }
        }

        // Build Opportunity updates
        List<Opportunity> oppsToUpdate = new List<Opportunity>();

        for (Id oppId : oppIds) {
            Opportunity opp = new Opportunity(Id = oppId);
            List<Task> topTasks = oppIdToTop3Tasks.get(oppId);

            Task t1 = (topTasks != null && topTasks.size() > 0) ? topTasks[0] : null;
            Task t2 = (topTasks != null && topTasks.size() > 1) ? topTasks[1] : null;
            Task t3 = (topTasks != null && topTasks.size() > 2) ? topTasks[2] : null;

            // 1st latest
            opp.Latest_Task__c     = (t1 != null) ? t1.Subject : null;
            opp.Latest_Task_Url__c = (t1 != null) ? '/lightning/r/Task/' + t1.Id + '/view' : null;

            // 2nd latest
            opp.Second_Latest_Task__c     = (t2 != null) ? t2.Subject : null;
            opp.Second_Latest_Task_Url__c = (t2 != null) ? '/lightning/r/Task/' + t2.Id + '/view' : null;

            // 3rd latest
            opp.Third_Latest_Task__c     = (t3 != null) ? t3.Subject : null;
            opp.Third_Latest_Task_Url__c = (t3 != null) ? '/lightning/r/Task/' + t3.Id + '/view' : null;

            oppsToUpdate.add(opp);
        }

        if (!oppsToUpdate.isEmpty()) {
            update oppsToUpdate;
        }
    }
}
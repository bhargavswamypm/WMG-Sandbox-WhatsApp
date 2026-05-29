trigger OpportunityStageNotificationTrigger on Opportunity (after update) {
    Map<Id, String> oppIdToOldStageMap = new Map<Id, String>();

    for (Opportunity opp : Trigger.new) {
        Opportunity oldOpp = Trigger.oldMap.get(opp.Id);
        if (opp.StageName != oldOpp.StageName) {
            oppIdToOldStageMap.put(opp.Id, oldOpp.StageName);
            System.debug('Stage changed for Opportunity: ' + opp.Id + ' | ' + oldOpp.StageName + ' -> ' + opp.StageName);
        }
    }

    if (!oppIdToOldStageMap.isEmpty()) {
        OpportunityStageNotificationHelper.sendNotifications(oppIdToOldStageMap);
    } else {
        System.debug('No stage changes detected');
    }
}
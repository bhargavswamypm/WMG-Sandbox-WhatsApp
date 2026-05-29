trigger AccountTrigger on Account (after update) {

    Set<Id> paIds = new Set<Id>();
    for (Account a : Trigger.new) {
        if (a.IsPersonAccount) paIds.add(a.Id);
    }

    if (!paIds.isEmpty()) {
        CampaignMemberSyncHandler.syncFromPersonAccounts(paIds);
    }
}
trigger ContactTrigger on Contact (after update) {
    CampaignMemberSyncHandler.syncFromContacts(Trigger.newMap.keySet());
}
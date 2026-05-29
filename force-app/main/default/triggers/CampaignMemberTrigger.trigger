trigger CampaignMemberTrigger on CampaignMember (after insert) {
    CampaignMemberSyncHandler.onCampaignMemberInsert(Trigger.new);
}